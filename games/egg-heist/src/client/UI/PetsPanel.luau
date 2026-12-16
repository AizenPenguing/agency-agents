-- PetsPanel: tower slots (left) + inventory (right) + detail bar (bottom).
-- Code/data name is "creature" (state.creatures, PlaceCreature); every player-facing string says "Pet".
-- Tap-to-select then tap-a-slot (no drag; works on touch and gamepad).
-- Sends PlaceCreature(uid, slot), RemoveCreature(slot); injured pets get HealControls
-- (HealPet(uid) / HealPetInstant(uid)) in the detail bar.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Modal = require(script.Parent.Modal)
local Toasts = require(script.Parent.Toasts)
local Net = require(script.Parent.Net)
local HealControls = require(script.Parent.HealControls)

local PetsPanel = {}

local C = Theme.Colors
local MAX_SLOTS = Config.TowerSlots.Max

local panel, body
local towerTitle, invTitle
local slotGrid, slotLayout
local slots = {} -- [i] = record
local invList, invLayout, emptyState
local rows = {} -- uid -> record
local detail = {}

-- selection: { kind = "creature", uid } | { kind = "locked", slot } | nil
local selection = nil

local function familyIcon(id: string?): string
	local def = id and Config.Creatures[id]
	return Theme.icon(def and def.family, Theme.Icons.Egg)
end

local function rarityLetter(r: string?): string
	if r == "Mythic" then
		return "M"
	end
	return r and r:sub(1, 1) or "?"
end

local function findCreature(uid: string?)
	if not uid then
		return nil
	end
	for _, c in Store.state.creatures do
		if type(c) == "table" and c.uid == uid then
			return c
		end
	end
	return nil
end

local function hpPct(c): number
	local max = tonumber(c.maxHp) or 0
	if max <= 0 then
		return 1
	end
	return math.clamp((tonumber(c.hp) or 0) / max, 0, 1)
end

local function setHp(fill: Frame, c)
	local p = hpPct(c)
	fill.Size = UDim2.fromScale(p, 1)
	fill.BackgroundColor3 = C.HpLow:Lerp(C.Hp, p)
end

----------------------------------------------------------------------
-- slots
----------------------------------------------------------------------
local refresh -- forward

local function onSlotClicked(i: number)
	local s = Store.state
	local occupant = Store.slotMap()[i]
	if i > s.towerSlots then
		selection = { kind = "locked", slot = i }
		Theme.shake(slots[i].button)
		Theme.sfx("error")
	elseif occupant then
		selection = { kind = "creature", uid = occupant.uid }
	elseif selection and selection.kind == "creature" then
		local c = findCreature(selection.uid)
		if c and not c.slot then
			if (c.injuredWaves or 0) > 0 then
				Toasts.notify("warning", string.format("%s is injured! Heal it below or let it rest.", Store.creatureName(c.id)))
				Theme.sfx("error")
			else
				Net.fire("PlaceCreature", c.uid, i)
				Theme.punch(slots[i].button, 1.15, 0.35)
			end
		elseif c and c.slot then
			-- moving a placed pet to another free slot: remove then place (server validates)
			Net.fire("RemoveCreature", c.slot)
			Net.fire("PlaceCreature", c.uid, i)
		end
	else
		Toasts.notify("info", "Pick a pet on the right, then tap a slot.")
	end
	refresh()
end

local function buildSlot(i: number)
	local btn = Theme.button({
		Name = "Slot" .. i,
		Color = "dark",
		Corner = 0.15,
		LayoutOrder = i,
		onClick = function()
			onSlotClicked(i)
		end,
		Parent = slotGrid,
	})
	local pad = btn:FindFirstChildOfClass("UIPadding")
	if pad then
		pad:Destroy()
	end
	local stroke = btn:FindFirstChildOfClass("UIStroke")
	local num = Theme.label({
		Name = "Num",
		Text = tostring(i),
		Font = Theme.Fonts.Body,
		TextColor3 = C.TextDim,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.3, 0.2),
		Position = UDim2.fromScale(0.08, 0.04),
		MaxTextSize = 18,
		Parent = btn,
	})
	local icon = Theme.label({
		Name = "Icon",
		Size = UDim2.fromScale(0.7, 0.55),
		Position = UDim2.fromScale(0.15, 0.12),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = btn,
	})
	local badge = Theme.label({
		Name = "Rarity",
		Size = UDim2.fromScale(0.3, 0.26),
		Position = UDim2.fromScale(0.66, 0.5),
		MaxTextSize = 26,
		Parent = btn,
	})
	local hpBg, hpFill = Theme.bar({
		Name = "Hp",
		Size = UDim2.fromScale(0.8, 0.09),
		Position = UDim2.fromScale(0.1, 0.82),
		Parent = btn,
	}, C.Hp)
	slots[i] = { button = btn, stroke = stroke, num = num, icon = icon, badge = badge, hpBg = hpBg, hpFill = hpFill, uid = nil }
end

local function refreshSlot(i: number, occupant)
	local rec = slots[i]
	local s = Store.state
	local locked = i > s.towerSlots
	local selected = false
	if selection then
		if selection.kind == "locked" then
			selected = selection.slot == i
		elseif occupant then
			selected = selection.uid == occupant.uid
		end
	end
	if locked then
		Theme.setButtonColor(rec.button, "grey")
		rec.icon.Text = Theme.Icons.Lock
		rec.icon.TextTransparency = 0.2
		rec.badge.Text = ""
		rec.hpBg.Visible = false
		rec.stroke.Color = C.Stroke
		rec.stroke.Transparency = 0
	elseif occupant then
		local injured = (occupant.injuredWaves or 0) > 0
		Theme.setButtonColor(rec.button, injured and "grey" or "dark")
		rec.icon.Text = familyIcon(occupant.id)
		rec.icon.TextTransparency = injured and 0.5 or 0
		rec.badge.Text = rarityLetter(occupant.rarity)
		rec.badge.TextColor3 = Store.rarityColor(occupant.rarity)
		rec.hpBg.Visible = true
		setHp(rec.hpFill, occupant)
		rec.stroke.Color = Store.rarityColor(occupant.rarity)
		rec.stroke.Transparency = 0
	else
		Theme.setButtonColor(rec.button, "dark")
		rec.icon.Text = "+"
		rec.icon.TextTransparency = 0.3
		rec.badge.Text = ""
		rec.hpBg.Visible = false
		rec.stroke.Color = C.TextDim
		rec.stroke.Transparency = 0.5
	end
	if selected then
		rec.stroke.Color = Color3.new(1, 1, 1)
		rec.stroke.Transparency = 0
	end
	Theme.setStrokeThickness(rec.stroke, selected and 6 or 3)
	local newUid = occupant and occupant.uid or nil
	if newUid and newUid ~= rec.uid then
		Theme.punch(rec.button, 1.2, 0.4) -- pet just landed here
	end
	rec.uid = newUid
end

----------------------------------------------------------------------
-- inventory rows
----------------------------------------------------------------------
local function buildRow(c)
	local uid = c.uid
	local btn = Theme.button({
		Name = "Row_" .. tostring(uid),
		Color = "dark",
		Corner = 0.2,
		onClick = function()
			if selection and selection.kind == "creature" and selection.uid == uid then
				selection = nil
			else
				selection = { kind = "creature", uid = uid }
			end
			refresh()
		end,
		Parent = invList,
	})
	local pad = btn:FindFirstChildOfClass("UIPadding")
	if pad then
		pad:Destroy()
	end
	local icon = Theme.label({
		Name = "Icon",
		Size = UDim2.fromScale(0.16, 0.8),
		Position = UDim2.fromScale(0.02, 0.1),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = btn,
	})
	local name = Theme.label({
		Name = "Name",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.5, 0.42),
		Position = UDim2.fromScale(0.2, 0.08),
		MaxTextSize = 28,
		Parent = btn,
	})
	local info = Theme.label({
		Name = "Info",
		RichText = true,
		Font = Theme.Fonts.Body,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.5, 0.3),
		Position = UDim2.fromScale(0.2, 0.56),
		MaxTextSize = 20,
		Parent = btn,
	})
	local hpBg, hpFill = Theme.bar({
		Name = "Hp",
		Size = UDim2.fromScale(0.25, 0.16),
		Position = UDim2.fromScale(0.72, 0.2),
		Parent = btn,
	}, C.Hp)
	local dmg = Theme.label({
		Name = "Dmg",
		Font = Theme.Fonts.Body,
		Size = UDim2.fromScale(0.25, 0.3),
		Position = UDim2.fromScale(0.72, 0.5),
		MaxTextSize = 20,
		Parent = btn,
	})
	local rec = {
		button = btn,
		stroke = btn:FindFirstChildOfClass("UIStroke"),
		icon = icon,
		name = name,
		info = info,
		hpBg = hpBg,
		hpFill = hpFill,
		dmg = dmg,
	}
	rows[uid] = rec
	return rec
end

local function refreshRow(rec, c, order: number)
	local injured = (c.injuredWaves or 0) > 0
	local color = Store.rarityColor(c.rarity)
	rec.button.LayoutOrder = order
	rec.icon.Text = familyIcon(c.id)
	rec.icon.TextTransparency = injured and 0.5 or 0
	rec.name.Text = Store.creatureName(c.id)
	rec.name.TextColor3 = injured and C.Grey or color
	if injured then
		rec.info.Text = HealControls.statusText(c, workspace:GetServerTimeNow())
	else
		rec.info.Text = string.format('<font color="%s">%s</font>', Theme.toHex(color), Theme.escape(c.rarity or "Common"))
	end
	setHp(rec.hpFill, c)
	rec.dmg.Text = string.format("%s %s", Theme.Icons.Sword, Theme.formatNumber(tonumber(c.damage) or 0))
	Theme.setButtonColor(rec.button, injured and "grey" or "dark")
	local selected = selection and selection.kind == "creature" and selection.uid == c.uid
	rec.stroke.Color = selected and Color3.new(1, 1, 1) or color
	Theme.setStrokeThickness(rec.stroke, selected and 5 or 3)
end

----------------------------------------------------------------------
-- detail bar
----------------------------------------------------------------------
local function setDetailButtons(primaryText: string?, primaryColor: string?, secondaryText: string?)
	detail.primary.Visible = primaryText ~= nil
	if primaryText then
		detail.primaryCaption.Text = primaryText
		Theme.setButtonColor(detail.primary, primaryColor or "green")
	end
	detail.secondary.Visible = secondaryText ~= nil
	if secondaryText then
		detail.secondaryCaption.Text = secondaryText
	end
end

-- Injured pet selected: heal controls replace the right-hand buttons, the text column narrows.
local function setDetailHeal(c)
	local on = c ~= nil
	detail.heal:update(c, workspace:GetServerTimeNow())
	local w = on and 0.49 or 0.6
	detail.name.Size = UDim2.fromScale(w, 0.42)
	detail.stats.Size = UDim2.fromScale(w, 0.36)
end

local function refreshDetail()
	detail.action = nil
	if selection and selection.kind == "locked" then
		detail.name.Text = string.format("%s Slot %d is locked", Theme.Icons.Lock, selection.slot)
		detail.name.TextColor3 = C.Text
		local up = Config.Upgrades.TowerSlots
		detail.stats.Text = string.format("Buy <b>%s</b> in the shop to unlock more tower slots.", Theme.escape(up and up.displayName or "Tower Expansion"))
		setDetailButtons("Buy " .. (up and up.displayName or "Tower Expansion"), "yellow", nil)
		detail.action = "shop"
		setDetailHeal(nil)
		return
	end
	local c = selection and findCreature(selection.uid)
	if not c then
		selection = nil
		detail.name.Text = "Pick a pet"
		detail.name.TextColor3 = C.Text
		detail.stats.Text = "Tap a pet on the right, then tap an empty tower slot."
		setDetailButtons(nil, nil, nil)
		setDetailHeal(nil)
		return
	end
	local def = Config.Creatures[c.id]
	local color = Store.rarityColor(c.rarity)
	detail.name.Text = string.format("%s %s", string.upper(c.rarity or ""), string.upper(Store.creatureName(c.id)))
	detail.name.TextColor3 = color
	local injured = (c.injuredWaves or 0) > 0
	local where
	if injured then
		where = HealControls.statusText(c, workspace:GetServerTimeNow())
	elseif c.slot then
		where = string.format("On tower slot %d", c.slot)
	else
		where = "In inventory"
	end
	detail.stats.Text = string.format(
		"%s %d/%d   %s %s   %s %s   %s   ·   %s",
		Theme.Icons.Heart,
		math.floor((tonumber(c.hp) or 0) + 0.5),
		math.floor((tonumber(c.maxHp) or 0) + 0.5),
		Theme.Icons.Sword,
		Theme.formatNumber(tonumber(c.damage) or 0),
		Theme.Icons.Range,
		def and tostring(def.range) or "?",
		def and def.attack or "",
		where
	)
	setDetailHeal(injured and c or nil)
	if c.slot then
		setDetailButtons(nil, nil, "Remove")
		detail.action = "remove"
	elseif injured then
		setDetailButtons(nil, nil, nil)
	else
		setDetailButtons("Place on Tower", "green", nil)
		detail.action = "place"
	end
end

local function onPrimary()
	if detail.action == "shop" then
		Modal.open("Shop", { tab = "Upgrades", focus = "TowerSlots" })
	elseif detail.action == "place" then
		local c = selection and findCreature(selection.uid)
		if not c then
			return
		end
		local free = Store.firstFreeSlot()
		if free then
			Net.fire("PlaceCreature", c.uid, free)
			Theme.punch(slots[free].button, 1.15, 0.35)
		else
			Toasts.notify("warning", "Tower is full! Remove a pet or buy a Tower Expansion.")
			Theme.sfx("error")
		end
	end
end

local function onSecondary()
	if detail.action == "remove" then
		local c = selection and findCreature(selection.uid)
		if c and c.slot then
			Net.fire("RemoveCreature", c.slot)
		end
	end
end

----------------------------------------------------------------------
-- refresh
----------------------------------------------------------------------
refresh = function()
	if not panel then
		return
	end
	local s = Store.state
	local map = Store.slotMap()
	local placed = 0
	for i = 1, MAX_SLOTS do
		if map[i] then
			placed += 1
		end
		refreshSlot(i, map[i])
	end
	towerTitle.Text = string.format("TOWER (%d/%d)", placed, math.min(s.towerSlots, MAX_SLOTS))

	local inv = Store.inventory()
	local seen = {}
	for order, c in inv do
		seen[c.uid] = true
		local rec = rows[c.uid] or buildRow(c)
		refreshRow(rec, c, order)
	end
	for uid, rec in rows do
		if not seen[uid] then
			rec.button:Destroy()
			rows[uid] = nil
		end
	end
	local cap = Config.MaxCreatures
	if cap then
		invTitle.Text = string.format("INVENTORY (%d)  ·  %d/%d", #inv, Store.creatureCount(), cap)
	else
		invTitle.Text = string.format("INVENTORY (%d)", #inv)
	end
	emptyState.Visible = Store.creatureCount() == 0
	if emptyState.Visible then
		emptyState.Text = "Steal an egg and hatch it to get your first pet! " .. Theme.Icons.Egg
	elseif #inv == 0 then
		emptyState.Visible = true
		emptyState.Text = "All your pets are on the tower. Nice!"
	end
	refreshDetail()
end

local function relayoutSlots()
	local abs = slotGrid.AbsoluteSize
	if abs.X <= 0 then
		return
	end
	local cols = 4
	local rowsN = math.ceil(MAX_SLOTS / cols)
	local pad = math.max(6, abs.X * 0.03)
	local cell = math.floor(math.min((abs.X - pad * (cols - 1)) / cols, (abs.Y - pad * (rowsN - 1)) / rowsN))
	slotLayout.CellSize = UDim2.fromOffset(cell, cell)
	slotLayout.CellPadding = UDim2.fromOffset(pad, pad)
end

local function relayoutRows()
	local w = invList.AbsoluteSize.X - 16
	if w <= 0 then
		return
	end
	local h = math.max(46, math.floor(w / 4.6))
	for _, rec in rows do
		rec.button.Size = UDim2.new(1, -4, 0, h)
	end
	invLayout.Padding = UDim.new(0, math.max(6, h * 0.12))
end

function PetsPanel.init()
	panel, body = Modal.createPanel({
		name = "Pets",
		title = Theme.Icons.Pets .. " MY PETS",
		aspect = 1.6,
		pcSize = UDim2.fromScale(0.66, 0.72),
		compactSize = UDim2.fromScale(0.94, 0.85),
	})

	-- left: tower
	towerTitle = Theme.label({
		Name = "TowerTitle",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.44, 0.08),
		Position = UDim2.fromScale(0, 0.02),
		MaxTextSize = 30,
		Parent = body,
	})
	slotGrid = Theme.create("Frame", {
		Name = "Slots",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0, 0.12),
		Size = UDim2.fromScale(0.44, 0.6),
		Parent = body,
	})
	slotLayout = Theme.create("UIGridLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Parent = slotGrid,
	})
	for i = 1, MAX_SLOTS do
		buildSlot(i)
	end
	slotGrid:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayoutSlots)

	-- divider
	Theme.create("Frame", {
		Name = "Divider",
		BackgroundColor3 = C.Stroke,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.465, 0.02),
		Size = UDim2.new(0, 3, 0.7, 0),
		Parent = body,
	})

	-- right: inventory
	invTitle = Theme.label({
		Name = "InvTitle",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.4, 0.08),
		Position = UDim2.fromScale(0.49, 0.02),
		MaxTextSize = 30,
		Parent = body,
	})
	invList = Theme.create("ScrollingFrame", {
		Name = "Inventory",
		BackgroundColor3 = C.PanelDark,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0.49, 0.12),
		Size = UDim2.fromScale(0.51, 0.6),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.TextDim,
		Selectable = false,
		Parent = body,
	})
	Theme.corner(invList, 0.04)
	Theme.create("UIPadding", {
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 12),
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		Parent = invList,
	})
	invLayout = Theme.create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = invList,
	})
	invList:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayoutRows)
	invList.ChildAdded:Connect(function()
		task.defer(relayoutRows)
	end)
	emptyState = Theme.label({
		Name = "Empty",
		Font = Theme.Fonts.Display,
		TextColor3 = C.TextDim,
		Position = UDim2.fromScale(0.52, 0.25),
		Size = UDim2.fromScale(0.45, 0.3),
		MaxTextSize = 30,
		Visible = false,
		ZIndex = 3,
		Parent = body,
	})

	-- bottom: detail bar
	local bar = Theme.create("Frame", {
		Name = "Detail",
		BackgroundColor3 = C.PanelDark,
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.76),
		Size = UDim2.fromScale(1, 0.23),
		Parent = body,
	})
	Theme.corner(bar, 0.15)
	Theme.stroke(bar, 3, C.Stroke)
	detail.name = Theme.label({
		Name = "Name",
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 0.42),
		Position = UDim2.fromScale(0.03, 0.08),
		MaxTextSize = 34,
		Parent = bar,
	})
	detail.stats = Theme.label({
		Name = "Stats",
		RichText = true,
		Font = Theme.Fonts.Body,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.fromScale(0.6, 0.36),
		Position = UDim2.fromScale(0.03, 0.54),
		MaxTextSize = 22,
		Parent = bar,
	})
	detail.primary, detail.primaryCaption = Theme.labelButton({
		Name = "Primary",
		Text = "Place on Tower",
		Color = "green",
		Size = UDim2.fromScale(0.33, 0.5),
		Position = UDim2.fromScale(0.65, 0.08),
		MaxTextSize = 28,
		onClick = onPrimary,
		Parent = bar,
	})
	detail.secondary, detail.secondaryCaption = Theme.labelButton({
		Name = "Secondary",
		Text = "Remove",
		Color = "red",
		Size = UDim2.fromScale(0.33, 0.5),
		Position = UDim2.fromScale(0.65, 0.08),
		MaxTextSize = 28,
		onClick = onSecondary,
		Parent = bar,
	})

	detail.heal = HealControls.new({
		Name = "Heal",
		Position = UDim2.fromScale(0.53, 0.1),
		Size = UDim2.fromScale(0.45, 0.84),
		MaxTextSize = 24,
		Parent = bar,
	})

	Store.changed:Connect(refresh)
	refresh()

	Modal.register("Pets", {
		panel = panel,
		onOpen = function(args)
			if type(args) == "table" and args.selectUid then
				selection = { kind = "creature", uid = args.selectUid }
			elseif type(args) == "table" and args.selectId then
				-- newest unplaced pet of this content id (uids are server strings; pick any match)
				for _, c in Store.inventory() do
					if c.id == args.selectId and (c.injuredWaves or 0) <= 0 then
						selection = { kind = "creature", uid = c.uid }
						break
					end
				end
			end
			refresh()
			task.defer(function()
				relayoutSlots()
				relayoutRows()
			end)
		end,
		onClose = function()
			if selection and selection.kind == "locked" then
				selection = nil
			end
		end,
		defaultSelection = function()
			local first = Store.inventory()[1]
			if first and rows[first.uid] then
				return rows[first.uid].button
			end
			return slots[1].button
		end,
	})
end

-- Live heal countdowns (called by UIMain's 0.2 s ticker; no work while closed).
function PetsPanel.tick(now: number)
	if not panel or Modal.current ~= "Pets" then
		return
	end
	for uid, rec in rows do
		local c = findCreature(uid)
		if c and Store.healEndsAt(c) then
			local text = HealControls.statusText(c, now)
			if rec.info.Text ~= text then
				rec.info.Text = text
			end
		end
	end
	if detail.heal and detail.heal.uid then
		local c = findCreature(detail.heal.uid)
		detail.heal:update(c, now)
		if c and Store.healEndsAt(c) then
			refreshDetail()
		end
	end
end

return PetsPanel
