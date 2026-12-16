--!nonstrict
-- DebugService: playtest debug menu backend (UI lives in src/client/UI).
--
-- Authorization (re-checked on EVERY DebugAction):
--   (Config.Debug.AllowInStudio and RunService:IsStudio())
--   or (Config.Debug.AllowGameOwner and owner)   owner = user-owned game creator, or rank 255
--                                                 in the owning group (pcall, cached per player)
--   or UserId in Config.Debug.AllowedUserIds
-- Unauthorized calls are ignored and logged once per player.
--
-- DebugState S->C (authorized players only, on join and after every change):
--   { authorized = true, godMode = bool, values = { ValueEntry }, actions = { ActionEntry } }
--   ValueEntry  = { path, label, group, value, min, max, step }
--   ActionEntry = { id, label, group, args = { ArgSpec }?, confirm = bool? }
--   ArgSpec     = { name, type = "number"|"enum"|"string", default?, min?, max?, integer?,
--                   options = { string }?, optional = bool? }
-- DebugAction C->S: (actionId: string, args: { [name]: value }?)
--   "SetValue" { path, value }: whitelisted paths only, clamped + snapped to step, written into
--   the LIVE Config table (services read Config live) or into the debug multipliers below.
--
-- Debug-only multipliers (path "Multipliers.<Name>", read via getMultiplier(name)):
--   HatchTimeMultiplier, HealTimeMultiplier, MonsterHpMultiplier, MonsterSpeedMultiplier,
--   MonsterDamageMultiplier.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local notify = require(script.Parent.Parent.Util.Notify)

local DEBUG_MONSTER_CAP = 30 -- hard per-plot safety cap for debug spawns

local DebugService = {}

local Services
local limiter = RateLimiter.new(10, 1)
local bootConfig = nil -- deep copy of Config taken at init (ResetValues)
local ownerCache = {} -- [Player] = boolean
local loggedUnauthorized = {} -- [userId] = true
local godMode = {} -- [Player] = true

local DEFAULT_MULTIPLIERS = {
	HatchTimeMultiplier = 1,
	HealTimeMultiplier = 1,
	MonsterHpMultiplier = 1,
	MonsterSpeedMultiplier = 1,
	MonsterDamageMultiplier = 1,
}
local multipliers = table.clone(DEFAULT_MULTIPLIERS)

local function deepCopy(v)
	if type(v) ~= "table" then
		return v
	end
	local t = {}
	for k, x in v do
		t[k] = deepCopy(x)
	end
	return t
end

----------------------------------------------------------------------
-- Tunables whitelist
----------------------------------------------------------------------
local TUNABLES = {} -- array of { path, label, group, min, max, step }
local TUNABLE_BY_PATH = {} -- [path] = entry

local function addTunable(path: string, label: string, group: string, min: number, max: number, step: number)
	local entry = { path = path, label = label, group = group, min = min, max = max, step = step }
	table.insert(TUNABLES, entry)
	TUNABLE_BY_PATH[path] = entry
end

local function buildTunables()
	table.clear(TUNABLES)
	table.clear(TUNABLE_BY_PATH)
	addTunable("Cycle.OpenSeconds", "Road open (s)", "Cycle", 10, 900, 5)
	addTunable("Cycle.InvasionSeconds", "Invasion length (s)", "Cycle", 10, 300, 5)
	addTunable("Cycle.WarningSeconds", "Warning countdown (s)", "Cycle", 0, 60, 1)

	addTunable("Waves.BaseCount", "Monsters per wave (base)", "Waves", 0, 30, 1)
	addTunable("Waves.PerCreature", "Extra monsters per pet", "Waves", 0, 5, 0.5)
	addTunable("Waves.SpawnInterval", "Spawn interval (s)", "Waves", 0.2, 10, 0.1)
	addTunable("Waves.WallAttackInterval", "Wall attack interval (s)", "Waves", 0.2, 5, 0.1)
	addTunable("Waves.MaxAlivePerPlot", "Max monsters alive per plot", "Waves", 1, 30, 1)
	addTunable("Multipliers.MonsterHpMultiplier", "Monster HP x", "Waves", 0.1, 10, 0.1)
	addTunable("Multipliers.MonsterSpeedMultiplier", "Monster speed x", "Waves", 0.25, 4, 0.05)
	addTunable("Multipliers.MonsterDamageMultiplier", "Monster damage x", "Waves", 0, 10, 0.1)

	addTunable("Tower.MaxHp", "Tower max HP", "Tower", 50, 5000, 50)
	addTunable("Tower.DestroyedCoinLossPercent", "Coins lost when tower falls (fraction)", "Tower", 0, 1, 0.01)

	for i, zone in Config.Zones do
		addTunable("Zones." .. i .. ".guardianSpeed", (zone.displayName or zone.id) .. " guardian speed", "Guardians", 4, 60, 1)
	end
	addTunable("GuardianFling.HorizontalForce", "Fling horizontal force", "Guardians", 0, 300, 5)
	addTunable("GuardianFling.VerticalForce", "Fling vertical force", "Guardians", 0, 200, 5)
	addTunable("GuardianFling.RagdollSeconds", "Ragdoll time (s)", "Guardians", 0, 5, 0.1)
	addTunable("GuardianReturnSpeed", "Guardian return speed", "Guardians", 4, 60, 1)

	addTunable("CarrySpeedMultiplier", "Carry speed multiplier", "Eggs", 0.3, 1.5, 0.05)
	addTunable("DroppedEggReturnSeconds", "Dropped egg returns after (s)", "Eggs", 1, 60, 1)
	addTunable("EggRespawnSeconds", "Pedestal refill (s)", "Eggs", 1, 120, 1)
	addTunable("Multipliers.HatchTimeMultiplier", "Hatch time x", "Eggs", 0.05, 5, 0.05)

	addTunable("Multipliers.HealTimeMultiplier", "Heal time x", "Pets", 0.05, 5, 0.05)

	addTunable("Player.BaseWalkSpeed", "Base walk speed", "Player", 8, 60, 1)
	addTunable("Player.BaseAttackDamage", "Base attack damage", "Player", 1, 200, 1)
end

-- Resolve "A.B.3.c" to (parentTable, key) inside `root`, or nil.
local function resolveIn(root, path: string)
	local parts = string.split(path, ".")
	local t = root
	for i = 1, #parts - 1 do
		local seg = parts[i]
		local key = tonumber(seg) or seg
		t = type(t) == "table" and t[key] or nil
		if type(t) ~= "table" then
			return nil, nil
		end
	end
	local last = parts[#parts]
	return t, tonumber(last) or last
end

local function resolve(path: string)
	local prefix = "Multipliers."
	if string.sub(path, 1, #prefix) == prefix then
		local name = string.sub(path, #prefix + 1)
		if DEFAULT_MULTIPLIERS[name] then
			return multipliers, name
		end
		return nil, nil
	end
	return resolveIn(Config, path)
end

local function getValue(path: string): number?
	local t, key = resolve(path)
	local v = t and t[key]
	return if type(v) == "number" then v else nil
end

local function snap(entry, value: number): number
	local v = math.clamp(value, entry.min, entry.max)
	if entry.step > 0 then
		v = entry.min + math.floor((v - entry.min) / entry.step + 0.5) * entry.step
		v = math.clamp(v, entry.min, entry.max)
	end
	return tonumber(string.format("%.4f", v)) or v
end

----------------------------------------------------------------------
-- Actions
----------------------------------------------------------------------
local function rarityOptions()
	return table.clone(Config.Rarities)
end

local function monsterOptions()
	local list = {}
	for id in Config.Monsters do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

local ACTIONS -- built in buildActions()
local HANDLERS = {}

local function buildActions()
	ACTIONS = {
		{ id = "AddCoins", label = "Add coins", group = "Economy", args = { { name = "amount", type = "number", default = 1000, min = -10000000, max = 10000000, integer = true } } },
		{ id = "SetCoins", label = "Set coins", group = "Economy", args = { { name = "amount", type = "number", default = 0, min = 0, max = 1000000000, integer = true } } },
		{ id = "SkipToWarning", label = "Skip to warning", group = "Cycle" },
		{ id = "StartInvasionNow", label = "Start invasion now", group = "Cycle" },
		{ id = "EndInvasionNow", label = "End invasion now", group = "Cycle" },
		{ id = "InstantHatchAll", label = "Hatch all my eggs now", group = "Eggs" },
		{ id = "GiveEgg", label = "Give egg (in hands)", group = "Eggs", args = { { name = "rarity", type = "enum", options = rarityOptions(), default = "Common" } } },
		{ id = "GivePet", label = "Give pet", group = "Pets", args = { { name = "rarity", type = "enum", options = rarityOptions(), default = "Common" } } },
		{ id = "HealAllPets", label = "Heal all pets", group = "Pets" },
		{ id = "InjureRandomPet", label = "Injure a random pet", group = "Pets" },
		{ id = "SimulateInstantHeal", label = "Simulate instant heal (no Robux)", group = "Pets", args = { { name = "uid", type = "string", optional = true } } },
		{ id = "DamageTower", label = "Damage my tower", group = "Tower", args = { { name = "amount", type = "number", default = 100, min = 1, max = 100000, integer = true } } },
		{ id = "RepairTower", label = "Repair my tower", group = "Tower" },
		{ id = "SpawnMonster", label = "Spawn monster at my plot", group = "Monsters", args = { { name = "monsterId", type = "enum", options = monsterOptions(), default = "GoblinGrunt" } } },
		{ id = "KillAllMonsters", label = "Kill all monsters (my plot)", group = "Monsters" },
		{ id = "ToggleGodMode", label = "Toggle god mode", group = "Player" },
		{ id = "TeleportToZone", label = "Teleport to zone (0 = home)", group = "Player", args = { { name = "index", type = "number", default = 1, min = 0, max = #Config.Zones, integer = true } } },
		{ id = "ResetGuardians", label = "Reset guardians", group = "World" },
		{ id = "ResetMyData", label = "Reset my data", group = "Danger", confirm = true },
		{ id = "ResetValues", label = "Reset all tunables", group = "Danger", confirm = true },
	}
end

local ACTION_BY_ID = {}

-- Validate/normalise `args` against the action's ArgSpec list. Returns table or nil.
local function validateArgs(action, args)
	if args ~= nil and type(args) ~= "table" then
		return nil
	end
	args = args or {}
	local out = {}
	for _, spec in action.args or {} do
		local v = args[spec.name]
		if v == nil then
			if spec.optional then
				continue
			end
			v = spec.default
		end
		if spec.type == "number" then
			if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
				return nil
			end
			if spec.integer then
				v = math.floor(v + 0.5)
			end
			if (spec.min and v < spec.min) or (spec.max and v > spec.max) then
				return nil
			end
		elseif spec.type == "enum" then
			if type(v) ~= "string" or not table.find(spec.options, v) then
				return nil
			end
		elseif spec.type == "string" then
			if type(v) ~= "string" or #v == 0 or #v > 64 then
				return nil
			end
		end
		out[spec.name] = v
	end
	return out
end

----------------------------------------------------------------------
-- Authorization
----------------------------------------------------------------------
local function computeOwner(player: Player): boolean
	if game.CreatorType == Enum.CreatorType.User then
		return game.CreatorId ~= 0 and player.UserId == game.CreatorId
	elseif game.CreatorType == Enum.CreatorType.Group and game.CreatorId ~= 0 then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		return ok and rank == 255
	end
	return false
end

-- Non-yielding. The owner part uses the value cached on join.
function DebugService.isAuthorized(player: Player?): boolean
	if not player or player.Parent ~= Players then
		return false
	end
	local cfg = Config.Debug
	if not cfg then
		return false
	end
	if cfg.AllowInStudio and RunService:IsStudio() then
		return true
	end
	if cfg.AllowGameOwner and ownerCache[player] then
		return true
	end
	if type(cfg.AllowedUserIds) == "table" and table.find(cfg.AllowedUserIds, player.UserId) then
		return true
	end
	return false
end

function DebugService.isGodMode(player: Player?): boolean
	return player ~= nil and godMode[player] == true
end

function DebugService.getMultiplier(name: string): number
	local v = multipliers[name]
	return if type(v) == "number" then v else 1
end

----------------------------------------------------------------------
-- State broadcast
----------------------------------------------------------------------
local function buildState(player: Player)
	local values = {}
	for _, entry in TUNABLES do
		table.insert(values, {
			path = entry.path,
			label = entry.label,
			group = entry.group,
			value = getValue(entry.path) or entry.min,
			min = entry.min,
			max = entry.max,
			step = entry.step,
		})
	end
	return {
		authorized = true,
		godMode = DebugService.isGodMode(player),
		values = values,
		actions = ACTIONS,
	}
end

function DebugService.sendState(player: Player)
	if DebugService.isAuthorized(player) then
		Remotes.get("DebugState"):FireClient(player, buildState(player))
	end
end

local function broadcast()
	for _, player in Players:GetPlayers() do
		DebugService.sendState(player)
	end
end

----------------------------------------------------------------------
-- Live value side effects
----------------------------------------------------------------------
local function refreshAllSpeeds()
	for _, player in Services.Data.getLoadedPlayers() do
		Services.Player.refreshSpeed(player)
	end
end

local function afterValueChanged(path: string)
	if path == "Player.BaseWalkSpeed" or path == "CarrySpeedMultiplier" then
		refreshAllSpeeds()
	elseif path == "Tower.MaxHp" then
		Services.Tower.onMaxHpChanged()
	end
	-- everything else is read live by its service (cycle durations apply from the next phase)
end

local function setValue(path: string, value: number): (boolean, number?)
	local entry = TUNABLE_BY_PATH[path]
	if not entry then
		return false, nil
	end
	local t, key = resolve(path)
	if not t or type(t[key]) ~= "number" then
		return false, nil
	end
	local v = snap(entry, value)
	t[key] = v
	afterValueChanged(path)
	return true, v
end

local function resetValues()
	for _, entry in TUNABLES do
		local prefix = "Multipliers."
		if string.sub(entry.path, 1, #prefix) == prefix then
			continue
		end
		local src, srcKey = resolveIn(bootConfig, entry.path)
		local dst, dstKey = resolveIn(Config, entry.path)
		if src and dst and type(src[srcKey]) == "number" then
			dst[dstKey] = src[srcKey]
		end
	end
	for name, v in DEFAULT_MULTIPLIERS do
		multipliers[name] = v
	end
	refreshAllSpeeds()
	Services.Tower.onMaxHpChanged()
end

----------------------------------------------------------------------
-- Action handlers: (player, args) -> (ok, message?)
----------------------------------------------------------------------
local function needData(player: Player)
	return Services.Data.get(player)
end

HANDLERS.AddCoins = function(player, args)
	local data = needData(player)
	if not data then
		return false, "Data not loaded."
	end
	data.coins = math.max(0, data.coins + args.amount)
	Services.State.markDirty(player)
	return true, string.format("Coins: %d", data.coins)
end

HANDLERS.SetCoins = function(player, args)
	local data = needData(player)
	if not data then
		return false, "Data not loaded."
	end
	data.coins = args.amount
	Services.State.markDirty(player)
	return true, string.format("Coins: %d", data.coins)
end

HANDLERS.SkipToWarning = function()
	local ok = Services.Invasion.forcePhase("Warning")
	return ok, if ok then "Skipping to warning." else "Already in the warning phase."
end

HANDLERS.StartInvasionNow = function()
	if Services.Invasion.getPhase() == "Invasion" then
		return false, "An invasion is already running."
	end
	return Services.Invasion.forcePhase("Invasion"), "Starting invasion."
end

HANDLERS.EndInvasionNow = function()
	if Services.Invasion.getPhase() ~= "Invasion" then
		return false, "No invasion is running."
	end
	return Services.Invasion.forcePhase("Open"), "Ending invasion."
end

HANDLERS.InstantHatchAll = function(player)
	local n = Services.Hatch.finishAll(player)
	return n > 0, if n > 0 then string.format("%d egg(s) hatched.", n) else "No eggs are hatching."
end

HANDLERS.HealAllPets = function(player)
	local data = needData(player)
	if not data then
		return false, "Data not loaded."
	end
	local n = 0
	for uid, c in data.creatures do
		if Services.Heal.isInjured(c) and Services.Heal.healNow(player, uid, true) then
			n += 1
		end
	end
	return true, string.format("Healed %d pet(s).", n)
end

HANDLERS.InjureRandomPet = function(player)
	local data = needData(player)
	if not data then
		return false, "Data not loaded."
	end
	local healthy = {}
	for uid, c in data.creatures do
		if (c.injuredWaves or 0) == 0 then
			table.insert(healthy, uid)
		end
	end
	if #healthy == 0 then
		return false, "No healthy pet to injure."
	end
	local uid = healthy[math.random(1, #healthy)]
	return Services.Tower.injure(player, uid), nil
end

HANDLERS.SimulateInstantHeal = function(player, args)
	local result = Services.Monetization.grantInstantHeal(player, args.uid)
	return true, "Instant heal: " .. result
end

HANDLERS.DamageTower = function(player, args)
	if not Services.Plot.getPlotIndex(player) then
		return false, "You have no plot."
	end
	Services.Tower.damageTower(player, args.amount, true)
	return true, nil
end

HANDLERS.RepairTower = function(player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	if not plotIndex then
		return false, "You have no plot."
	end
	Services.Tower.repairTower(plotIndex, false)
	return true, "Tower repaired."
end

HANDLERS.GiveEgg = function(player, args)
	local ok, msg = Services.Egg.giveDebugEgg(player, args.rarity)
	return ok, msg or (args.rarity .. " egg given.")
end

HANDLERS.GivePet = function(player, args)
	local ids = {}
	for id in Config.Creatures do
		table.insert(ids, id)
	end
	table.sort(ids)
	if #ids == 0 then
		return false, "No pets configured."
	end
	local id = ids[math.random(1, #ids)]
	local uid = Services.Hatch.addCreature(player, id, args.rarity)
	if not uid then
		return false, "Your pet collection is full."
	end
	Services.State.markDirty(player)
	return true, string.format("Got a %s %s.", args.rarity, Config.Creatures[id].displayName or id)
end

HANDLERS.SpawnMonster = function(player, args)
	local plotIndex = Services.Plot.getPlotIndex(player)
	if not plotIndex then
		return false, "You have no plot."
	end
	if Services.Monster.countForPlot(plotIndex) >= DEBUG_MONSTER_CAP then
		return false, "Too many monsters on your plot already."
	end
	local rec = Services.Monster.spawn(args.monsterId, plotIndex, player)
	return rec ~= nil, if rec then nil else "Spawn failed (monster path missing?)."
end

HANDLERS.KillAllMonsters = function(player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	if not plotIndex then
		return false, "You have no plot."
	end
	return true, string.format("Killed %d monster(s).", Services.Monster.killAllOnPlot(plotIndex))
end

HANDLERS.ToggleGodMode = function(player)
	godMode[player] = if godMode[player] then nil else true
	return true, if godMode[player] then "God mode ON." else "God mode OFF."
end

HANDLERS.TeleportToZone = function(player, args)
	local index = args.index
	if index == 0 then
		Services.Player.teleportHome(player)
		return true, nil
	end
	local char, root = MapUtil.getAliveCharacter(player)
	local ground = MapUtil.find(MapUtil.getZone(index), "Ground")
	if not char or not root or not ground or not ground:IsA("BasePart") then
		return false, "Can't teleport there."
	end
	char:PivotTo(CFrame.new(MapUtil.topOf(ground) + Vector3.new(0, 4, 0)))
	root.AssemblyLinearVelocity = Vector3.zero
	return true, nil
end

HANDLERS.ResetGuardians = function()
	Services.Guardian.sendAllHome()
	return true, "Guardians reset."
end

HANDLERS.ResetMyData = function(player)
	if not Services.Data.get(player) then
		return false, "Data not loaded."
	end
	Services.Egg.drop(player, nil, "reset")
	Services.Tower.clearPlaced(player)
	Services.Data.resetData(player)
	Services.Tower.refreshSlots(player)
	Services.Hatch.rerender(player)
	Services.Cosmetic.applyCharacter(player)
	Services.Cosmetic.applyBaseColor(player)
	Services.Player.refreshSpeed(player)
	Services.State.markDirty(player)
	return true, "Your data was reset."
end

HANDLERS.ResetValues = function()
	resetValues()
	return true, "All tunables restored."
end

----------------------------------------------------------------------
-- Remote handling
----------------------------------------------------------------------
local function onDebugAction(player: Player, actionId, args)
	if not DebugService.isAuthorized(player) then
		if not loggedUnauthorized[player.UserId] then
			loggedUnauthorized[player.UserId] = true
			warn(string.format("[DebugService] unauthorized DebugAction from %s (%d) ignored", player.Name, player.UserId))
		end
		return
	end
	if not limiter:check(player) or type(actionId) ~= "string" then
		return
	end

	if actionId == "SetValue" then
		if type(args) ~= "table" or type(args.path) ~= "string" or #args.path > 80 then
			return
		end
		local v = args.value
		if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
			return
		end
		local ok = setValue(args.path, v)
		if ok then
			broadcast()
		end
		return
	end

	local action = ACTION_BY_ID[actionId]
	local handler = HANDLERS[actionId]
	if not action or not handler then
		return
	end
	local clean = validateArgs(action, args)
	if not clean then
		notify(player, "warning", "Debug: invalid arguments for " .. actionId)
		return
	end
	local okCall, ok, msg = pcall(handler, player, clean)
	if not okCall then
		warn("[DebugService] " .. actionId .. " failed: " .. tostring(ok))
		notify(player, "danger", "Debug: " .. actionId .. " failed (see server output).")
		return
	end
	if msg then
		notify(player, if ok then "success" else "warning", "Debug: " .. msg)
	end
	if actionId == "ResetValues" then
		broadcast()
	elseif actionId == "ToggleGodMode" then
		DebugService.sendState(player)
	end
end

local function onPlayerLoaded(player: Player)
	if player.Parent ~= Players then
		return
	end
	if Config.Debug and Config.Debug.AllowGameOwner then
		ownerCache[player] = computeOwner(player) -- may yield (group rank)
	end
	if player.Parent ~= Players then
		return
	end
	if DebugService.isAuthorized(player) then
		DebugService.sendState(player)
		Services.State.markDirty(player) -- PlayerState.isDebugger
	end
end

function DebugService.init(services)
	Services = services
	bootConfig = deepCopy(Config)
	buildTunables()
	buildActions()
	for _, action in ACTIONS do
		ACTION_BY_ID[action.id] = action
	end
end

function DebugService.start()
	Remotes.get("DebugAction").OnServerEvent:Connect(onDebugAction)
	Services.Data.PlayerLoaded:Connect(function(player)
		task.spawn(onPlayerLoaded, player)
	end)
	for _, player in Services.Data.getLoadedPlayers() do
		task.spawn(onPlayerLoaded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		ownerCache[player] = nil
		godMode[player] = nil
	end)
end

return DebugService
