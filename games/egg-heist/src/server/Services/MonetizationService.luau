--!nonstrict
-- MonetizationService: developer products. The ONLY place that assigns
-- MarketplaceService.ProcessReceipt (Roblox allows exactly one handler per server).
--
-- Instant heal (Config.DevProducts.InstantHeal):
--   HealPetInstant(uid) C->S validates the pet (owned + injured). If the player has a prepaid
--   instant heal (data.instantHeals) it is spent right away; if the product id is 0 the player
--   is told it isn't set up; otherwise the uid is remembered per player and the purchase prompt
--   is shown. ProcessReceipt then heals that pet (fallback: the pet with the most remaining
--   injury; if no pet is injured the heal is banked in data.instantHeals so Robux is never lost).
--
-- Receipt idempotency: granted PurchaseIds are stored in PlayerData.processedReceipts (last 50)
-- and the data is SAVED before PurchaseGranted is returned. If the save fails we answer
-- NotProcessedYet; Roblox retries later and the stored id prevents a double grant.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local notify = require(script.Parent.Parent.Util.Notify)

local MonetizationService = {}

local Services
local limiter = RateLimiter.new(3, 2)
local pendingHeal = {} -- [Player] = uid chosen when the prompt was shown
local inFlight = {} -- [PurchaseId] = true while a receipt is being processed

local function instantHealProductId(): number
	local id = Config.DevProducts and Config.DevProducts.InstantHeal
	return if type(id) == "number" then id else 0
end

-- Shared grant path for a paid (or debug-simulated) instant heal. `uid` is optional.
-- Returns a short description of what happened.
function MonetizationService.grantInstantHeal(player: Player, uid: string?): string
	local data = Services.Data.get(player)
	if not data then
		return "no data"
	end
	local Heal = Services.Heal
	local target = nil
	if uid and Heal.isInjured(data.creatures[uid]) then
		target = uid
	elseif pendingHeal[player] and Heal.isInjured(data.creatures[pendingHeal[player]]) then
		target = pendingHeal[player]
	else
		target = Heal.mostInjured(player)
	end
	pendingHeal[player] = nil
	if target and Heal.healNow(player, target) then
		return "healed"
	end
	data.instantHeals = (data.instantHeals or 0) + 1
	notify(player, "info", "No pet needed healing - your instant heal is saved for the next injured pet.")
	Services.State.markDirty(player)
	return "banked"
end

local function processReceipt(receiptInfo)
	local purchaseId = tostring(receiptInfo.PurchaseId)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not Services.Data.isLoaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local productId = instantHealProductId()
	if productId == 0 or receiptInfo.ProductId ~= productId then
		warn("[MonetizationService] receipt for unknown product " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if inFlight[purchaseId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	inFlight[purchaseId] = true

	local ok, decision = pcall(function()
		if not Services.Data.hasReceipt(player, purchaseId) then
			MonetizationService.grantInstantHeal(player, nil)
			Services.Data.addReceipt(player, purchaseId)
		end
		-- granted (now or earlier): only confirm once it is safely stored
		if Services.Data.saveNow(player) then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end)
	inFlight[purchaseId] = nil
	if not ok then
		warn("[MonetizationService] ProcessReceipt error: " .. tostring(decision))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return decision
end

local function onHealPetInstant(player: Player, uid: string)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	local creature = data.creatures[uid]
	if not creature then
		notify(player, "warning", "Unknown pet.")
		return
	end
	if not Services.Heal.isInjured(creature) then
		notify(player, "info", Services.Heal.petName(creature) .. " isn't injured.")
		return
	end
	if (data.instantHeals or 0) > 0 then
		data.instantHeals -= 1
		Services.Heal.healNow(player, uid)
		return
	end
	local productId = instantHealProductId()
	if productId == 0 then
		notify(player, "info", "Instant heal isn't set up yet (add a Developer Product id in Config.DevProducts)")
		return
	end
	pendingHeal[player] = uid
	local ok, err = pcall(function()
		MarketplaceService:PromptProductPurchase(player, productId)
	end)
	if not ok then
		warn("[MonetizationService] PromptProductPurchase failed: " .. tostring(err))
		notify(player, "warning", "The purchase window couldn't open. Please try again.")
	end
end

function MonetizationService.init(services)
	Services = services
end

function MonetizationService.start()
	MarketplaceService.ProcessReceipt = processReceipt

	Remotes.get("HealPetInstant").OnServerEvent:Connect(function(player, uid)
		if not limiter:check(player) then
			return
		end
		if type(uid) ~= "string" or #uid == 0 or #uid > 64 then
			return
		end
		onHealPetInstant(player, uid)
	end)

	Players.PlayerRemoving:Connect(function(player)
		pendingHeal[player] = nil
	end)
end

return MonetizationService
