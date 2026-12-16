--!nonstrict
-- ShopService: PurchaseRequest(itemId) and EquipCosmetic(type, id) remotes + the shop stall prompt.
--   Upgrade keys (Config.Upgrades) buy the next level and apply immediately.
--   Cosmetic ids (Config.Cosmetics) are bought once and auto-equipped.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Stats = require(script.Parent.Parent.Util.Stats)
local notify = require(script.Parent.Parent.Util.Notify)

local COSMETIC_TYPES = { Trail = true, Hat = true, BaseColor = true }

local ShopService = {}

local Services
local purchaseLimiter = RateLimiter.new(4, 1)
local equipLimiter = RateLimiter.new(4, 1)

local function applyUpgrade(player: Player, key: string)
	if key == "WalkSpeed" then
		Services.Player.refreshSpeed(player)
	elseif key == "TowerSlots" then
		Services.Tower.refreshSlots(player)
	end
	-- Damage / Defense / HatchSpeed are read live from PlayerData when used
end

function ShopService.purchase(player: Player, itemId: string)
	local data = Services.Data.get(player)
	if not data then
		return
	end

	local upgrade = Config.Upgrades[itemId]
	if upgrade then
		local level = Stats.upgradeLevel(data, itemId)
		local nextLevel = upgrade.levels[level + 1]
		if not nextLevel then
			notify(player, "info", upgrade.displayName .. " is already maxed!")
			return
		end
		if data.coins < nextLevel.cost then
			notify(player, "warning", string.format("Not enough coins (%d needed).", nextLevel.cost))
			return
		end
		data.coins -= nextLevel.cost
		data.upgrades[itemId] = level + 1
		applyUpgrade(player, itemId)
		notify(player, "success", string.format("%s upgraded to level %d!", upgrade.displayName, level + 1))
		Services.State.markDirty(player)
		return
	end

	local cosmetic = Config.Cosmetics[itemId]
	if cosmetic then
		if data.ownedCosmetics[itemId] then
			notify(player, "info", "You already own " .. cosmetic.displayName .. ".")
			return
		end
		if data.coins < cosmetic.cost then
			notify(player, "warning", string.format("Not enough coins (%d needed).", cosmetic.cost))
			return
		end
		data.coins -= cosmetic.cost
		data.ownedCosmetics[itemId] = true
		Services.Cosmetic.equip(player, cosmetic.type, itemId)
		notify(player, "success", "Bought and equipped " .. cosmetic.displayName .. "!")
		Services.State.markDirty(player)
		return
	end

	notify(player, "danger", "That item doesn't exist.")
end

function ShopService.equip(player: Player, cosmeticType: string, itemId: string)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	if itemId ~= "" then
		local cosmetic = Config.Cosmetics[itemId]
		if not cosmetic or cosmetic.type ~= cosmeticType then
			return
		end
		if not data.ownedCosmetics[itemId] then
			notify(player, "warning", "You don't own that yet.")
			return
		end
	end
	Services.Cosmetic.equip(player, cosmeticType, if itemId == "" then nil else itemId)
	Services.State.markDirty(player)
end

local function setupStall()
	local promptPart = MapUtil.find(MapUtil.getMap(), "Hub", "ShopStall", "PromptPart")
	if not promptPart or not promptPart:IsA("BasePart") then
		warn("[ShopService] Map.Hub.ShopStall.PromptPart missing")
		return
	end
	local prompt = MapUtil.makePrompt(promptPart, "Open Shop", "Egg Mart", 0, 12)
	prompt.Triggered:Connect(function(player)
		Remotes.get("ShopOpen"):FireClient(player)
	end)
end

function ShopService.init(services)
	Services = services
end

function ShopService.start()
	setupStall()
	Remotes.get("PurchaseRequest").OnServerEvent:Connect(function(player, itemId)
		if not purchaseLimiter:check(player) then
			return
		end
		if type(itemId) ~= "string" or #itemId == 0 or #itemId > 64 then
			return
		end
		ShopService.purchase(player, itemId)
	end)
	Remotes.get("EquipCosmetic").OnServerEvent:Connect(function(player, cosmeticType, itemId)
		if not equipLimiter:check(player) then
			return
		end
		if type(cosmeticType) ~= "string" or not COSMETIC_TYPES[cosmeticType] then
			return
		end
		if type(itemId) ~= "string" or #itemId > 64 then
			return
		end
		ShopService.equip(player, cosmeticType, itemId)
	end)
end

return ShopService
