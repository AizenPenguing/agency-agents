-- Toasts: right-side notification stack (Notify remote + local UI feedback).
-- Max 4 visible, newest on top, duplicates merge into "x2", auto-dismiss after 3 s.

local Theme = require(script.Parent.Theme)

local Toasts = {}

local MAX_VISIBLE = 4
local LIFETIME = 3
local container: Frame
local active = {} -- array of toast records, oldest first
local order = 0

local function relayout(l)
	if not container then
		return
	end
	if l.compact then
		container.Size = UDim2.fromScale(0.36, 0.42)
		container.Position = UDim2.new(0.99, 0, 0.2, 0)
	else
		container.Size = UDim2.fromScale(0.24, 0.34)
		container.Position = UDim2.new(0.99, 0, 0.25, 0)
	end
end

function Toasts.init(gui: ScreenGui)
	container = Theme.create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		ZIndex = 50,
		Parent = gui,
	})
	Theme.create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Top,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		Padding = UDim.new(0.025, 0),
		Parent = container,
	})
	Theme.layoutChanged:Connect(relayout)
	relayout(Theme.layout)
end

local function dismiss(rec)
	if rec.dead then
		return
	end
	rec.dead = true
	local i = table.find(active, rec)
	if i then
		table.remove(active, i)
	end
	Theme.tween(rec.card, 0.3, { Position = UDim2.fromScale(1.15, 0), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	Theme.tween(rec.text, 0.25, { TextTransparency = 1 })
	task.delay(0.32, function()
		rec.holder:Destroy()
	end)
end

local function schedule(rec)
	rec.token += 1
	local token = rec.token
	task.delay(LIFETIME, function()
		if rec.token == token then
			dismiss(rec)
		end
	end)
end

-- kind: "info" | "success" | "warning" | "danger"
function Toasts.notify(kind: any, text: any)
	if not container then
		return
	end
	if type(text) ~= "string" or text == "" then
		return
	end
	local k = Theme.Kinds[kind] and kind or "info"
	local style = Theme.Kinds[k]
	local safe = Theme.escape(text)

	-- merge duplicates
	for _, rec in active do
		if rec.raw == text and rec.kind == k and not rec.dead then
			rec.count += 1
			rec.text.Text = string.format("%s  %s  <b>x%d</b>", style.icon, safe, rec.count)
			Theme.punch(rec.card, 1.08, 0.25)
			schedule(rec)
			return
		end
	end

	while #active >= MAX_VISIBLE do
		dismiss(active[1])
	end

	order -= 1 -- newest on top
	local holder = Theme.create("Frame", {
		Name = "Toast",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0.22),
		LayoutOrder = order,
		ZIndex = 50,
		Parent = container,
	})
	local card = Theme.create("Frame", {
		Name = "Card",
		BackgroundColor3 = style.color,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(1.15, 0),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 51,
		Parent = holder,
	})
	Theme.corner(card, 0.25)
	Theme.stroke(card, 3, Theme.Colors.Stroke)
	Theme.gradient(card, Color3.new(1, 1, 1), Color3.fromRGB(215, 215, 215), 90)
	local lbl = Theme.label({
		Name = "Text",
		RichText = true,
		Text = string.format("%s  %s", style.icon, safe),
		TextColor3 = style.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromScale(0.05, 0.12),
		Size = UDim2.fromScale(0.9, 0.76),
		MaxTextSize = 26,
		StrokeThickness = k == "warning" and 0 or 2,
		ZIndex = 52,
		Parent = card,
	})

	local rec = { holder = holder, card = card, text = lbl, raw = text, kind = k, count = 1, token = 0, dead = false }
	table.insert(active, rec)
	Theme.tween(card, 0.25, { Position = UDim2.fromScale(0, 0) }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	Theme.sfx("toast")
	schedule(rec)
end

return Toasts
