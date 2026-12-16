--!strict
-- Stats: derived numbers from PlayerData + Config (upgrade values, creature stats).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Stats = {}

-- Read live (Config can be tuned at runtime by the debug menu), so no values are cached here.
local function defaultUpgradeValue(key: string): number
	if key == "WalkSpeed" then
		return Config.Player.BaseWalkSpeed
	elseif key == "TowerSlots" then
		return Config.TowerSlots.Start
	end
	return 1
end

function Stats.upgradeLevel(data: any, key: string): number
	local upgrades = data and data.upgrades
	local lvl = upgrades and upgrades[key]
	return if type(lvl) == "number" then lvl else 0
end

-- Current effective value of an upgrade (base value at level 0).
function Stats.upgradeValue(data: any, key: string): number
	local lvl = Stats.upgradeLevel(data, key)
	local cfg = (Config.Upgrades :: any)[key]
	if lvl > 0 and cfg and cfg.levels[lvl] then
		return cfg.levels[lvl].value
	end
	return defaultUpgradeValue(key)
end

function Stats.towerSlots(data: any): number
	return math.clamp(Stats.upgradeValue(data, "TowerSlots"), 1, Config.TowerSlots.Max)
end

-- maxHp, damage for a creature id at a rarity.
function Stats.creatureStats(creatureId: string, rarity: string): (number, number)
	local cfg = (Config.Creatures :: any)[creatureId]
	local mult = (Config.RarityStatMultiplier :: any)[rarity] or 1
	if not cfg then
		return 100, 5
	end
	return math.floor(cfg.hp * mult + 0.5), math.floor(cfg.damage * mult * 10 + 0.5) / 10
end

return Stats
