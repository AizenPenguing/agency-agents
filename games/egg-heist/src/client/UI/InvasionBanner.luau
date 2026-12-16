-- InvasionBanner: hazard-stripe warning (Warning phase), red edge vignette while still on the road,
-- "MONSTERS INCOMING!" slam at Invasion start, "Wave cleared!" summary card at Invasion end.
-- Coins / kills for the summary are tallied client-side from MonsterKilled.

local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)

local InvasionBanner = {}

local C = Theme.Colors
local STRIPE_TILES = 48
local HAZARD_YELLOW = Color3.fromRGB(255, 205, 40)
local HAZARD_BLACK = Color3.fromRGB(25, 25, 30)

local banner, bannerText, countLabel
local stripeBars = {} -- { bar, tween }
local vignette = {} -- 4 edge frames
local vignetteTweens = {}
local vignetteOn = false
local slam, slamTitle, slamSub
local card, cardTitle, cardBody

local lastCount = -1
local waveCoins, waveKills = 0, 0
local inWave = false

----------------------------------------------------------------------
-- build
----------------------------------------------------------------------
local function stripeBar(parent: Instance, yScale: number, anchorY: number)
	-- a row of square-ish tiles, each with a hard-edged diagonal yellow/black gradient
	local holder = Theme.create("Frame", {
		Name = "StripeHolder",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		AnchorPoint = Vector2.new(0, anchorY),
		Position = UDim2.fromScale(0, yScale),
		Size = UDim2.fromScale(1, 0.22),
		Parent = parent,
	})
	local bar = Theme.create("Frame", {
		Name = "Stripes",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = holder,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = bar,
	})
	local seq = ColorSequence.new({
		ColorSequenceKeypoint.new(0, HAZARD_YELLOW),
		ColorSequenceKeypoint.new(0.499, HAZARD_YELLOW),
		ColorSequenceKeypoint.new(0.5, HAZARD_BLACK),
		ColorSequenceKeypoint.new(1, HAZARD_BLACK),
	})
	for i = 1, STRIPE_TILES do
		local tile = Theme.create("Frame", {
			Name = "T" .. i,
			LayoutOrder = i,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Size = UDim2.fromScale(2, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			Parent = bar,
		})
		Theme.create("UIGradient", { Color = seq, Rotation = 30, Parent = tile })
	end
	table.insert(stripeBars, { bar = bar, tween = nil })
end

local function startStripes()
	for _, s in stripeBars do
		if s.tween then
			s.tween:Cancel()
		end
		local tileW = s.bar.AbsoluteSize.Y * 2
		s.bar.Position = UDim2.fromOffset(0, 0)
		local info = TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1)
		s.tween = TweenService:Create(s.bar, info, { Position = UDim2.fromOffset(-tileW, 0) })
		s.tween:Play()
	end
end

local function stopStripes()
	for _, s in stripeBars do
		if s.tween then
			s.tween:Cancel()
			s.tween = nil
		end
	end
end

local function buildBanner(gui: ScreenGui)
	banner = Theme.create("Frame", {
		Name = "InvasionBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.14),
		Size = UDim2.fromScale(1, 0.11),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 10,
		Parent = gui,
	})
	Theme.gradient(banner, Color3.fromRGB(220, 40, 40), Color3.fromRGB(120, 15, 20), 90)
	stripeBar(banner, 0, 0)
	stripeBar(banner, 1, 1)
	bannerText = Theme.label({
		Name = "Text",
		Font = Theme.Fonts.Banner,
		Size = UDim2.fromScale(0.7, 0.5),
		Position = UDim2.fromScale(0.08, 0.25),
		MaxTextSize = 48,
		StrokeThickness = 3,
		ZIndex = 11,
		Parent = banner,
	})
	countLabel = Theme.label({
		Name = "Count",
		Font = Theme.Fonts.Banner,
		TextColor3 = HAZARD_YELLOW,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.85, 0.5),
		Size = UDim2.fromScale(0.12, 0.9),
		MaxTextSize = 80,
		StrokeThickness = 4,
		ZIndex = 11,
		Parent = banner,
	})
	Theme.getScale(countLabel)
	Theme.getScale(banner)
end

local function buildVignette(gui: ScreenGui)
	-- four edge frames; UIGradient fades red -> transparent toward the centre
	local fade = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	local specs = {
		{ pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(1, 0.18), rot = 90 },
		{ pos = UDim2.fromScale(0, 0.82), size = UDim2.fromScale(1, 0.18), rot = -90 },
		{ pos = UDim2.fromScale(0, 0), size = UDim2.fromScale(0.12, 1), rot = 0 },
		{ pos = UDim2.fromScale(0.88, 0), size = UDim2.fromScale(0.12, 1), rot = 180 },
	}
	for i, sp in specs do
		local f = Theme.create("Frame", {
			Name = "Vignette" .. i,
			Position = sp.pos,
			Size = sp.size,
			BackgroundColor3 = Color3.fromRGB(255, 20, 20),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Visible = false,
			ZIndex = 1,
			Parent = gui,
		})
		Theme.create("UIGradient", { Transparency = fade, Rotation = sp.rot, Parent = f })
		vignette[i] = f
	end
end

local function buildSlam(gui: ScreenGui)
	slam = Theme.create("Frame", {
		Name = "Slam",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.35),
		Size = UDim2.fromScale(0.8, 0.2),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	Theme.getScale(slam)
	slamTitle = Theme.label({
		Name = "Title",
		Font = Theme.Fonts.Banner,
		Text = "MONSTERS INCOMING!",
		TextColor3 = Color3.fromRGB(255, 80, 70),
		Size = UDim2.fromScale(1, 0.65),
		MaxTextSize = 100,
		StrokeThickness = 5,
		ZIndex = 21,
		Parent = slam,
	})
	slamSub = Theme.label({
		Name = "Sub",
		Text = Theme.Icons.Sword .. " DEFEND YOUR TOWER! " .. Theme.Icons.Sword,
		Position = UDim2.fromScale(0.1, 0.65),
		Size = UDim2.fromScale(0.8, 0.33),
		MaxTextSize = 48,
		StrokeThickness = 3,
		ZIndex = 21,
		Parent = slam,
	})
end

local function buildCard(gui: ScreenGui)
	card = Theme.create("Frame", {
		Name = "WaveCleared",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.32),
		Size = UDim2.fromScale(0.5, 0.2),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Visible = false,
		ZIndex = 20,
		Parent = gui,
	})
	Theme.aspect(card, 2.6)
	Theme.corner(card, 0.15)
	Theme.stroke(card, 5, C.Stroke)
	Theme.gradient(card, Theme.ButtonColors.green[1], Theme.ButtonColors.green[2], 90)
	Theme.getScale(card)
	cardTitle = Theme.label({
		Name = "Title",
		Font = Theme.Fonts.Banner,
		Text = "WAVE CLEARED!",
		Size = UDim2.fromScale(0.9, 0.38),
		Position = UDim2.fromScale(0.05, 0.06),
		MaxTextSize = 60,
		StrokeThickness = 4,
		ZIndex = 21,
		Parent = card,
	})
	cardBody = Theme.label({
		Name = "Body",
		RichText = true,
		Size = UDim2.fromScale(0.9, 0.48),
		Position = UDim2.fromScale(0.05, 0.46),
		MaxTextSize = 36,
		StrokeThickness = 3,
		ZIndex = 21,
		Parent = card,
	})
end

----------------------------------------------------------------------
-- behaviour
----------------------------------------------------------------------
local function setVignette(on: boolean)
	if on == vignetteOn then
		return
	end
	vignetteOn = on
	for _, t in vignetteTweens do
		t:Cancel()
	end
	table.clear(vignetteTweens)
	for _, f in vignette do
		if on then
			f.Visible = true
			f.BackgroundTransparency = 0.85
			local t = TweenService:Create(f, TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
				BackgroundTransparency = 0.6,
			})
			t:Play()
			table.insert(vignetteTweens, t)
		else
			f.Visible = false
		end
	end
end

local function updateVignette()
	setVignette(Store.cycle.phase == "Warning" and Store.zone > 0)
end

local function showWarning()
	banner.Visible = true
	local s = Theme.getScale(banner)
	s.Scale = 0.6
	Theme.tween(s, 0.3, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	lastCount = -1
	task.defer(startStripes)
end

local function hideBanner()
	if not banner.Visible then
		return
	end
	stopStripes()
	banner.Visible = false
end

local function doSlam()
	Theme.sfx("slam")
	slam.Visible = true
	slamTitle.TextTransparency = 0
	slamSub.TextTransparency = 0
	local s = Theme.getScale(slam)
	s.Scale = 3
	Theme.tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	task.delay(0.35, function()
		Theme.shake(slam)
	end)
	task.delay(2.3, function()
		Theme.tween(slamTitle, 0.3, { TextTransparency = 1 })
		Theme.tween(slamSub, 0.3, { TextTransparency = 1 })
		Theme.tween(s, 0.3, { Scale = 0.6 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end)
	task.delay(2.65, function()
		slam.Visible = false
	end)
end

local function showSummary()
	local coins, kills = waveCoins, waveKills
	-- give StateUpdate a moment to land so injured creatures are current
	task.delay(0.5, function()
		local injured = {}
		for _, c in Store.state.creatures do
			if type(c) == "table" and (c.injuredWaves or 0) > 0 then
				table.insert(injured, Store.creatureName(c.id))
			end
		end
		local lines = string.format(
			'<font color="#FFE46A">+%s %s</font>  ·  %d monster%s',
			Theme.formatNumber(coins),
			Theme.Icons.Coin,
			kills,
			kills == 1 and "" or "s"
		)
		if #injured > 0 then
			lines ..= string.format('\n<font color="#D0D0D8">%s Injured: %s</font>', Theme.Icons.Injured, Theme.escape(table.concat(injured, ", ")))
		end
		cardTitle.Text = kills > 0 and "WAVE CLEARED!" or "WAVE OVER!"
		cardBody.Text = lines
		card.Visible = true
		local s = Theme.getScale(card)
		s.Scale = 0.4
		Theme.tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		Theme.sfx("fanfare")
		task.delay(3.5, function()
			Theme.tween(s, 0.2, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.delay(0.22, function()
				card.Visible = false
			end)
		end)
	end)
end

local function onCycle(phase: string, _endsAt: number, prevPhase: string?)
	if phase == "Warning" then
		showWarning()
	else
		hideBanner()
	end
	if phase == "Invasion" then
		inWave = true
		waveCoins, waveKills = 0, 0
		if prevPhase ~= nil then
			doSlam()
		end
	elseif prevPhase == "Invasion" and inWave then
		inWave = false
		showSummary()
	end
	updateVignette()
end

-- Called ~5x/s from UIMain.
function InvasionBanner.tick(now: number)
	if not banner or not banner.Visible then
		return
	end
	local n = math.max(0, math.ceil(Store.cycle.endsAt - now))
	if n == lastCount then
		return
	end
	lastCount = n
	countLabel.Text = tostring(n)
	if Store.zone > 0 then
		bannerText.Text = Theme.Icons.Warning .. " GET HOME! ROAD CLOSES IN"
	else
		bannerText.Text = Theme.Icons.Warning .. " MONSTERS INCOMING IN"
	end
	local s = Theme.getScale(countLabel)
	s.Scale = 1.3
	Theme.tween(s, 0.3, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- MonsterKilled tally (coins go to the plot owner, so these are "my" coins).
function InvasionBanner.onKill(coins: any)
	if inWave then
		waveCoins += tonumber(coins) or 0
		waveKills += 1
	end
end

-- Short red edge flash (Flung). Leaves the Warning pulse alone.
function InvasionBanner.flash()
	if vignetteOn then
		return
	end
	for _, f in vignette do
		f.Visible = true
		f.BackgroundTransparency = 0.3
		Theme.tween(f, 0.5, { BackgroundTransparency = 1 })
	end
	task.delay(0.55, function()
		if not vignetteOn then
			for _, f in vignette do
				f.Visible = false
			end
		end
	end)
end

function InvasionBanner.init(overlay: ScreenGui, fx: ScreenGui)
	buildVignette(fx)
	buildBanner(overlay)
	buildSlam(overlay)
	buildCard(overlay)
	Store.cycleChanged:Connect(onCycle)
	Store.zoneChanged:Connect(function()
		updateVignette()
		lastCount = -1 -- refresh banner copy
	end)
end

return InvasionBanner
