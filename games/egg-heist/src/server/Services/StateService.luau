--!nonstrict
-- StateService: builds the PlayerState snapshot (shape in ARCHITECTURE.md) and pushes it to
-- the owning client via StateUpdate, debounced to at most one send per MIN_INTERVAL.
-- Other services mutate PlayerData and then call Services.State.markDirty(player).
--
-- NOTE on `hatching`: remotes truncate arrays at the first nil, so a sparse { [3] = ... }
-- table would arrive empty. The snapshot therefore sends a dense array of length
-- Config.HatchPads where an empty pad is `false`:  hatching[padIndex] -> entry | false.
-- Entries also carry `padIndex`, `duration` and `ready`.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Stats = require(script.Parent.Parent.Util.Stats)

local MIN_INTERVAL = 0.2 -- max 5 sends / second

local StateService = {}

local Services
local lastSent = {} -- [Player] = os.clock()
local scheduled = {} -- [Player] = true
local getStateLimiter = RateLimiter.new(4, 2)

local function copyFlat(t)
	local out = {}
	if type(t) == "table" then
		for k, v in t do
			out[k] = v
		end
	end
	return out
end

function StateService.snapshot(player: Player)
	local data = Services.Data.get(player)
	if not data then
		return nil
	end
	local now = workspace:GetServerTimeNow()
	local unixNow = os.time()

	local creatures = {}
	for uid, c in data.creatures do
		creatures[uid] = {
			uid = c.uid,
			id = c.id,
			rarity = c.rarity,
			hp = c.hp,
			maxHp = c.maxHp,
			damage = c.damage,
			slot = c.slot,
			injuredWaves = c.injuredWaves,
			healEndsAt = c.healEndsAt, -- server time (workspace:GetServerTimeNow) while a coin heal runs
		}
	end

	local hatching = table.create(Config.HatchPads, false)
	for pad = 1, Config.HatchPads do
		local h = data.hatching[tostring(pad)]
		if h then
			local endsAt = Services.Hatch.getServerEndsAt(player, pad) or (now + math.max(0, h.endsAtUnix - unixNow))
			hatching[pad] = {
				padIndex = pad,
				eggId = h.eggId,
				rarity = h.rarity,
				endsAt = endsAt,
				duration = h.duration,
				ready = endsAt <= now,
			}
		end
	end

	local tower = Services.Tower.getTowerState(player)

	return {
		coins = data.coins,
		plotIndex = Services.Plot.getPlotIndex(player),
		upgrades = copyFlat(data.upgrades),
		ownedCosmetics = copyFlat(data.ownedCosmetics),
		equipped = copyFlat(data.equipped),
		towerSlots = Stats.towerSlots(data),
		creatures = creatures,
		hatching = hatching,
		carrying = Services.Egg.getCarrying(player),
		stats = copyFlat(data.stats),
		towerHp = tower.hp,
		towerMaxHp = tower.maxHp,
		towerDestroyed = tower.destroyed,
		isDebugger = Services.Debug.isAuthorized(player),
		instantHeals = data.instantHeals or 0, -- prepaid instant heals (bought with no pet injured)
	}
end

local function send(player: Player)
	scheduled[player] = nil
	if player.Parent ~= Players then
		return
	end
	local snap = StateService.snapshot(player)
	if not snap then
		return
	end
	lastSent[player] = os.clock()
	Remotes.get("StateUpdate"):FireClient(player, snap)
end

function StateService.markDirty(player: Player?)
	if not player or scheduled[player] then
		return
	end
	scheduled[player] = true
	local delay = math.max(0, (lastSent[player] or 0) + MIN_INTERVAL - os.clock())
	task.delay(delay, send, player)
end

function StateService.init(services)
	Services = services
end

function StateService.start()
	Remotes.get("GetState").OnServerInvoke = function(player)
		if not getStateLimiter:check(player) then
			return nil
		end
		Services.Data.waitFor(player, 15)
		return StateService.snapshot(player)
	end
	Services.Data.PlayerLoaded:Connect(function(player)
		StateService.markDirty(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSent[player] = nil
		scheduled[player] = nil
	end)
end

return StateService
