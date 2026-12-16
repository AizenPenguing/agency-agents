-- UIMain: bootstraps every Egg Heist GUI. Creates the ScreenGuis, builds the modules,
-- wires the ARCHITECTURE.md remotes, fetches the initial PlayerState and runs one 0.2 s ticker.

local Players = game:GetService("Players")
local ContextActionService = game:GetService("ContextActionService")

local UI = script.Parent
local Theme = require(UI.Theme)
local Store = require(UI.Store)
local Net = require(UI.Net)
local Modal = require(UI.Modal)
local Toasts = require(UI.Toasts)
local HUD = require(UI.HUD)
local Shop = require(UI.Shop)
local CreaturesPanel = require(UI.CreaturesPanel)
local HatchReveal = require(UI.HatchReveal)
local InvasionBanner = require(UI.InvasionBanner)
local CoinPopups = require(UI.CoinPopups)
local ZoneBanner = require(UI.ZoneBanner)

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

----------------------------------------------------------------------
-- ScreenGuis (DisplayOrder low -> high)
----------------------------------------------------------------------
local function makeGui(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local existing = playerGui:FindFirstChild(name)
	if existing then
		existing:Destroy()
	end
	return Theme.create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = insets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = order,
		Parent = playerGui,
	})
end

Theme.init()

local fxGui = makeGui("EggHeist_FX", 1, Enum.ScreenInsets.None) -- edge vignette (full bleed)
local hudGui = makeGui("EggHeist_HUD", 2, Enum.ScreenInsets.DeviceSafeInsets)
local overlayGui = makeGui("EggHeist_Overlay", 3, Enum.ScreenInsets.DeviceSafeInsets) -- banners, toasts
local modalGui = makeGui("EggHeist_Modals", 5, Enum.ScreenInsets.DeviceSafeInsets)
local revealGui = makeGui("EggHeist_Reveal", 10, Enum.ScreenInsets.None)

Toasts.init(overlayGui)
Modal.init(modalGui)
HUD.init(hudGui)
Shop.init()
CreaturesPanel.init()
HatchReveal.init(revealGui)
InvasionBanner.init(overlayGui, fxGui)
ZoneBanner.init(overlayGui)

----------------------------------------------------------------------
-- Remotes (S -> C)
----------------------------------------------------------------------
Net.on("StateUpdate", function(state)
	if type(state) == "table" then
		Store.set(state)
	end
end)

Net.on("CycleUpdate", function(phase, endsAt)
	Store.setCycle(phase, endsAt)
end)

Net.on("ZoneEntered", function(zone)
	Store.setZone(zone)
end)

Net.on("Notify", function(kind, text)
	Toasts.notify(kind, text)
end)

Net.on("ShopOpen", function()
	Modal.open("Shop")
end)

Net.on("MonsterKilled", function(position, coins, rarity)
	CoinPopups.spawn(position, coins, rarity)
	InvasionBanner.onKill(coins)
end)

Net.on("Flung", function()
	-- camera shake / ragdoll are owned by Controllers; the UI only flashes the screen edges
	InvasionBanner.flash()
end)

local function guardianNameForZone(zoneIndex: any): string
	local z = Config.Zones[tonumber(zoneIndex) or Store.zone]
	local g = z and Config.Guardians[z.guardian]
	return g and g.displayName or "The guardian"
end

Net.on("EggEvent", function(event, data)
	data = type(data) == "table" and data or {}
	if event == "Picked" then
		Toasts.notify("danger", guardianNameForZone(data.zoneIndex) .. " is awake — RUN!")
	elseif event == "Dropped" then
		Toasts.notify("danger", "You got knocked! Grab your egg back!")
	elseif event == "Returned" then
		Toasts.notify("info", "Your egg went back to its pedestal.")
	elseif event == "Hatched" then
		HatchReveal.show(data)
	end
	-- "Delivered": the server already sends a Notify ("Egg placed! ..."); the HUD hatch pill updates from state.
end)

-- "SAFE!" when crossing back to the safe zone while carrying an egg
Store.zoneChanged:Connect(function(zone, prev)
	if zone == 0 and (prev or 0) > 0 and Store.state.carrying then
		Toasts.notify("success", "SAFE! Now put the egg on a hatch pad.")
	end
end)

----------------------------------------------------------------------
-- Initial state (StateUpdate may beat GetState; never overwrite a newer snapshot)
----------------------------------------------------------------------
task.spawn(function()
	local ok, state = Net.invoke("GetState")
	if ok and type(state) == "table" then
		if Store.version == 0 then
			Store.set(state)
		end
	elseif Store.version == 0 then
		warn("[UI] GetState failed:", state)
		Toasts.notify("warning", "Still loading your save…")
	end
end)

----------------------------------------------------------------------
-- Hotkeys: B = shop, C = creatures (CAS ignores keys while typing in chat)
----------------------------------------------------------------------
local function hotkey(panelName: string)
	return function(_, inputState)
		if inputState == Enum.UserInputState.Begin then
			Modal.toggle(panelName)
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end
end
ContextActionService:BindAction("EggHeist_ToggleShop", hotkey("Shop"), false, Enum.KeyCode.B)
ContextActionService:BindAction("EggHeist_ToggleCreatures", hotkey("Creatures"), false, Enum.KeyCode.C)

----------------------------------------------------------------------
-- One ticker for every countdown (no per-frame work)
----------------------------------------------------------------------
task.spawn(function()
	while true do
		local now = workspace:GetServerTimeNow()
		HUD.tick(now)
		InvasionBanner.tick(now)
		task.wait(0.2)
	end
end)
