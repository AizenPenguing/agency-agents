--!nonstrict
-- DataService: loads, migrates, caches and saves PlayerData.
--   * DataStore calls are pcall-wrapped with exponential-backoff retries.
--   * Saves use UpdateAsync, at most one write per key every MIN_SAVE_GAP seconds.
--   * Autosave every Config.AutosaveSeconds, final save on PlayerRemoving and BindToClose.
--   * Falls back to in-memory storage (warns once) when DataStores are unavailable (Studio
--     without API access). If a live-server load fails we never overwrite the stored save.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(script.Parent.Parent.Util.Signal)
local Stats = require(script.Parent.Parent.Util.Stats)
local notify = require(script.Parent.Parent.Util.Notify)

local DATA_VERSION = 1
local MAX_RETRIES = 4
local MIN_SAVE_GAP = 7
local SHUTDOWN_TIMEOUT = 25
local MAX_RECEIPTS = 50 -- processed developer-product PurchaseIds kept per player (idempotency)

local DataService = {}
DataService.DATA_VERSION = DATA_VERSION
DataService.PlayerLoaded = Signal.new() -- (player, data)

local store = nil
local memoryMode = false
local profiles = {} -- [Player] = { userId, data, canSave, lastSave, saving, releasing }
local memoryStore = {} -- [userId] = data copy (memory mode: survives rejoin within one server)
local pendingReleases = 0

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in v do
		t[deepCopy(k)] = deepCopy(x)
	end
	return t
end
DataService.deepCopy = deepCopy

local function enableMemoryMode(reason: string)
	if memoryMode then
		return
	end
	memoryMode = true
	warn("[DataService] DataStores unavailable (" .. reason .. "). Using in-memory data: progress will NOT persist.")
end

local function isApiAccessError(err): boolean
	local s = tostring(err)
	return string.find(s, "StudioAccessToApisNotAllowed", 1, true) ~= nil
		or string.find(s, "API Services", 1, true) ~= nil
		or string.find(s, "403", 1, true) ~= nil
end

local function keyFor(userId: number): string
	return "player_" .. userId
end

local function withRetries(label: string, fn: () -> any): (boolean, any)
	local lastErr
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if RunService:IsStudio() and isApiAccessError(result) then
			break -- retrying will not help
		end
		warn(string.format("[DataService] %s failed (attempt %d/%d): %s", label, attempt, MAX_RETRIES, tostring(result)))
		if attempt < MAX_RETRIES then
			task.wait(math.min(2 ^ (attempt - 1), 8)) -- 1, 2, 4 s
		end
	end
	return false, lastErr
end

----------------------------------------------------------------------
-- Defaults & migration
----------------------------------------------------------------------
function DataService.defaultData()
	local upgrades = {}
	for key in Config.Upgrades do
		upgrades[key] = 0
	end
	return {
		version = DATA_VERSION,
		coins = Config.Player.StartingCoins,
		upgrades = upgrades,
		ownedCosmetics = {},
		equipped = {},
		creatures = {},
		-- hatching keys are STRING pad indices ("1".."4") so the DataStore JSON stays a dictionary
		-- { eggId, rarity, endsAtUnix (os.time), duration }
		hatching = {},
		stats = { eggsStolen = 0, monstersKilled = 0 },
		-- PurchaseIds of granted developer-product receipts, oldest first (bounded MAX_RECEIPTS)
		processedReceipts = {},
		-- Instant heals bought while no pet was injured; spent by the next HealPetInstant
		instantHeals = 0,
	}
end
DataService.MAX_RECEIPTS = MAX_RECEIPTS

local function num(v, default: number): number
	v = tonumber(v)
	if v == nil or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return v
end

-- MIGRATIONS[n] upgrades a version-n table to version n+1. Version 0 = unversioned prototype
-- data, which already has the v1 shape, so it needs no step.
local MIGRATIONS: { [number]: (any) -> any } = {
	-- [1] = function(data) data.newThing = 0 return data end,
}

-- Upgrades any stored table to the current version and reconciles it against Config
-- (drops unknown ids, fills missing keys, clamps numbers, re-derives creature stats).
function DataService.migrate(raw: any)
	local data = DataService.defaultData()
	if type(raw) ~= "table" then
		return data
	end
	local version = num(raw.version, 0)
	if version > DATA_VERSION then
		warn("[DataService] save is from a newer data version " .. version)
	end
	while version < DATA_VERSION do
		local step = MIGRATIONS[version]
		if step then
			raw = step(raw) or raw
		end
		version += 1
	end

	data.coins = math.max(0, math.floor(num(raw.coins, data.coins)))

	if type(raw.upgrades) == "table" then
		for key, cfg in Config.Upgrades do
			data.upgrades[key] = math.clamp(math.floor(num(raw.upgrades[key], 0)), 0, #cfg.levels)
		end
	end

	if type(raw.ownedCosmetics) == "table" then
		for id, owned in raw.ownedCosmetics do
			if owned and Config.Cosmetics[id] then
				data.ownedCosmetics[id] = true
			end
		end
	end

	if type(raw.equipped) == "table" then
		for cosmeticType, id in raw.equipped do
			local cfg = type(id) == "string" and Config.Cosmetics[id]
			if cfg and cfg.type == cosmeticType and data.ownedCosmetics[id] then
				data.equipped[cosmeticType] = id
			end
		end
	end

	local usedSlots = {}
	local maxSlots = Stats.towerSlots(data)
	if type(raw.creatures) == "table" then
		for uid, c in raw.creatures do
			if type(uid) == "string" and type(c) == "table" and Config.Creatures[c.id] and Config.RarityStatMultiplier[c.rarity] then
				local maxHp, damage = Stats.creatureStats(c.id, c.rarity)
				local injured = math.max(0, math.floor(num(c.injuredWaves, 0)))
				local healEndsAt = if injured > 0 and tonumber(c.healEndsAt) then num(c.healEndsAt, 0) else nil
				local slot = tonumber(c.slot)
				if slot and (slot ~= math.floor(slot) or slot < 1 or slot > maxSlots or usedSlots[slot] or injured > 0) then
					slot = nil
				end
				if slot then
					usedSlots[slot] = true
				end
				data.creatures[uid] = {
					uid = uid,
					id = c.id,
					rarity = c.rarity,
					maxHp = maxHp,
					hp = math.clamp(num(c.hp, maxHp), 0, maxHp),
					damage = damage,
					slot = slot,
					injuredWaves = injured,
					healEndsAt = healEndsAt, -- workspace:GetServerTimeNow() based (Unix epoch), survives servers
				}
			end
		end
	end

	if type(raw.hatching) == "table" then
		for key, h in raw.hatching do
			local pad = tonumber(key)
			if
				pad
				and pad == math.floor(pad)
				and pad >= 1
				and pad <= Config.HatchPads
				and type(h) == "table"
				and Config.Eggs[h.eggId]
				and Config.HatchSeconds[h.rarity]
				and tonumber(h.endsAtUnix)
			then
				data.hatching[tostring(pad)] = {
					eggId = h.eggId,
					rarity = h.rarity,
					endsAtUnix = num(h.endsAtUnix, os.time()),
					duration = math.max(1, num(h.duration, Config.HatchSeconds[h.rarity])),
				}
			end
		end
	end

	if type(raw.stats) == "table" then
		data.stats.eggsStolen = math.max(0, math.floor(num(raw.stats.eggsStolen, 0)))
		data.stats.monstersKilled = math.max(0, math.floor(num(raw.stats.monstersKilled, 0)))
	end

	if type(raw.processedReceipts) == "table" then
		local list = {}
		for _, id in raw.processedReceipts do
			if type(id) == "string" and #id > 0 and #id <= 128 then
				table.insert(list, id)
			end
		end
		local first = math.max(1, #list - MAX_RECEIPTS + 1)
		for i = first, #list do
			table.insert(data.processedReceipts, list[i])
		end
	end
	data.instantHeals = math.clamp(math.floor(num(raw.instantHeals, 0)), 0, 1000)

	data.version = DATA_VERSION
	return data
end

----------------------------------------------------------------------
-- Load / save
----------------------------------------------------------------------
local function loadProfile(player: Player)
	local userId = player.UserId
	local raw = nil
	local canSave = true
	local loadFailed = false

	if not memoryMode and store then
		local ok, result = withRetries("Load " .. userId, function()
			return store:GetAsync(keyFor(userId))
		end)
		if ok then
			raw = result
		elseif RunService:IsStudio() then
			enableMemoryMode(tostring(result))
		else
			warn("[DataService] Could not load data for " .. player.Name .. "; this session will not be saved.")
			canSave = false
			loadFailed = true
		end
	end
	if memoryMode then
		raw = memoryStore[userId] and deepCopy(memoryStore[userId]) or nil
	end

	if player.Parent ~= Players then
		return -- left while loading: never save defaults over their data
	end

	local data = DataService.migrate(raw)
	profiles[player] = {
		userId = userId,
		data = data,
		canSave = canSave,
		lastSave = 0,
		saving = false,
		releasing = false,
	}
	DataService.PlayerLoaded:Fire(player, data)
	if loadFailed then
		notify(player, "danger", "We couldn't load your save. Progress this session won't be saved - please rejoin later.")
	end
end

-- Returns true when the data is known to be stored (DataStore or, in memory mode, the memory copy).
local function saveProfile(profile, isFinal: boolean): boolean
	if not profile.canSave then
		return false
	end
	if memoryMode or not store then
		memoryStore[profile.userId] = deepCopy(profile.data)
		return true
	end
	while profile.saving do
		task.wait(0.2)
	end
	local gap = os.clock() - profile.lastSave
	if gap < MIN_SAVE_GAP then
		if not isFinal then
			return false
		end
		task.wait(MIN_SAVE_GAP - gap)
	end
	profile.saving = true
	local snapshot = deepCopy(profile.data)
	snapshot.version = DATA_VERSION
	local ok, err = withRetries("Save " .. profile.userId, function()
		return store:UpdateAsync(keyFor(profile.userId), function(old)
			-- never clobber a save written by a newer game version
			if type(old) == "table" and num(old.version, 0) > DATA_VERSION then
				return nil
			end
			return snapshot
		end)
	end)
	profile.lastSave = os.clock()
	profile.saving = false
	if not ok then
		if RunService:IsStudio() and isApiAccessError(err) then
			enableMemoryMode(tostring(err))
			memoryStore[profile.userId] = deepCopy(profile.data)
			return true
		end
		warn("[DataService] Save failed for " .. profile.userId .. ": " .. tostring(err))
		return false
	end
	return true
end

local function releaseProfile(player: Player)
	local profile = profiles[player]
	if not profile or profile.releasing then
		return
	end
	profile.releasing = true
	pendingReleases += 1
	local ok, err = pcall(saveProfile, profile, true)
	if not ok then
		warn("[DataService] final save error: " .. tostring(err))
	end
	profiles[player] = nil
	pendingReleases -= 1
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function DataService.get(player: Player)
	local p = profiles[player]
	return p and p.data or nil
end

function DataService.isLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function DataService.waitFor(player: Player, timeout: number?)
	local deadline = os.clock() + (timeout or 15)
	while not profiles[player] and player.Parent == Players and os.clock() < deadline do
		task.wait(0.1)
	end
	return DataService.get(player)
end

function DataService.getLoadedPlayers(): { Player }
	local list = {}
	for player, profile in profiles do
		if not profile.releasing and player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

-- Save right away (waits out the per-key write gap). Yields. Returns true if the data is stored.
-- Used by ProcessReceipt: a purchase is only reported as granted once it has been saved.
function DataService.saveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile or profile.releasing then
		return false
	end
	local ok, result = pcall(saveProfile, profile, true)
	if not ok then
		warn("[DataService] saveNow error: " .. tostring(result))
		return false
	end
	return result == true
end

-- Has this developer-product PurchaseId already been granted to the player?
function DataService.hasReceipt(player: Player, purchaseId: string): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	for _, id in data.processedReceipts do
		if id == purchaseId then
			return true
		end
	end
	return false
end

function DataService.addReceipt(player: Player, purchaseId: string)
	local data = DataService.get(player)
	if not data then
		return
	end
	table.insert(data.processedReceipts, purchaseId)
	while #data.processedReceipts > MAX_RECEIPTS do
		table.remove(data.processedReceipts, 1)
	end
end

-- Debug: wipe the player's progress to defaults. Processed receipts are kept so a reset can
-- never cause a developer product to be granted twice. Callers must rebuild world state.
function DataService.resetData(player: Player)
	local profile = profiles[player]
	if not profile then
		return nil
	end
	local fresh = DataService.defaultData()
	fresh.processedReceipts = profile.data.processedReceipts or {}
	profile.data = fresh
	return fresh
end

function DataService.isMemoryMode(): boolean
	return memoryMode
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
function DataService.init(_services)
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DataStoreName)
	end)
	if ok then
		store = result
	else
		enableMemoryMode(tostring(result))
	end
end

function DataService.start()
	Players.PlayerAdded:Connect(function(player)
		loadProfile(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(loadProfile, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		-- deferred so other services' PlayerRemoving handlers run first
		task.defer(releaseProfile, player)
	end)

	task.spawn(function()
		while true do
			task.wait(Config.AutosaveSeconds)
			for _, profile in profiles do
				if not profile.releasing then
					task.spawn(saveProfile, profile, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		for player in profiles do
			task.spawn(releaseProfile, player)
		end
		local t0 = os.clock()
		while pendingReleases > 0 and os.clock() - t0 < SHUTDOWN_TIMEOUT do
			task.wait(0.2)
		end
	end)
end

return DataService
