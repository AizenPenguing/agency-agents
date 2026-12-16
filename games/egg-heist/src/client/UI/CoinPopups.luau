-- CoinPopups: MonsterKilled(position, coins, rarity) -> floating "+N 🪙" BillboardGui in the world.
-- Client-only instances, cleaned up by Debris.

local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)

local CoinPopups = {}

local LIFETIME = 0.9

function CoinPopups.spawn(position: any, coins: any, rarity: any)
	if typeof(position) ~= "Vector3" then
		return
	end
	local amount = tonumber(coins) or 0
	if amount <= 0 then
		return
	end
	local rank = Store.rarityRank(type(rarity) == "string" and rarity or nil)
	local big = 1 + math.min(rank, 6) * 0.12 -- rarer kill -> bigger number

	local att = Instance.new("Attachment")
	att.Name = "CoinPopup"
	att.Position = position + Vector3.new(math.random(-10, 10) / 10, 0, math.random(-10, 10) / 10)
	att.Parent = Workspace.Terrain

	local bb = Theme.create("BillboardGui", {
		Name = "Popup",
		Size = UDim2.fromScale(4 * big, 1.6 * big), -- studs
		StudsOffset = Vector3.new(0, 2, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 250,
		ResetOnSpawn = false,
		Parent = att,
	})
	local lbl = Theme.label({
		Name = "Text",
		Text = string.format("+%s %s", Theme.formatNumber(amount), Theme.Icons.Coin),
		TextColor3 = Theme.Colors.Coin,
		Size = UDim2.fromScale(1, 1),
		MaxTextSize = 100,
		StrokeThickness = 3,
		StrokeColor = rank >= 3 and Store.rarityColor(rarity) or Theme.Colors.TextStroke,
		Parent = bb,
	})
	local stroke = lbl:FindFirstChildOfClass("UIStroke")

	Theme.tween(bb, LIFETIME, { StudsOffset = Vector3.new(0, 5, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	task.delay(LIFETIME * 0.35, function()
		Theme.tween(lbl, LIFETIME * 0.6, { TextTransparency = 1 })
		if stroke then
			Theme.tween(stroke, LIFETIME * 0.6, { Transparency = 1 })
		end
	end)
	Debris:AddItem(att, LIFETIME + 0.1)
end

return CoinPopups
