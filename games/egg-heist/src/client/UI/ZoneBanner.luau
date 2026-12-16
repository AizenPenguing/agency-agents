-- ZoneBanner: ZoneEntered(i) -> big centred zone title in the zone's accent colour, fades after 2 s.
-- Zone 0 -> "Safe Zone" (only when coming back from the road).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)

local ZoneBanner = {}

local HOLD = 2
local frame, title, sub, underline, titleStroke
local token = 0

local function maxRarity(pool: { [string]: number }?): string?
	if not pool then
		return nil
	end
	local best, bestRank = nil, 0
	for r in pool do
		local rank = Store.rarityRank(r)
		if rank > bestRank then
			best, bestRank = r, rank
		end
	end
	return best
end

local function show(text: string, subtitle: string, accent: Color3)
	token += 1
	local my = token
	title.Text = text
	title.TextColor3 = accent
	titleStroke.Color = Theme.Colors.TextStroke
	sub.Text = subtitle
	underline.BackgroundColor3 = accent
	frame.Visible = true
	title.TextTransparency = 0
	sub.TextTransparency = 0
	underline.BackgroundTransparency = 0
	titleStroke.Transparency = 0
	local s = Theme.getScale(frame)
	s.Scale = 0.5
	Theme.tween(s, 0.35, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
	underline.Size = UDim2.fromScale(0, 0.04)
	Theme.tween(underline, 0.4, { Size = UDim2.fromScale(0.5, 0.04) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(HOLD, function()
		if my ~= token then
			return
		end
		Theme.tween(title, 0.5, { TextTransparency = 1 })
		Theme.tween(titleStroke, 0.5, { Transparency = 1 })
		Theme.tween(sub, 0.5, { TextTransparency = 1 })
		Theme.tween(underline, 0.5, { BackgroundTransparency = 1 })
		task.delay(0.52, function()
			if my == token then
				frame.Visible = false
			end
		end)
	end)
end

local function onZone(zone: number, prev: number)
	if zone == prev then
		return
	end
	if zone <= 0 then
		if prev and prev > 0 then
			show("SAFE ZONE", "Guardians can't follow you here", Theme.Colors.Green)
		end
		return
	end
	local z = Config.Zones[zone]
	if not z then
		return
	end
	local theme = Config.ZoneThemes[z.id]
	local accent = theme and theme.accent or Theme.Colors.Text
	local guardian = Config.Guardians[z.guardian]
	local best = maxRarity(z.eggPool)
	local parts = {}
	if guardian then
		table.insert(parts, "Guardian: " .. guardian.displayName)
	end
	if best then
		table.insert(parts, "Eggs up to " .. best)
	end
	show(string.format("%s %s", Theme.icon(z.id, Theme.Icons.Zone), string.upper(z.displayName)), table.concat(parts, "  ·  "), accent)
end

function ZoneBanner.init(gui: ScreenGui)
	frame = Theme.create("Frame", {
		Name = "ZoneBanner",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromScale(0.7, 0.16),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	title = Theme.label({
		Name = "Title",
		Font = Theme.Fonts.Banner,
		Size = UDim2.fromScale(1, 0.62),
		MaxTextSize = 90,
		StrokeThickness = 0,
		ZIndex = 6,
		Parent = frame,
	})
	titleStroke = Theme.stroke(title, 4, Theme.Colors.TextStroke, Enum.ApplyStrokeMode.Contextual)
	underline = Theme.create("Frame", {
		Name = "Underline",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.64),
		Size = UDim2.fromScale(0.5, 0.04),
		BorderSizePixel = 0,
		ZIndex = 6,
		Parent = frame,
	})
	Theme.corner(underline, 0.5)
	sub = Theme.label({
		Name = "Sub",
		Font = Theme.Fonts.Display,
		Position = UDim2.fromScale(0.1, 0.72),
		Size = UDim2.fromScale(0.8, 0.26),
		MaxTextSize = 34,
		ZIndex = 6,
		Parent = frame,
	})
	Store.zoneChanged:Connect(onZone)
end

return ZoneBanner
