--!strict
-- Stats: derived numbers from PlayerData + Config (upgrade values, creature stats).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local Stats = {}

local DEFAULT_UPGRADE_VALUE: { [string]: number } = {
	WalkSpeed = Config.Player.BaseWalkSpeed,
	Defense = 1,
	Damage = 1,
	TowerSlots = Config.TowerSlots.Start,
	HatchSpeed = 1,
}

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
	return DEFAULT_UPGRADE_VALUE[key] or 1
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
