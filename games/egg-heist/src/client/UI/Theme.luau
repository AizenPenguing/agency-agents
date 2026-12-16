-- Theme: design tokens + tiny component factory for every Egg Heist GUI.
-- See docs/UI_SPEC.md §1 (tokens) and docs/RESEARCH.md §3.1.
-- Everything is built in code; no asset ids are required.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local GuiService = game:GetService("GuiService")
local Workspace = game:GetService("Workspace")

local Signal = require(script.Parent.Signal)

local Theme = {}

----------------------------------------------------------------------
-- Tokens
----------------------------------------------------------------------
Theme.Fonts = {
	Display = Enum.Font.FredokaOne, -- titles, numbers, buttons
	Body = Enum.Font.GothamBold, -- descriptions, small labels
	Banner = Enum.Font.LuckiestGuy, -- big shouty banners only
}

Theme.Colors = {
	Panel = Color3.fromRGB(40, 42, 64),
	PanelDark = Color3.fromRGB(27, 29, 46),
	PanelLight = Color3.fromRGB(62, 66, 98),
	Stroke = Color3.fromRGB(20, 20, 30),
	TextStroke = Color3.fromRGB(25, 25, 35),
	Text = Color3.fromRGB(255, 255, 255),
	TextDim = Color3.fromRGB(190, 196, 225),
	TextDark = Color3.fromRGB(35, 30, 20),
	Green = Color3.fromRGB(70, 200, 90),
	Blue = Color3.fromRGB(60, 140, 255),
	Red = Color3.fromRGB(230, 60, 60),
	Yellow = Color3.fromRGB(255, 190, 40),
	Gold = Color3.fromRGB(255, 205, 60),
	Grey = Color3.fromRGB(125, 128, 145),
	PriceBad = Color3.fromRGB(255, 90, 90),
	Coin = Color3.fromRGB(255, 214, 70),
	Hp = Color3.fromRGB(90, 225, 100),
	HpLow = Color3.fromRGB(240, 70, 60),
}

-- Button gradients: { top, bottom }. Top is ~25% lighter than bottom.
Theme.ButtonColors = {
	green = { Color3.fromRGB(120, 235, 110), Color3.fromRGB(60, 180, 70) },
	blue = { Color3.fromRGB(110, 185, 255), Color3.fromRGB(45, 115, 230) },
	red = { Color3.fromRGB(255, 120, 110), Color3.fromRGB(210, 50, 50) },
	yellow = { Color3.fromRGB(255, 225, 110), Color3.fromRGB(240, 165, 30) },
	grey = { Color3.fromRGB(160, 162, 178), Color3.fromRGB(105, 108, 125) },
	dark = { Color3.fromRGB(80, 84, 120), Color3.fromRGB(50, 53, 80) },
}

-- Toast / Notify kinds (RESEARCH §3.7)
Theme.Kinds = {
	info = { color = Color3.fromRGB(60, 140, 255), icon = "ℹ️", text = Color3.fromRGB(255, 255, 255) },
	success = { color = Color3.fromRGB(70, 200, 90), icon = "✔️", text = Color3.fromRGB(255, 255, 255) },
	warning = { color = Color3.fromRGB(255, 190, 40), icon = "⚠️", text = Color3.fromRGB(40, 30, 10) },
	danger = { color = Color3.fromRGB(230, 60, 60), icon = "✖️", text = Color3.fromRGB(255, 255, 255) },
}

-- Placeholder emoji icons (swap for ImageLabels in the polish pass; see UI_SPEC §8).
Theme.Icons = {
	Coin = "🪙",
	Egg = "🥚",
	Hatched = "🐣",
	Shop = "🛒",
	Creatures = "🐾", -- legacy key; player-facing name is "Pets"
	Pets = "🐾",
	Heal = "💚",
	Robux = "⚡",
	Tower = "🏰",
	Debug = "🛠",
	MusicOn = "🔊",
	MusicOff = "🔇",
	Settings = "⚙️",
	Lock = "🔒",
	Heart = "❤️",
	Sword = "⚔️",
	Range = "🎯",
	Injured = "🩹",
	Warning = "⚠️",
	Road = "🛣️",
	Shield = "🛡️",
	-- creature families (Config.Creatures[*].family)
	Dragon = "🐉",
	Dino = "🦖",
	-- cosmetic types (Config.Cosmetics[*].type)
	Trail = "✨",
	Hat = "🎩",
	BaseColor = "🎨",
	-- upgrade keys (Config.Upgrades); unknown keys fall back to Upgrade
	Upgrade = "⬆️",
	WalkSpeed = "👟",
	Defense = "🛡️",
	Damage = "💥",
	TowerSlots = "🏰",
	HatchSpeed = "🔥",
	-- zone ids (Config.Zones[*].id); unknown ids fall back to Zone
	Zone = "📍",
	Meadow = "🌼",
	Frost = "❄️",
	Volcano = "🌋",
	City = "🏙️",
	Void = "🌀",
}

function Theme.icon(key: string?, fallback: string?): string
	if key and Theme.Icons[key] then
		return Theme.Icons[key]
	end
	return fallback or "❔"
end

-- TODO(audio): fill in rbxassetid:// ids in the polish pass. Theme.sfx() is a no-op until then.
Theme.Sounds = {
	click = "",
	pop = "", -- panel open
	purchase = "", -- "cha-ching"
	error = "", -- buzz
	tick = "", -- countdown tick
	slam = "", -- invasion slam
	crack = "", -- egg crack
	fanfare = "", -- rare reveal
	toast = "",
	coin = "",
}

local soundCache = {}
function Theme.sfx(name: string)
	local id = Theme.Sounds[name]
	if not id or id == "" then
		return
	end
	local s = soundCache[name]
	if not s then
		s = Instance.new("Sound")
		s.Name = "UI_" .. name
		s.SoundId = id
		s.Volume = 0.6
		s.Parent = SoundService
		soundCache[name] = s
	end
	SoundService:PlayLocalSound(s)
end

----------------------------------------------------------------------
-- Layout / scaling
----------------------------------------------------------------------
Theme.layoutChanged = Signal.new() -- (layout)
Theme.layout = {
	viewport = Vector2.new(1920, 1080),
	scale = 1, -- viewport.Y / 1080, clamped; used for UIStroke thickness
	compact = false, -- phone-ish
	portrait = false,
}

local strokes = setmetatable({}, { __mode = "k" }) -- UIStroke -> base thickness

local function computeLayout()
	local cam = Workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
	if vp.X < 2 or vp.Y < 2 then
		vp = Vector2.new(1920, 1080)
	end
	local l = Theme.layout
	l.viewport = vp
	l.scale = math.clamp(vp.Y / 1080, 0.35, 2)
	l.portrait = vp.Y > vp.X
	l.compact = vp.Y < 520 or vp.X < 820 or (UserInputService.TouchEnabled and vp.X < 1100)
	for stroke, base in strokes do
		stroke.Thickness = math.max(1, base * l.scale)
	end
	Theme.layoutChanged:Fire(l)
end

local cameraConn
function Theme.init()
	local function hookCamera()
		if cameraConn then
			cameraConn:Disconnect()
		end
		local cam = Workspace.CurrentCamera
		if cam then
			cameraConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(computeLayout)
		end
		computeLayout()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
	hookCamera()
end

-- Height of the Roblox top bar (keep the top-left free for core buttons).
function Theme.topbarHeight(): number
	local ok, inset = pcall(function()
		return GuiService.TopbarInset
	end)
	if ok and inset and inset.Height > 0 then
		return inset.Height
	end
	return 58
end

function Theme.usingGamepad(): boolean
	local t = UserInputService:GetLastInputType()
	return t == Enum.UserInputType.Gamepad1
		or t == Enum.UserInputType.Gamepad2
		or t == Enum.UserInputType.Gamepad3
		or t == Enum.UserInputType.Gamepad4
end

----------------------------------------------------------------------
-- Instance helpers
----------------------------------------------------------------------
function Theme.create(className: string, props: { [string]: any }?, children: { Instance }?): any
	local inst = Instance.new(className)
	local parent = nil
	if props then
		for k, v in props do
			if k == "Parent" then
				parent = v
			else
				inst[k] = v
			end
		end
	end
	if children then
		for _, c in children do
			c.Parent = inst
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

function Theme.corner(parent: Instance, scale: number?, offset: number?)
	return Theme.create("UICorner", { CornerRadius = UDim.new(scale or 0, offset or 0), Parent = parent })
end

-- UIStroke whose thickness scales with viewport height / 1080.
function Theme.stroke(parent: Instance, thickness: number?, color: Color3?, mode: Enum.ApplyStrokeMode?, transparency: number?)
	local base = thickness or 3
	local s = Instance.new("UIStroke")
	s.Thickness = math.max(1, base * Theme.layout.scale)
	s.Color = color or Theme.Colors.Stroke
	s.ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Transparency = transparency or 0
	s.Parent = parent
	strokes[s] = base
	return s
end

function Theme.setStrokeThickness(s: UIStroke, base: number)
	strokes[s] = base
	s.Thickness = math.max(1, base * Theme.layout.scale)
end

function Theme.gradient(parent: Instance, top: Color3, bottom: Color3, rotation: number?)
	return Theme.create("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = rotation or 90,
		Parent = parent,
	})
end

function Theme.padding(parent: Instance, scale: number?, offset: number?)
	local u = UDim.new(scale or 0, offset or 0)
	return Theme.create("UIPadding", {
		PaddingLeft = u,
		PaddingRight = u,
		PaddingTop = u,
		PaddingBottom = u,
		Parent = parent,
	})
end

function Theme.aspect(parent: Instance, ratio: number, dominant: Enum.DominantAxis?)
	return Theme.create("UIAspectRatioConstraint", {
		AspectRatio = ratio,
		DominantAxis = dominant or Enum.DominantAxis.Width,
		Parent = parent,
	})
end

function Theme.getScale(obj: Instance): UIScale
	local s = obj:FindFirstChildOfClass("UIScale")
	if not s then
		s = Instance.new("UIScale")
		s.Parent = obj
	end
	return s
end

-- Text label: TextScaled + size constraint + dark contextual stroke.
-- Extra keys: MaxTextSize, MinTextSize, StrokeThickness (0 = none), StrokeColor.
function Theme.label(props: { [string]: any }): TextLabel
	local maxSize = props.MaxTextSize or 48
	local minSize = props.MinTextSize or 10
	local strokeThickness = props.StrokeThickness
	local strokeColor = props.StrokeColor
	props.MaxTextSize = nil
	props.MinTextSize = nil
	props.StrokeThickness = nil
	props.StrokeColor = nil
	local defaults = {
		BackgroundTransparency = 1,
		Font = Theme.Fonts.Display,
		TextColor3 = Theme.Colors.Text,
		TextScaled = true,
		TextWrapped = true,
		Text = "",
	}
	for k, v in defaults do
		if props[k] == nil then
			props[k] = v
		end
	end
	local className = props.ClassName or "TextLabel"
	props.ClassName = nil
	local lbl = Theme.create(className, props)
	Theme.create("UITextSizeConstraint", {
		MaxTextSize = math.clamp(maxSize, 1, 100),
		MinTextSize = math.clamp(minSize, 1, 100),
		Parent = lbl,
	})
	if strokeThickness ~= 0 then
		Theme.stroke(lbl, strokeThickness or 2, strokeColor or Theme.Colors.TextStroke, Enum.ApplyStrokeMode.Contextual)
	end
	return lbl
end

----------------------------------------------------------------------
-- Motion
----------------------------------------------------------------------
local infoCache = {}
function Theme.info(time: number, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): TweenInfo
	local st = style or Enum.EasingStyle.Quad
	local d = dir or Enum.EasingDirection.Out
	local key = string.format("%.3f|%s|%s", time, st.Name, d.Name)
	local info = infoCache[key]
	if not info then
		info = TweenInfo.new(time, st, d)
		infoCache[key] = info
	end
	return info
end

function Theme.tween(obj: Instance, time: number, goals: { [string]: any }, style: Enum.EasingStyle?, dir: Enum.EasingDirection?): Tween
	local t = TweenService:Create(obj, Theme.info(time, style, dir), goals)
	t:Play()
	return t
end

-- Quick "bump": scale up, spring back.
function Theme.punch(obj: Instance, amount: number?, time: number?)
	local s = Theme.getScale(obj)
	s.Scale = amount or 1.15
	Theme.tween(s, time or 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
end

-- Horizontal "no" shake (rotation based, so it never fights layouts).
function Theme.shake(obj: GuiObject)
	task.spawn(function()
		for _, r in { -6, 5, -3, 2, 0 } do
			Theme.tween(obj, 0.05, { Rotation = r }, Enum.EasingStyle.Sine)
			task.wait(0.05)
		end
	end)
end

----------------------------------------------------------------------
-- Formatting
----------------------------------------------------------------------
function Theme.formatNumber(n: number): string
	n = math.floor((n or 0) + 0.5)
	local neg = n < 0
	if math.abs(n) >= 1e7 then
		return string.format("%s%.1fM", neg and "-" or "", math.abs(n) / 1e6)
	end
	local s = tostring(math.abs(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return (neg and "-" or "") .. out
end

function Theme.formatTime(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Player-facing naming: code says "creature", players read "Pet" (ARCHITECTURE v0.2).
-- Used on Config text and server Notify text so stray "creature" wording never reaches the screen.
function Theme.petify(s: string): string
	return (s:gsub("Creatures", "Pets"):gsub("creatures", "pets"):gsub("CREATURES", "PETS")
		:gsub("Creature", "Pet"):gsub("creature", "pet"):gsub("CREATURE", "PET"))
end

-- Escape user/server text before inserting it into a RichText string.
function Theme.escape(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

function Theme.toHex(c: Color3): string
	return string.format("#%02X%02X%02X", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

----------------------------------------------------------------------
-- Chunky button: gradient + stroke + bouncy UIScale hover/press.
-- opts: Text, Color ("green"|"blue"|"red"|"yellow"|"grey"|"dark"), Corner (scale), MaxTextSize,
--       Font, RichText, onClick, + any TextButton property (Size, Position, AnchorPoint, Parent, Name...).
----------------------------------------------------------------------
function Theme.setButtonColor(btn: GuiObject, colorName: string)
	local pair = Theme.ButtonColors[colorName] or Theme.ButtonColors.green
	local g = btn:FindFirstChild("Gradient")
	if g and g:IsA("UIGradient") then
		g.Color = ColorSequence.new(pair[1], pair[2])
	end
	btn:SetAttribute("ColorName", colorName)
end

function Theme.button(opts: { [string]: any }): TextButton
	local colorName = opts.Color or "green"
	local onClick = opts.onClick
	local corner = opts.Corner or 0.25
	local maxText = opts.MaxTextSize or 36
	local strokeBase = opts.StrokeThickness or 3
	opts.Color = nil
	opts.onClick = nil
	opts.Corner = nil
	opts.MaxTextSize = nil
	opts.StrokeThickness = nil

	local props = {
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Font = Theme.Fonts.Display,
		TextColor3 = Theme.Colors.Text,
		TextScaled = true,
		TextWrapped = true,
		Selectable = true,
		Text = "",
	}
	for k, v in opts do
		props[k] = v
	end
	local btn = Theme.create("TextButton", props)
	Theme.corner(btn, corner)
	local g = Theme.create("UIGradient", { Name = "Gradient", Rotation = 90, Parent = btn })
	g.Color = ColorSequence.new(Theme.ButtonColors[colorName][1], Theme.ButtonColors[colorName][2])
	btn:SetAttribute("ColorName", colorName)
	Theme.stroke(btn, strokeBase, Theme.Colors.Stroke, Enum.ApplyStrokeMode.Border)
	-- text stroke lives on a child label so the button's Border stroke stays chunky.
	Theme.create("UITextSizeConstraint", { MaxTextSize = maxText, MinTextSize = 9, Parent = btn })
	Theme.create("UIPadding", {
		PaddingLeft = UDim.new(0.06, 0),
		PaddingRight = UDim.new(0.06, 0),
		PaddingTop = UDim.new(0.12, 0),
		PaddingBottom = UDim.new(0.12, 0),
		Parent = btn,
	})

	local scale = Theme.getScale(btn)
	local hovered = false
	local function to(v: number, t: number)
		Theme.tween(scale, t, { Scale = v }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	end
	btn.MouseEnter:Connect(function()
		hovered = true
		to(1.06, 0.12)
	end)
	btn.MouseLeave:Connect(function()
		hovered = false
		to(1, 0.12)
	end)
	btn.SelectionGained:Connect(function()
		hovered = true
		to(1.06, 0.12)
	end)
	btn.SelectionLost:Connect(function()
		hovered = false
		to(1, 0.12)
	end)
	btn.MouseButton1Down:Connect(function()
		to(0.92, 0.06)
	end)
	btn.MouseButton1Up:Connect(function()
		to(hovered and 1.06 or 1, 0.12)
	end)
	if onClick then
		btn.Activated:Connect(function()
			Theme.sfx("click")
			-- touch never fires MouseButton1Up reliably after a drag; settle the scale here too
			to(hovered and 1.06 or 1, 0.12)
			onClick(btn)
		end)
	end
	return btn
end

-- Button whose caption is a stroked child label (better legibility on gradients).
function Theme.labelButton(opts: { [string]: any }): (TextButton, TextLabel)
	local text = opts.Text or ""
	local maxText = opts.MaxTextSize or 36
	local font = opts.Font or Theme.Fonts.Display
	local rich = opts.RichText or false
	local textColor = opts.TextColor3 or Theme.Colors.Text
	opts.Text = ""
	opts.MaxTextSize = nil
	opts.Font = nil
	opts.RichText = nil
	opts.TextColor3 = nil
	local btn = Theme.button(opts)
	local lbl = Theme.label({
		Name = "Caption",
		Size = UDim2.fromScale(1, 1),
		Text = text,
		Font = font,
		RichText = rich,
		TextColor3 = textColor,
		MaxTextSize = maxText,
		Parent = btn,
	})
	return btn, lbl
end

-- Thin progress bar. Returns (bg, fill). Set fill.Size = UDim2.fromScale(pct, 1).
function Theme.bar(props: { [string]: any }, fillColor: Color3)
	props.BackgroundColor3 = props.BackgroundColor3 or Theme.Colors.PanelDark
	props.BorderSizePixel = 0
	local bg = Theme.create("Frame", props)
	Theme.corner(bg, 0.5)
	Theme.stroke(bg, 2, Theme.Colors.Stroke)
	local fill = Theme.create("Frame", {
		Name = "Fill",
		BackgroundColor3 = fillColor,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = bg,
	})
	Theme.corner(fill, 0.5)
	return bg, fill
end

return Theme
