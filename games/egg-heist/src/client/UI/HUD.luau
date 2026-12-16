-- HUD: always-on screen. Coins pill, hatching pill, cycle timer + zone chip + tower HP bar (top-centre),
-- round menu buttons (left-middle: Shop, Pets, Music, Settings), carrying banner (bottom-centre).
-- Layout table: docs/UI_SPEC.md §3.1. Sizes are computed in pixels from the viewport on resize.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Modal = require(script.Parent.Modal)
local Toasts = require(script.Parent.Toasts)
local Music = require(script.Parent.Music)

local HUD = {}

local C = Theme.Colors

-- widgets
local coinPill, coinLabel, coinGain, coinValue
local hatchPill, hatchLabel
local timerFrame, timerLabel, timerStroke
local zoneChip, zoneLabel, zoneStroke
local menuStack
local menuButtons = {} -- name -> { button, badge, hint }
local carryBanner, carryTitle, carrySub, carryStroke
local towerFrame, towerFill, towerLabel, towerStroke, towerFlash
local towerShownHp = nil -- last hp we drew (for damage shake)
local timerH = 40

local lastSecond = -1
local lastPhaseShown = nil

----------------------------------------------------------------------
-- builders
----------------------------------------------------------------------
local function pill(name: string, parent: Instance)
	local f = Theme.create("Frame", {
		Name = name,
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Theme.corner(f, 0.5)
	Theme.stroke(f, 3, C.Stroke)
	Theme.gradient(f, Color3.new(1, 1, 1), Color3.fromRGB(200, 205, 230), 90)
	return f
end

local function buildCoins(gui: ScreenGui)
	coinPill = pill("Coins", gui)
	Theme.label({
		Name = "Icon",
		Text = Theme.Icons.Coin,
		Size = UDim2.fromScale(0.26, 1.15),
		Position = UDim2.fromScale(-0.04, -0.075),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = coinPill,
	})
	coinLabel = Theme.label({
		Name = "Amount",
		Text = "0",
		TextColor3 = C.Coin,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.7, 0.78),
		Position = UDim2.fromScale(0.25, 0.11),
		MaxTextSize = 60,
		StrokeThickness = 3,
		Parent = coinPill,
	})
	coinGain = Theme.label({
		Name = "Gain",
		Text = "",
		TextColor3 = Color3.fromRGB(120, 255, 120),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 0.6),
		Position = UDim2.fromScale(1.03, 0.2),
		MaxTextSize = 40,
		TextTransparency = 1,
		Parent = coinPill,
	})
	coinValue = Instance.new("NumberValue")
	coinValue.Value = 0
	coinValue.Changed:Connect(function(v)
		coinLabel.Text = Theme.formatNumber(v)
	end)

	hatchPill = pill("Hatching", gui)
	hatchLabel = Theme.label({
		Name = "Text",
		Text = "",
		Font = Theme.Fonts.Display,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.88, 0.76),
		Position = UDim2.fromScale(0.07, 0.12),
		MaxTextSize = 36,
		RichText = true,
		Parent = hatchPill,
	})
	hatchPill.Visible = false
end

local function buildTimer(gui: ScreenGui)
	timerFrame = Theme.create("Frame", {
		Name = "CycleTimer",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Theme.corner(timerFrame, 0.35)
	timerStroke = Theme.stroke(timerFrame, 4, C.Green)
	Theme.gradient(timerFrame, Color3.new(1, 1, 1), Color3.fromRGB(190, 195, 225), 90)
	Theme.getScale(timerFrame)
	timerLabel = Theme.label({
		Name = "Text",
		Text = "🛣️ ROAD OPEN",
		TextColor3 = C.Green,
		Size = UDim2.fromScale(0.92, 0.74),
		Position = UDim2.fromScale(0.04, 0.13),
		MaxTextSize = 56,
		StrokeThickness = 3,
		Parent = timerFrame,
	})

	zoneChip = Theme.create("Frame", {
		Name = "ZoneChip",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.PanelDark,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	Theme.corner(zoneChip, 0.5)
	zoneStroke = Theme.stroke(zoneChip, 3, C.Stroke)
	zoneLabel = Theme.label({
		Name = "Text",
		Size = UDim2.fromScale(0.9, 0.76),
		Position = UDim2.fromScale(0.05, 0.12),
		MaxTextSize = 32,
		Parent = zoneChip,
	})
end

local function menuButton(name: string, icon: string, caption: string, key: string?, order: number, onClick: () -> ())
	local btn = Theme.button({
		Name = name,
		Color = "blue",
		Corner = 0.5,
		LayoutOrder = order,
		onClick = onClick,
		Parent = menuStack,
	})
	local pad = btn:FindFirstChildOfClass("UIPadding")
	if pad then
		pad:Destroy()
	end
	Theme.label({
		Name = "Icon",
		Text = icon,
		Size = UDim2.fromScale(0.8, 0.62),
		Position = UDim2.fromScale(0.1, 0.02),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = btn,
	})
	Theme.label({
		Name = "Caption",
		Text = caption,
		Size = UDim2.fromScale(1.3, 0.34),
		Position = UDim2.fromScale(-0.15, 0.66),
		MaxTextSize = 24,
		StrokeThickness = 2,
		Parent = btn,
	})
	local hint
	if key then
		hint = Theme.create("Frame", {
			Name = "KeyHint",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.92, 0.1),
			Size = UDim2.fromScale(0.34, 0.34),
			BackgroundColor3 = C.PanelDark,
			Parent = btn,
		})
		Theme.corner(hint, 0.3)
		Theme.stroke(hint, 2, C.Stroke)
		Theme.label({ Text = key, Size = UDim2.fromScale(1, 1), MaxTextSize = 22, StrokeThickness = 0, Parent = hint })
	end
	local badge = Theme.create("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.1, 0.1),
		Size = UDim2.fromScale(0.36, 0.36),
		BackgroundColor3 = C.Red,
		Visible = false,
		Parent = btn,
	})
	Theme.corner(badge, 0.5)
	Theme.stroke(badge, 2, C.Stroke)
	Theme.label({ Text = "!", Size = UDim2.fromScale(1, 1), MaxTextSize = 24, Parent = badge })
	menuButtons[name] = { button = btn, badge = badge, hint = hint }
	return btn
end

local function buildMenu(gui: ScreenGui)
	menuStack = Theme.create("Frame", {
		Name = "Menu",
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Theme.create("UIListLayout", {
		Name = "Layout",
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = menuStack,
	})
	menuButton("Shop", Theme.Icons.Shop, "Shop", "B", 1, function()
		Modal.toggle("Shop")
	end)
	menuButton("Pets", Theme.Icons.Pets, "Pets", "P", 2, function()
		Modal.toggle("Pets")
	end)
	local musicBtn = menuButton("Music", Music.isMuted() and Theme.Icons.MusicOff or Theme.Icons.MusicOn, "Music", nil, 3, function()
		Music.toggleMuted()
	end)
	local function syncMusic(muted: boolean)
		local icon = musicBtn:FindFirstChild("Icon")
		if icon and icon:IsA("TextLabel") then
			icon.Text = muted and Theme.Icons.MusicOff or Theme.Icons.MusicOn
		end
		Theme.setButtonColor(musicBtn, muted and "grey" or "blue")
		Theme.punch(musicBtn, 1.12, 0.3)
	end
	Music.mutedChanged:Connect(syncMusic)
	if Music.isMuted() then
		Theme.setButtonColor(musicBtn, "grey")
	end
	menuButton("Settings", Theme.Icons.Settings, "Settings", nil, 4, function()
		Toasts.notify("info", "Settings are coming soon!")
	end)
end

local function buildTower(gui: ScreenGui)
	towerFrame = Theme.create("Frame", {
		Name = "TowerHp",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = C.PanelDark,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	Theme.corner(towerFrame, 0.5)
	towerStroke = Theme.stroke(towerFrame, 3, C.Stroke)
	Theme.getScale(towerFrame)
	local bg
	bg, towerFill = Theme.bar({
		Name = "Bar",
		BackgroundColor3 = Color3.fromRGB(20, 20, 30),
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
		Parent = towerFrame,
	}, C.Hp)
	local bgStroke = bg:FindFirstChildOfClass("UIStroke")
	if bgStroke then
		bgStroke:Destroy()
	end
	towerFlash = Theme.create("Frame", {
		Name = "Flash",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = towerFrame,
	})
	Theme.corner(towerFlash, 0.5)
	towerLabel = Theme.label({
		Name = "Text",
		Size = UDim2.fromScale(0.92, 0.8),
		Position = UDim2.fromScale(0.04, 0.1),
		MaxTextSize = 30,
		StrokeThickness = 2,
		Parent = towerFrame,
	})
end

local function buildCarry(gui: ScreenGui)
	carryBanner = Theme.create("Frame", {
		Name = "CarryBanner",
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	})
	Theme.corner(carryBanner, 0.3)
	carryStroke = Theme.stroke(carryBanner, 4, C.Stroke)
	Theme.gradient(carryBanner, Color3.new(1, 1, 1), Color3.fromRGB(190, 195, 225), 90)
	Theme.getScale(carryBanner)
	Theme.label({
		Name = "Icon",
		Text = Theme.Icons.Egg,
		Size = UDim2.fromScale(0.16, 1.1),
		Position = UDim2.fromScale(0.0, -0.05),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = carryBanner,
	})
	carryTitle = Theme.label({
		Name = "Title",
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.8, 0.5),
		Position = UDim2.fromScale(0.17, 0.06),
		MaxTextSize = 34,
		Parent = carryBanner,
	})
	carrySub = Theme.label({
		Name = "Sub",
		Font = Theme.Fonts.Body,
		TextColor3 = Color3.fromRGB(255, 230, 120),
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.8, 0.36),
		Position = UDim2.fromScale(0.17, 0.56),
		MaxTextSize = 26,
		Parent = carryBanner,
	})
end

----------------------------------------------------------------------
-- layout (pixel sizes from the viewport; RESEARCH §3.2 + thumb-zone rules §3.8)
----------------------------------------------------------------------
local function relayout(l)
	local vp: Vector2 = l.viewport
	local top = Theme.topbarHeight()
	local pillH = math.max(30, vp.Y * (l.compact and 0.075 or 0.058))
	coinPill.Size = UDim2.fromOffset(pillH * 3.6, pillH)
	coinPill.Position = UDim2.new(0.01, 0, 0, top + 6)
	hatchPill.Size = UDim2.fromOffset(pillH * 3.6, pillH * 0.82)
	hatchPill.Position = UDim2.new(0.01, 0, 0, top + 12 + pillH)

	timerH = math.max(32, vp.Y * (l.compact and 0.08 or 0.065))
	timerFrame.Size = UDim2.fromOffset(math.min(vp.X * 0.5, timerH * 4.4), timerH)
	timerFrame.Position = UDim2.new(0.5, 0, 0, 8)
	zoneChip.Size = UDim2.fromOffset(math.min(vp.X * 0.45, timerH * 3.8), timerH * 0.58)
	zoneChip.Position = UDim2.new(0.5, 0, 0, 14 + timerH)
	towerFrame.Size = UDim2.fromOffset(math.min(vp.X * 0.5, timerH * 4.4), math.max(24, timerH * 0.55))
	HUD.positionTower()

	-- menu buttons: >= 44 px tap targets
	local btn = math.max(48, vp.Y * (l.compact and 0.12 or 0.075))
	local gap = math.max(8, btn * 0.32) -- room for the caption under each button
	local layout = menuStack:FindFirstChild("Layout") :: UIListLayout
	layout.Padding = UDim.new(0, gap)
	local count = 0
	for _, m in menuButtons do
		m.button.Size = UDim2.fromOffset(btn, btn)
		if m.hint then
			-- keyboard hints only for keyboard players
			m.hint.Visible = UserInputService.KeyboardEnabled and not l.compact
		end
		count += 1
	end
	if l.portrait then
		-- portrait phone: row along the bottom-centre, above the thumbstick/jump band
		layout.FillDirection = Enum.FillDirection.Horizontal
		menuStack.AnchorPoint = Vector2.new(0.5, 1)
		menuStack.Position = UDim2.new(0.5, 0, 1, -(btn * 0.5 + 12))
		menuStack.Size = UDim2.fromOffset(count * (btn + gap), btn)
	else
		layout.FillDirection = Enum.FillDirection.Vertical
		menuStack.AnchorPoint = Vector2.new(0, 0.5)
		menuStack.Position = UDim2.new(0, math.max(10, vp.X * 0.01), 0.45, 0)
		menuStack.Size = UDim2.fromOffset(btn * 1.3, count * (btn + gap))
	end

	local carryH = math.max(44, vp.Y * (l.compact and 0.1 or 0.075))
	carryBanner.Size = UDim2.fromOffset(math.min(vp.X * 0.9, carryH * 6), carryH)
	carryBanner.Position = UDim2.fromScale(0.5, l.portrait and 0.8 or 0.84)
end

----------------------------------------------------------------------
-- state -> view
----------------------------------------------------------------------
local function rarityHex(r: string?): string
	return Theme.toHex(Store.rarityColor(r))
end

local function updateCarry()
	local carrying = Store.state.carrying
	if not carrying then
		carryBanner.Visible = false
		return
	end
	local wasVisible = carryBanner.Visible
	carryBanner.Visible = true
	local r = carrying.rarity or "Common"
	carryStroke.Color = Store.rarityColor(r)
	carryTitle.Text = string.format(
		'CARRYING: <font color="%s">%s %s</font>',
		rarityHex(r),
		Theme.escape(r),
		Theme.escape(Store.eggName(carrying.eggId))
	)
	if Store.zone > 0 then
		carrySub.Text = "Run home past the red line!"
	else
		carrySub.Text = "Safe! Put it on a hatch pad at your base."
	end
	if not wasVisible then
		Theme.punch(carryBanner, 1.2, 0.4)
	end
end

local function updateBadges()
	local s = Store.state
	-- Pets: a healthy pet in inventory and a free unlocked slot
	local placeable = false
	if Store.firstFreeSlot() then
		for _, c in Store.inventory() do
			if (c.injuredWaves or 0) <= 0 then
				placeable = true
				break
			end
		end
	end
	menuButtons.Pets.badge.Visible = placeable
	-- Shop: any upgrade affordable right now
	local affordable = false
	for key, def in Config.Upgrades do
		local nextLv = def.levels[Store.upgradeLevel(key) + 1]
		if nextLv and s.coins >= nextLv.cost then
			affordable = true
			break
		end
	end
	menuButtons.Shop.badge.Visible = affordable
end

local function onState(state, prev)
	-- coins: count up + bump on gain
	local target = state.coins
	local before = prev and prev.coins or target
	if Store.version <= 1 then
		coinValue.Value = target
		coinLabel.Text = Theme.formatNumber(target)
	elseif target ~= before then
		Theme.tween(coinValue, 0.6, { Value = target }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		if target > before then
			Theme.punch(coinPill, 1.15, 0.4)
			coinGain.Text = "+" .. Theme.formatNumber(target - before)
			coinGain.TextTransparency = 0
			coinGain.Position = UDim2.fromScale(1.03, 0.2)
			Theme.tween(coinGain, 0.9, { Position = UDim2.fromScale(1.03, -0.5), TextTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			Theme.sfx("coin")
		end
	end
	updateCarry()
	updateBadges()
	HUD.tick(workspace:GetServerTimeNow())
end

-- Called ~5x/s by UIMain. No allocations except when text actually changes.
local function updateHatching(now: number)
	local busy, ready, soonest = 0, 0, math.huge
	-- hatching is a dense array (length Config.HatchPads); empty pads are `false`
	for _, h in Store.state.hatching do
		if type(h) == "table" then
			busy += 1
			local left = (tonumber(h.endsAt) or 0) - now
			if h.ready == true or left <= 0 then
				ready += 1
			elseif left < soonest then
				soonest = left
			end
		end
	end
	if busy == 0 then
		hatchPill.Visible = false
		return
	end
	hatchPill.Visible = true
	local text
	if ready > 0 then
		text = string.format('%s <font color="#7CFF7C">%d ready to collect!</font>', Theme.Icons.Hatched, ready)
	else
		text = string.format("%s %d/%d hatching · %s", Theme.Icons.Egg, busy, Config.HatchPads, Theme.formatTime(soonest))
	end
	if hatchLabel.Text ~= text then
		hatchLabel.Text = text
	end
end

local function updateTimer(now: number)
	local phase = Store.cycle.phase
	local left = Store.cycle.endsAt - now
	local secs = math.max(0, math.ceil(left))
	if phase == lastPhaseShown and secs == lastSecond then
		return
	end
	local phaseChanged = phase ~= lastPhaseShown
	lastPhaseShown = phase
	lastSecond = secs

	local color, text
	if phase == "Warning" then
		color = C.Yellow
		text = string.format("%s ROAD CLOSING IN %d", Theme.Icons.Warning, secs)
		Theme.punch(timerFrame, 1.12, 0.3) -- pulse every second
		Theme.sfx("tick")
	elseif phase == "Invasion" then
		color = C.Red
		text = string.format("%s INVASION %s", Theme.Icons.Sword, Theme.formatTime(left))
		if secs <= 10 then
			Theme.punch(timerFrame, 1.06, 0.25)
		end
	elseif phase == "Open" then
		color = secs <= 30 and C.Yellow or C.Green
		text = string.format("%s ROAD OPEN %s", Theme.Icons.Road, Theme.formatTime(left))
	else
		color = C.Green
		text = Theme.Icons.Road .. " ROAD OPEN"
	end
	timerLabel.Text = text
	timerLabel.TextColor3 = color
	timerStroke.Color = color
	if phaseChanged and phase then
		Theme.punch(timerFrame, 1.25, 0.45)
	end
end

local function onZone(zone: number)
	local z = Config.Zones[zone]
	if zone > 0 and z then
		local theme = Config.ZoneThemes[z.id]
		local accent = theme and theme.accent or C.Text
		zoneLabel.Text = string.format("%s %s", Theme.icon(z.id, Theme.Icons.Zone), string.upper(z.displayName))
		zoneLabel.TextColor3 = accent
		zoneStroke.Color = accent
		zoneChip.Visible = true
		Theme.punch(zoneChip, 1.2, 0.35)
	else
		zoneChip.Visible = false
	end
	HUD.positionTower()
	updateCarry()
end

----------------------------------------------------------------------
-- tower HP (PlayerState.towerHp / towerMaxHp / towerDestroyed), Warning + Invasion only
----------------------------------------------------------------------
function HUD.positionTower()
	if not towerFrame then
		return
	end
	local y = 8 + timerH + 6
	if zoneChip.Visible then
		y += timerH * 0.58 + 6
	end
	towerFrame.Position = UDim2.new(0.5, 0, 0, y)
end

local function towerPhase(): boolean
	local phase = Store.cycle.phase
	return phase == "Warning" or phase == "Invasion"
end

local function updateTower(now: number)
	local s = Store.state
	local max = s.towerMaxHp or (s.towerHp and Config.Tower and Config.Tower.MaxHp) or nil
	local hp = s.towerHp
	if not towerPhase() or not hp or not max or max <= 0 then
		towerFrame.Visible = false
		towerShownHp = hp
		return
	end
	local wasVisible = towerFrame.Visible
	towerFrame.Visible = true
	local pct = math.clamp(hp / max, 0, 1)
	local destroyed = s.towerDestroyed or hp <= 0
	towerFill.Size = UDim2.fromScale(pct, 1)
	local text
	if destroyed then
		text = string.format("%s TOWER DESTROYED", Theme.Icons.Tower)
		towerFill.BackgroundColor3 = C.Grey
		towerStroke.Color = C.Red
		towerLabel.TextColor3 = Color3.fromRGB(255, 150, 150)
	else
		text = string.format("%s Tower %s/%s", Theme.Icons.Tower, Theme.formatNumber(hp), Theme.formatNumber(max))
		towerLabel.TextColor3 = C.Text
		if pct < 0.25 then
			-- red flashing (driven by the 0.2 s ticker: ~2.5 Hz)
			local on = math.floor(now * 2.5) % 2 == 0
			towerFill.BackgroundColor3 = on and C.HpLow or Color3.fromRGB(140, 25, 25)
			towerStroke.Color = on and C.Red or C.Stroke
		else
			towerFill.BackgroundColor3 = C.HpLow:Lerp(C.Hp, math.clamp((pct - 0.25) / 0.5, 0, 1))
			towerStroke.Color = C.Stroke
		end
	end
	if towerLabel.Text ~= text then
		towerLabel.Text = text
	end
	if not wasVisible then
		Theme.punch(towerFrame, 1.2, 0.35)
	elseif towerShownHp and hp < towerShownHp then
		-- took damage: shake + white flash
		Theme.shake(towerFrame)
		towerFlash.BackgroundTransparency = 0.35
		Theme.tween(towerFlash, 0.3, { BackgroundTransparency = 1 })
		if destroyed then
			Theme.punch(towerFrame, 1.3, 0.5)
		end
	end
	towerShownHp = hp
end

function HUD.tick(now: number)
	if not timerFrame then
		return
	end
	updateTimer(now)
	updateHatching(now)
	updateTower(now)
end

function HUD.init(gui: ScreenGui)
	buildCoins(gui)
	buildTimer(gui)
	buildMenu(gui)
	buildTower(gui)
	buildCarry(gui)
	Theme.layoutChanged:Connect(relayout)
	relayout(Theme.layout)
	Store.changed:Connect(onState)
	Store.zoneChanged:Connect(onZone)
	Store.cycleChanged:Connect(function()
		HUD.tick(workspace:GetServerTimeNow())
	end)
end

-- Exposed for other modules (e.g. coin fly-to target).
function HUD.coinPill(): GuiObject?
	return coinPill
end

return HUD
