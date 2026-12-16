--!nonstrict
-- HealService: paying coins to heal an injured pet ("creature" in code, "Pet" in all text).
--   HealPet(uid) C->S: pet must be the player's, injured (injuredWaves > 0) and not already
--     healing; costs Config.Heal.CoinCost[rarity]; sets creature.healEndsAt =
--     GetServerTimeNow() + Config.Heal.Seconds[rarity] x debug HealTimeMultiplier (persisted).
--   A TICK loop finishes due heals (also right after load if the timer ran out while offline).
--   healNow() is the shared "pet is healthy again" path (coin timer, instant heal, debug).
--   Natural recovery (TowerService.endOfWave) also clears healEndsAt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local notify = require(script.Parent.Parent.Util.Notify)

local TICK = 0.5

local HealService = {}

local Services
local limiter = RateLimiter.new(4, 1)

local function petName(creature): string
	local cfg = Config.Creatures[creature.id]
	return cfg and cfg.displayName or tostring(creature.id)
end
HealService.petName = petName

-- Is this pet injured right now?
function HealService.isInjured(creature): boolean
	return creature ~= nil and (creature.injuredWaves or 0) > 0
end

-- Make the pet healthy immediately. Returns true if it was injured.
function HealService.healNow(player: Player, uid: string, silent: boolean?): boolean
	local data = Services.Data.get(player)
	local creature = data and data.creatures[uid]
	if not creature or not HealService.isInjured(creature) then
		return false
	end
	creature.injuredWaves = 0
	creature.hp = creature.maxHp
	creature.healEndsAt = nil
	if not silent then
		notify(player, "success", petName(creature) .. " is healed!")
	end
	Services.State.markDirty(player)
	return true
end

-- The injured pet with the most remaining injury (most waves left, then latest heal timer / none).
function HealService.mostInjured(player: Player): string?
	local data = Services.Data.get(player)
	if not data then
		return nil
	end
	local bestUid, bestWaves, bestEnds = nil, 0, -math.huge
	for uid, c in data.creatures do
		if HealService.isInjured(c) then
			-- a pet without a running heal timer has more "remaining" than one that is healing
			local ends = c.healEndsAt or math.huge
			if c.injuredWaves > bestWaves or (c.injuredWaves == bestWaves and ends > bestEnds) then
				bestUid, bestWaves, bestEnds = uid, c.injuredWaves, ends
			end
		end
	end
	return bestUid
end

-- Start a coin heal. Returns ok, message.
function HealService.startHeal(player: Player, uid: string): (boolean, string?)
	local data = Services.Data.get(player)
	if not data then
		return false, nil
	end
	local creature = data.creatures[uid]
	if not creature then
		return false, "Unknown pet."
	end
	if not HealService.isInjured(creature) then
		return false, petName(creature) .. " isn't injured."
	end
	if creature.healEndsAt then
		return false, petName(creature) .. " is already healing."
	end
	local cost = Config.Heal.CoinCost[creature.rarity]
	local seconds = Config.Heal.Seconds[creature.rarity]
	if type(cost) ~= "number" or type(seconds) ~= "number" then
		return false, "This pet can't be healed."
	end
	if data.coins < cost then
		return false, string.format("Not enough coins (%d needed).", cost)
	end
	data.coins -= cost
	local duration = math.max(1, seconds * Services.Debug.getMultiplier("HealTimeMultiplier"))
	creature.healEndsAt = workspace:GetServerTimeNow() + duration
	Services.State.markDirty(player)
	return true, string.format("Healing %s... ready in %ds.", petName(creature), math.ceil(duration))
end

local function tick()
	local now = workspace:GetServerTimeNow()
	for _, player in Services.Data.getLoadedPlayers() do
		local data = Services.Data.get(player)
		if data then
			for uid, c in data.creatures do
				if c.healEndsAt then
					if not HealService.isInjured(c) then
						c.healEndsAt = nil
						Services.State.markDirty(player)
					elseif now >= c.healEndsAt then
						HealService.healNow(player, uid)
					end
				end
			end
		end
	end
end

function HealService.init(services)
	Services = services
end

function HealService.start()
	Remotes.get("HealPet").OnServerEvent:Connect(function(player, uid)
		if not limiter:check(player) then
			return
		end
		if type(uid) ~= "string" or #uid == 0 or #uid > 64 then
			return
		end
		local ok, msg = HealService.startHeal(player, uid)
		if msg then
			notify(player, if ok then "info" else "warning", msg)
		end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			acc = 0
			tick()
		end
	end)
end

return HealService
