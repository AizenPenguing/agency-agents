-- HatchReveal: EggEvent "Hatched" popup. <= 3.5 s, tap anywhere to skip.
-- Timeline: dim -> egg wobbles x3 -> white flash -> sunburst + creature + rarity banner -> buttons.
-- Buttons: "Awesome!" (close) and "Place on Tower" (opens the Pets panel with it selected).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Modal = require(script.Parent.Modal)
local Preview = require(script.Parent.Preview)

local HatchReveal = {}

local C = Theme.Colors
local RAY_COUNT = 8 -- each ray is a bar through the centre => 16 spokes
local CONFETTI_COUNT = 24

local root: Frame
local dim: TextButton
local flash: Frame
local glow: Frame
local rays = {}
local egg: Frame
local eggGradient: UIGradient
local creatureHolder: Frame
local creatureIcon: TextLabel
local banner: Frame
local bannerGradient: UIGradient
local rarityLabel: TextLabel
local nameLabel: TextLabel
local statsLabel: TextLabel
local skipHint: TextLabel
local buttons: Frame
local awesomeBtn: TextButton
local confetti = {}

local queue = {}
local showing = false
local current = nil -- { creatureId, rarity, uid }
local seq = 0 -- timeline token; bump to cancel pending steps
local final = false
local spinConn = nil
local spinAngle = 0
local preview = nil

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 190, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 235, 110)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 170, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(180, 90, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 80, 160)),
})

----------------------------------------------------------------------
-- build (once)
----------------------------------------------------------------------
function HatchReveal.init(gui: ScreenGui)
	root = Theme.create("Frame", {
		Name = "HatchReveal",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = gui,
	})
	dim = Theme.create("TextButton", {
		Name = "Dim",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
		Parent = root,
	})
	dim.Activated:Connect(function()
		HatchReveal.skip()
	end)

	local rayTransparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.1),
		NumberSequenceKeypoint.new(0.58, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	for i = 1, RAY_COUNT do
		local ray = Theme.create("Frame", {
			Name = "Ray" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.4),
			Size = UDim2.fromScale(1.5, 0.07),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Rotation = (i - 1) * (180 / RAY_COUNT),
			Visible = false,
			ZIndex = 2,
			Parent = root,
		})
		Theme.create("UIGradient", { Transparency = rayTransparency, Parent = ray })
		rays[i] = ray
	end
	glow = Theme.create("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(0.42, 0.42),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.55,
		Visible = false,
		ZIndex = 3,
		Parent = root,
	})
	Theme.corner(glow, 0.5)

	-- egg: a single Frame (gradient + stroke rotate with it; GuiObject children would not)
	egg = Theme.create("Frame", {
		Name = "Egg",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.22, 0.29),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 4,
		Parent = root,
	})
	Theme.corner(egg, 0.5)
	Theme.stroke(egg, 5, C.Stroke)
	eggGradient = Theme.create("UIGradient", { Rotation = 90, Parent = egg })
	Theme.getScale(egg)

	creatureHolder = Theme.create("Frame", {
		Name = "Creature",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromScale(0.38, 0.38),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = root,
	})
	Theme.getScale(creatureHolder)
	creatureIcon = Theme.label({
		Name = "Icon",
		Size = UDim2.fromScale(1, 1),
		MaxTextSize = 100,
		StrokeThickness = 0,
		ZIndex = 5,
		Parent = creatureHolder,
	})

	banner = Theme.create("Frame", {
		Name = "Banner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.fromScale(0.62, 0.15),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		ZIndex = 6,
		Parent = root,
	})
	Theme.corner(banner, 0.25)
	Theme.stroke(banner, 5, C.Stroke)
	bannerGradient = Theme.create("UIGradient", { Rotation = 90, Parent = banner })
	rarityLabel = Theme.label({
		Name = "Rarity",
		Font = Theme.Fonts.Banner,
		Size = UDim2.fromScale(0.9, 0.38),
		Position = UDim2.fromScale(0.05, 0.06),
		MaxTextSize = 40,
		StrokeThickness = 3,
		ZIndex = 7,
		Parent = banner,
	})
	nameLabel = Theme.label({
		Name = "Name",
		Size = UDim2.fromScale(0.9, 0.5),
		Position = UDim2.fromScale(0.05, 0.44),
		MaxTextSize = 64,
		StrokeThickness = 4,
		ZIndex = 7,
		Parent = banner,
	})
	statsLabel = Theme.label({
		Name = "Stats",
		Font = Theme.Fonts.Display,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.fromScale(0.6, 0.05),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		MaxTextSize = 34,
		Visible = false,
		ZIndex = 6,
		Parent = root,
	})

	buttons = Theme.create("Frame", {
		Name = "Buttons",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.86),
		Size = UDim2.fromScale(0.8, 0.09),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 8,
		Parent = root,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0.04, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = buttons,
	})
	awesomeBtn = Theme.labelButton({
		Name = "Awesome",
		Text = "AWESOME!",
		Color = "green",
		LayoutOrder = 1,
		Size = UDim2.fromScale(0.42, 1),
		MaxTextSize = 40,
		ZIndex = 9,
		onClick = function()
			HatchReveal.close(false)
		end,
		Parent = buttons,
	})
	Theme.labelButton({
		Name = "Place",
		Text = "PLACE ON TOWER",
		Color = "blue",
		LayoutOrder = 2,
		Size = UDim2.fromScale(0.42, 1),
		MaxTextSize = 40,
		ZIndex = 9,
		onClick = function()
			HatchReveal.close(true)
		end,
		Parent = buttons,
	})

	skipHint = Theme.label({
		Name = "SkipHint",
		Font = Theme.Fonts.Body,
		Text = "Tap to skip",
		TextColor3 = C.TextDim,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.97),
		Size = UDim2.fromScale(0.3, 0.035),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		MaxTextSize = 22,
		ZIndex = 8,
		Parent = root,
	})

	-- white flash sits above everything in the reveal
	flash = Theme.create("Frame", {
		Name = "Flash",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = root,
	})

	for i = 1, CONFETTI_COUNT do
		local f = Theme.create("Frame", {
			Name = "Confetti" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromScale(0.014, 0.026),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 8,
			Parent = root,
		})
		confetti[i] = f
	end
end

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function resolve(data: any)
	data = type(data) == "table" and data or {}
	local creatureId = data.creatureId or data.id
	if not creatureId and data.eggId and Config.Eggs[data.eggId] then
		creatureId = Config.Eggs[data.eggId].hatches
	end
	local rarity = data.rarity
	if not Config.RarityColors[rarity] then
		rarity = "Common"
	end
	return { creatureId = creatureId, rarity = rarity, uid = data.uid or data.creatureUid }
end

local function statsText(info): string
	-- prefer the real creature from state (server-calculated), else Config base * rarity multiplier
	local c = nil
	if info.uid then
		for _, cc in Store.state.creatures do
			if type(cc) == "table" and cc.uid == info.uid then
				c = cc
				break
			end
		end
	end
	local def = info.creatureId and Config.Creatures[info.creatureId]
	local mult = Config.RarityStatMultiplier[info.rarity] or 1
	local hp = c and c.maxHp or (def and def.hp * mult) or 0
	local dmg = c and c.damage or (def and def.damage * mult) or 0
	local range = def and def.range or 0
	return string.format(
		"%s %s   %s %s   %s %d",
		Theme.Icons.Heart,
		Theme.formatNumber(hp),
		Theme.Icons.Sword,
		Theme.formatNumber(dmg),
		Theme.Icons.Range,
		range
	)
end

local function stopSpin()
	if spinConn then
		spinConn:Disconnect()
		spinConn = nil
	end
end

local function startSpin()
	stopSpin()
	spinConn = RunService.Heartbeat:Connect(function(dt)
		spinAngle += dt * 90 -- deg/s
		for i = 1, RAY_COUNT do
			rays[i].Rotation = (i - 1) * (180 / RAY_COUNT) + spinAngle
		end
		if current and current.rarity == "Mythic" then
			bannerGradient.Rotation = spinAngle * 2
		end
		if preview then
			Preview.orbit(preview, math.rad(spinAngle * 0.6))
		end
	end)
end

local function after(t: number, fn: () -> ())
	local token = seq
	task.delay(t, function()
		if token == seq and showing then
			fn()
		end
	end)
end

local function burstConfetti(color: Color3)
	for i, f in confetti do
		local c = (i % 3 == 0) and Color3.new(1, 1, 1) or ((i % 3 == 1) and color or C.Gold)
		f.BackgroundColor3 = c
		f.Position = UDim2.fromScale(0.5, 0.4)
		f.Rotation = 0
		f.BackgroundTransparency = 0
		f.Visible = true
		local angle = (i / CONFETTI_COUNT) * math.pi * 2
		local r = 0.25 + (i % 5) * 0.05
		local goal = UDim2.fromScale(0.5 + math.cos(angle) * r * 0.75, 0.4 + math.sin(angle) * r + 0.25)
		Theme.tween(f, 1.4, { Position = goal, Rotation = 360 + i * 25, BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
end

----------------------------------------------------------------------
-- timeline
----------------------------------------------------------------------
local function showFinal()
	if final then
		return
	end
	final = true
	local info = current
	local color = Store.rarityColor(info.rarity)
	egg.Visible = false
	flash.BackgroundTransparency = 1
	dim.BackgroundTransparency = 0.45
	for _, ray in rays do
		ray.BackgroundColor3 = color
		ray.Visible = true
	end
	glow.BackgroundColor3 = color
	glow.Visible = true
	creatureHolder.Visible = true
	banner.Visible = true
	banner.Position = UDim2.fromScale(0.5, 0.7)
	statsLabel.Visible = true
	buttons.Visible = true
	skipHint.Visible = false
	Theme.getScale(creatureHolder).Scale = 1
	if Theme.usingGamepad() then
		GuiService.SelectedObject = awesomeBtn
	end
end

local function play(info)
	showing = true
	final = false
	seq += 1
	current = info
	spinAngle = 0
	local color = Store.rarityColor(info.rarity)
	local isMythic = info.rarity == "Mythic"
	local rank = Store.rarityRank(info.rarity)

	-- content
	if preview then
		preview.viewport:Destroy()
		preview = nil
	end
	creatureIcon.Visible = true
	if info.creatureId then
		preview = Preview.creature(info.creatureId, info.rarity, creatureHolder)
	end
	if preview then
		creatureIcon.Visible = false
	else
		local def = info.creatureId and Config.Creatures[info.creatureId]
		creatureIcon.Text = Theme.icon(def and def.family, Theme.Icons.Hatched)
	end
	rarityLabel.Text = string.format("★ NEW %s PET! ★", string.upper(info.rarity))
	rarityLabel.TextColor3 = Color3.new(1, 1, 1)
	nameLabel.Text = string.upper(Store.creatureName(info.creatureId))
	statsLabel.Text = statsText(info)
	if isMythic then
		bannerGradient.Color = RAINBOW
	else
		bannerGradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.3), color:Lerp(Color3.new(0, 0, 0), 0.25))
	end
	bannerGradient.Rotation = 90
	eggGradient.Color = ColorSequence.new(Color3.new(1, 1, 1), color)

	-- reset visuals
	root.Visible = true
	dim.BackgroundTransparency = 1
	flash.BackgroundTransparency = 1
	for _, ray in rays do
		ray.Visible = false
	end
	glow.Visible = false
	creatureHolder.Visible = false
	banner.Visible = false
	statsLabel.Visible = false
	buttons.Visible = false
	skipHint.Visible = true
	egg.Visible = true
	egg.Rotation = 0
	Theme.getScale(egg).Scale = 0.3
	for _, f in confetti do
		f.Visible = false
	end
	startSpin()

	-- 0.0 - 0.2 dim
	Theme.tween(dim, 0.2, { BackgroundTransparency = 0.45 })
	Theme.tween(Theme.getScale(egg), 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	-- 0.25 - 1.45 three wobbles of growing angle
	local angles = { 8, 14, 22 }
	for i, a in angles do
		local t0 = 0.25 + (i - 1) * 0.4
		after(t0, function()
			Theme.tween(egg, 0.1, { Rotation = a }, Enum.EasingStyle.Sine)
		end)
		after(t0 + 0.1, function()
			Theme.tween(egg, 0.2, { Rotation = -a }, Enum.EasingStyle.Sine)
		end)
		after(t0 + 0.3, function()
			Theme.tween(egg, 0.1, { Rotation = 0 }, Enum.EasingStyle.Sine)
		end)
	end
	-- 1.5 flash + crack
	after(1.5, function()
		Theme.sfx("crack")
		flash.BackgroundTransparency = 0
		Theme.tween(flash, 0.3, { BackgroundTransparency = 1 })
		egg.Visible = false
		for _, ray in rays do
			ray.BackgroundColor3 = color
			ray.Visible = true
		end
		glow.BackgroundColor3 = color
		glow.Visible = true
		creatureHolder.Visible = true
		local s = Theme.getScale(creatureHolder)
		s.Scale = 0
		Theme.tween(s, 0.45, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		if rank >= Store.rarityRank("Epic") then
			burstConfetti(color)
		end
		if rank >= Store.rarityRank("Legendary") then
			Theme.sfx("fanfare")
		end
	end)
	-- 1.8 banner slides up
	after(1.8, function()
		banner.Visible = true
		banner.Position = UDim2.fromScale(0.5, 0.9)
		Theme.tween(banner, 0.35, { Position = UDim2.fromScale(0.5, 0.7) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end)
	after(2.2, function()
		statsLabel.Visible = true
	end)
	-- 2.6 buttons (whole sequence well under 3.5 s)
	after(2.6, showFinal)
end

function HatchReveal.skip()
	if not showing or final then
		return
	end
	seq += 1 -- cancel pending steps
	showFinal()
end

function HatchReveal.close(placeNow: boolean)
	if not showing then
		return
	end
	local info = current
	showing = false
	seq += 1
	stopSpin()
	root.Visible = false
	if preview then
		preview.viewport:Destroy()
		preview = nil
	end
	local sel = GuiService.SelectedObject
	if sel and sel:IsDescendantOf(root) then
		GuiService.SelectedObject = nil
	end
	if placeNow and info then
		Modal.open("Pets", { selectUid = info.uid, selectId = info.creatureId })
	end
	local nextInfo = table.remove(queue, 1)
	if nextInfo then
		task.delay(0.15, function()
			if not showing then
				play(nextInfo)
			end
		end)
	end
end

-- Entry point for EggEvent("Hatched", data).
function HatchReveal.show(data: any)
	if not root then
		return
	end
	local info = resolve(data)
	if showing then
		table.insert(queue, info)
		return
	end
	play(info)
end

return HatchReveal
