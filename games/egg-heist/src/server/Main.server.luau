--!nonstrict
-- Server bootstrap: remotes -> map -> services (init all, then start all). No game logic here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

Remotes.init()

local worldFolder = script.Parent:FindFirstChild("World")
local worldBuilderModule = worldFolder and worldFolder:FindFirstChild("WorldBuilder")
if worldBuilderModule then
	local ok, err = pcall(function()
		require(worldBuilderModule).build()
	end)
	if not ok then
		warn("[Main] WorldBuilder.build() failed: " .. tostring(err))
	end
else
	warn("[Main] Server.World.WorldBuilder not found; the map will be missing")
end

local ServicesFolder = script.Parent.Services

-- Shared registry: every service receives this table in init() and reaches its peers through it.
-- Order matters for start(): Data starts LAST so every PlayerLoaded listener is connected first.
local ORDER = {
	{ "State", "StateService" },
	{ "Debug", "DebugService" }, -- early: snapshots Config at init (ResetValues) before anything tunes it
	{ "Plot", "PlotService" },
	{ "Player", "PlayerService" },
	{ "Cosmetic", "CosmeticService" },
	{ "Zone", "ZoneService" },
	{ "Egg", "EggService" },
	{ "Guardian", "GuardianService" },
	{ "Hatch", "HatchService" },
	{ "Tower", "TowerService" },
	{ "Monster", "MonsterService" },
	{ "Invasion", "InvasionService" },
	{ "Combat", "CombatService" },
	{ "Shop", "ShopService" },
	{ "Heal", "HealService" },
	{ "Monetization", "MonetizationService" },
	{ "Data", "DataService" },
}

local Services = {}
for _, entry in ORDER do
	Services[entry[1]] = require(ServicesFolder[entry[2]])
end

for _, entry in ORDER do
	Services[entry[1]].init(Services)
end

for _, entry in ORDER do
	local ok, err = pcall(Services[entry[1]].start)
	if not ok then
		warn(string.format("[Main] %s.start() failed: %s", entry[2], tostring(err)))
	end
end

print("[EggHeist] server ready")
