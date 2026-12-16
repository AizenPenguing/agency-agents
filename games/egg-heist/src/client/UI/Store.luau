-- Store: client-side copy of PlayerState (ARCHITECTURE.md) + a few client-only facts
-- (current zone, cycle phase). Modules read Store.state and listen to the signals.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Signal = require(script.Parent.Signal)

local Store = {}

Store.changed = Signal.new() -- (state, prevState)
Store.cycleChanged = Signal.new() -- (phase, endsAt, prevPhase)
Store.zoneChanged = Signal.new() -- (zoneIndex, prevZoneIndex)

Store.version = 0 -- number of snapshots received (0 = still loading)
Store.zone = 0
Store.cycle = { phase = nil :: string?, endsAt = 0 }

local function sanitize(s: any)
	if type(s) ~= "table" then
		s = {}
	end
	s.coins = tonumber(s.coins) or 0
	s.upgrades = type(s.upgrades) == "table" and s.upgrades or {}
	s.ownedCosmetics = type(s.ownedCosmetics) == "table" and s.ownedCosmetics or {}
	s.equipped = type(s.equipped) == "table" and s.equipped or {}
	s.towerSlots = tonumber(s.towerSlots) or Config.TowerSlots.Start
	s.creatures = type(s.creatures) == "table" and s.creatures or {}
	s.hatching = type(s.hatching) == "table" and s.hatching or {}
	s.stats = type(s.stats) == "table" and s.stats or {}
	s.towerHp = tonumber(s.towerHp)
	s.towerMaxHp = tonumber(s.towerMaxHp)
	s.towerDestroyed = s.towerDestroyed == true
	s.plotIndex = tonumber(s.plotIndex)
	s.instantHeals = tonumber(s.instantHeals) or 0
	s.isDebugger = s.isDebugger == true
	if type(s.carrying) ~= "table" then
		s.carrying = nil
	end
	-- creatures may arrive keyed by uid without a uid field; normalise
	for uid, c in s.creatures do
		if type(c) == "table" and c.uid == nil then
			c.uid = tostring(uid)
		end
	end
	return s
end

Store.state = sanitize(nil)

function Store.set(newState: any)
	local prev = Store.state
	Store.state = sanitize(newState)
	Store.version += 1
	Store.changed:Fire(Store.state, prev)
end

function Store.setCycle(phase: any, endsAt: any)
	if type(phase) ~= "string" then
		return
	end
	local prevPhase = Store.cycle.phase
	Store.cycle.phase = phase
	Store.cycle.endsAt = tonumber(endsAt) or 0
	Store.cycleChanged:Fire(phase, Store.cycle.endsAt, prevPhase)
end

function Store.setZone(zone: any)
	local z = tonumber(zone) or 0
	local prev = Store.zone
	Store.zone = z
	Store.zoneChanged:Fire(z, prev)
end

----------------------------------------------------------------------
-- Derived helpers (pure reads of Store.state + Config)
----------------------------------------------------------------------
local rarityRank = {}
for i, r in Config.Rarities do
	rarityRank[r] = i
end

function Store.rarityRank(r: string?): number
	return (r and rarityRank[r]) or 0
end

function Store.rarityColor(r: string?): Color3
	return (r and Config.RarityColors[r]) or Color3.fromRGB(200, 200, 200)
end

function Store.upgradeLevel(key: string): number
	return tonumber(Store.state.upgrades[key]) or 0
end

function Store.creatureName(id: string?): string
	local def = id and Config.Creatures[id]
	return def and def.displayName or (id or "???")
end

function Store.eggName(id: string?): string
	local def = id and Config.Eggs[id]
	return def and def.displayName or (id or "Egg")
end

-- { [slot]: creature }
function Store.slotMap()
	local map = {}
	for _, c in Store.state.creatures do
		if type(c) == "table" and c.slot then
			map[c.slot] = c
		end
	end
	return map
end

-- Inventory (not on tower), sorted rarity desc -> healthy first -> name -> uid.
function Store.inventory()
	local list = {}
	for _, c in Store.state.creatures do
		if type(c) == "table" and not c.slot then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		local ra, rb = Store.rarityRank(a.rarity), Store.rarityRank(b.rarity)
		if ra ~= rb then
			return ra > rb
		end
		local ia, ib = (a.injuredWaves or 0) > 0, (b.injuredWaves or 0) > 0
		if ia ~= ib then
			return ib
		end
		local na, nb = Store.creatureName(a.id), Store.creatureName(b.id)
		if na ~= nb then
			return na < nb
		end
		return tostring(a.uid) < tostring(b.uid)
	end)
	return list
end

-- Healing helpers (Config.Heal). healEndsAt is server time (workspace:GetServerTimeNow()).
function Store.isInjured(c): boolean
	return type(c) == "table" and (tonumber(c.injuredWaves) or 0) > 0
end

function Store.healEndsAt(c): number?
	if type(c) ~= "table" then
		return nil
	end
	return tonumber(c.healEndsAt)
end

function Store.healCost(c): number
	local cost = Config.Heal and Config.Heal.CoinCost
	return (cost and c and cost[c.rarity]) or 0
end

function Store.healSeconds(c): number
	local secs = Config.Heal and Config.Heal.Seconds
	return (secs and c and secs[c.rarity]) or 0
end

-- Injured pets (incl. ones being healed): healing first (soonest done), then rarity desc, then name.
function Store.injuredList()
	local list = {}
	for _, c in Store.state.creatures do
		if Store.isInjured(c) then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		local ha, hb = Store.healEndsAt(a), Store.healEndsAt(b)
		if (ha ~= nil) ~= (hb ~= nil) then
			return ha ~= nil
		end
		if ha and hb and ha ~= hb then
			return ha < hb
		end
		local ra, rb = Store.rarityRank(a.rarity), Store.rarityRank(b.rarity)
		if ra ~= rb then
			return ra > rb
		end
		local na, nb = Store.creatureName(a.id), Store.creatureName(b.id)
		if na ~= nb then
			return na < nb
		end
		return tostring(a.uid) < tostring(b.uid)
	end)
	return list
end

function Store.creatureCount(): number
	local n = 0
	for _ in Store.state.creatures do
		n += 1
	end
	return n
end

function Store.firstFreeSlot(): number?
	local map = Store.slotMap()
	for i = 1, math.min(Store.state.towerSlots, Config.TowerSlots.Max) do
		if not map[i] then
			return i
		end
	end
	return nil
end

return Store
