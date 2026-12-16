-- HealControls: the reusable "heal an injured pet" widget (Pets panel detail bar + Shop > Pet Hospital).
--   [ Heal 🪙30 (0:45) ] [ Heal now ⚡ Robux ]
--   while healing:  [ 💚 Healing 0:23 ▓▓▓░░ ] [ Heal now ⚡ Robux ]
-- Coin button  -> HealPet(uid)        (grey + red price when unaffordable; toast, nothing sent)
-- Robux button -> HealPetInstant(uid) (server prompts the developer product, or Notifies if not set up;
--                 with state.instantHeals > 0 it reads "Use free instant heal (N)" and heals without a purchase)
-- Numbers come from Config.Heal / Config.DevProducts; the timer from creature.healEndsAt (server time).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Toasts = require(script.Parent.Toasts)
local Net = require(script.Parent.Net)

local HealControls = {}
HealControls.__index = HealControls

local C = Theme.Colors

-- uid -> { endsAt, total }: the bar's 100% is the longest remaining time we have seen for this heal,
-- so a server-side debug multiplier on heal time still yields a sensible bar.
local totals = {}

function HealControls.healProgress(c, now: number): (number, number)
	local endsAt = Store.healEndsAt(c)
	if not endsAt then
		return 0, 0
	end
	local left = math.max(0, endsAt - now)
	local rec = totals[c.uid]
	if not rec or rec.endsAt ~= endsAt then
		rec = { endsAt = endsAt, total = math.max(Store.healSeconds(c), left, 1) }
		totals[c.uid] = rec
	end
	return math.clamp(1 - left / rec.total, 0, 1), left
end

-- Short status text for list rows: "🩹 Injured: 2 waves" / "💚 Healing 0:23".
function HealControls.statusText(c, now: number): string
	if Store.healEndsAt(c) then
		local _, left = HealControls.healProgress(c, now)
		if left <= 0 then
			return string.format('<font color="#7CFF9A">%s Almost healed…</font>', Theme.Icons.Heal)
		end
		return string.format('<font color="#7CFF9A">%s Healing %s</font>', Theme.Icons.Heal, Theme.formatTime(left))
	end
	local w = tonumber(c.injuredWaves) or 0
	return string.format('<font color="#FF8A8A">%s Injured: %d wave%s</font>', Theme.Icons.Injured, w, w == 1 and "" or "s")
end

local function instantConfigured(): boolean
	local p = Config.DevProducts and Config.DevProducts.InstantHeal
	return type(p) == "number" and p ~= 0
end

-- props: Name, Position, Size, Parent, ZIndex?, MaxTextSize?
function HealControls.new(props: { [string]: any })
	local self = setmetatable({}, HealControls)
	local maxText = props.MaxTextSize or 24
	local z = props.ZIndex or 1
	self.uid = nil
	self.pendingUntil = 0
	self.lastCaption = nil

	self.frame = Theme.create("Frame", {
		Name = props.Name or "Heal",
		BackgroundTransparency = 1,
		Position = props.Position or UDim2.new(),
		Size = props.Size or UDim2.fromScale(1, 1),
		ZIndex = z,
		Visible = false,
		Parent = props.Parent,
	})

	self.coin, self.coinCaption = Theme.labelButton({
		Name = "HealCoins",
		Color = "green",
		RichText = true,
		Size = UDim2.fromScale(0.49, 0.72),
		MaxTextSize = maxText,
		ZIndex = z,
		Parent = self.frame,
		onClick = function()
			self:_onCoin()
		end,
	})

	self.healing = Theme.create("Frame", {
		Name = "Healing",
		BackgroundColor3 = C.PanelDark,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.49, 0.72),
		ZIndex = z,
		Visible = false,
		Parent = self.frame,
	})
	Theme.corner(self.healing, 0.25)
	Theme.stroke(self.healing, 3, C.Hp)
	self.healLabel = Theme.label({
		Name = "Text",
		RichText = true,
		Size = UDim2.fromScale(0.92, 0.5),
		Position = UDim2.fromScale(0.04, 0.06),
		MaxTextSize = maxText,
		ZIndex = z,
		Parent = self.healing,
	})
	local barBg, barFill = Theme.bar({
		Name = "Bar",
		Size = UDim2.fromScale(0.86, 0.24),
		Position = UDim2.fromScale(0.07, 0.64),
		ZIndex = z,
		Parent = self.healing,
	}, C.Hp)
	barFill.ZIndex = z
	self.barBg = barBg
	self.barFill = barFill

	self.robux, self.robuxCaption = Theme.labelButton({
		Name = "HealRobux",
		Text = string.format("Heal now %s Robux", Theme.Icons.Robux),
		Color = "yellow",
		Position = UDim2.fromScale(0.51, 0),
		Size = UDim2.fromScale(0.49, 0.72),
		MaxTextSize = maxText,
		ZIndex = z,
		Parent = self.frame,
		onClick = function()
			if self.uid then
				Net.fire("HealPetInstant", self.uid)
			end
		end,
	})

	self.hint = Theme.label({
		Name = "Hint",
		Font = Theme.Fonts.Body,
		TextColor3 = C.TextDim,
		Position = UDim2.fromScale(0.51, 0.76),
		Size = UDim2.fromScale(0.49, 0.24),
		MaxTextSize = math.max(12, maxText - 8),
		StrokeThickness = 1,
		Text = "(not set up)",
		ZIndex = z,
		Parent = self.frame,
	})
	self.coinHint = Theme.label({
		Name = "CoinHint",
		Font = Theme.Fonts.Body,
		TextColor3 = C.TextDim,
		Position = UDim2.fromScale(0, 0.76),
		Size = UDim2.fromScale(0.49, 0.24),
		MaxTextSize = math.max(12, maxText - 8),
		StrokeThickness = 1,
		Text = "",
		ZIndex = z,
		Parent = self.frame,
	})
	return self
end

function HealControls:_find()
	if not self.uid then
		return nil
	end
	local c = Store.state.creatures[self.uid]
	if type(c) == "table" and c.uid == self.uid then
		return c
	end
	for _, cc in Store.state.creatures do
		if type(cc) == "table" and cc.uid == self.uid then
			return cc
		end
	end
	return nil
end

function HealControls:_onCoin()
	local c = self:_find()
	if not c or Store.healEndsAt(c) or os.clock() < self.pendingUntil then
		return
	end
	local cost = Store.healCost(c)
	if Store.state.coins < cost then
		Toasts.notify("warning", string.format("Need %s more coins to heal %s!", Theme.formatNumber(cost - Store.state.coins), Store.creatureName(c.id)))
		Theme.shake(self.coin)
		Theme.sfx("error")
		return
	end
	self.pendingUntil = os.clock() + 1.5
	Net.fire("HealPet", c.uid)
	Theme.punch(self.coin, 1.1, 0.3)
	self:update(c, workspace:GetServerTimeNow())
end

-- c = the creature (or nil to hide). Cheap; safe to call every tick.
function HealControls:update(c, now: number)
	if not c or not Store.isInjured(c) then
		self.frame.Visible = false
		self.uid = nil
		return
	end
	if self.uid ~= c.uid then
		self.pendingUntil = 0
	end
	self.uid = c.uid
	self.frame.Visible = true

	local healing = Store.healEndsAt(c) ~= nil
	self.coin.Visible = not healing
	self.healing.Visible = healing
	if healing then
		local p, left = HealControls.healProgress(c, now)
		self.barFill.Size = UDim2.fromScale(p, 1)
		local text = left > 0 and string.format("%s Healing %s", Theme.Icons.Heal, Theme.formatTime(left)) or (Theme.Icons.Heal .. " Almost done…")
		if self.healLabel.Text ~= text then
			self.healLabel.Text = text
		end
		self.coinHint.Text = "Robux skips the wait"
	else
		local cost = Store.healCost(c)
		local affordable = Store.state.coins >= cost
		local pending = os.clock() < self.pendingUntil
		local caption
		if pending then
			caption = "Healing…"
		else
			caption = string.format(
				'Heal <font color="%s">%s%s</font> (%s)',
				affordable and "#FFFFFF" or Theme.toHex(C.PriceBad),
				Theme.Icons.Coin,
				Theme.formatNumber(cost),
				Theme.formatTime(Store.healSeconds(c))
			)
		end
		if caption ~= self.lastCaption then
			self.coinCaption.Text = caption
			self.lastCaption = caption
		end
		Theme.setButtonColor(self.coin, (affordable and not pending) and "green" or "grey")
		self.coinHint.Text = ""
	end
	local free = Store.state.instantHeals or 0
	local robuxText = free > 0 and string.format("Use free instant heal (%d)", free) or string.format("Heal now %s Robux", Theme.Icons.Robux)
	if self.robuxCaption.Text ~= robuxText then
		self.robuxCaption.Text = robuxText
		Theme.setButtonColor(self.robux, free > 0 and "green" or "yellow")
	end
	self.hint.Visible = free <= 0 and not instantConfigured()
end

return HealControls
