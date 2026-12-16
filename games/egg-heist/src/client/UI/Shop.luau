-- Shop: modal with Upgrades / Cosmetics tabs. All names, prices and levels come from Config.
-- Sends PurchaseRequest(itemId) and EquipCosmetic(type, id | "").
-- Opened by: ShopOpen remote, HUD Shop button, B key. Closed by X, Escape/ButtonB, backdrop.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Modal = require(script.Parent.Modal)
local Toasts = require(script.Parent.Toasts)
local Net = require(script.Parent.Net)

local Shop = {}

local C = Theme.Colors
local COSMETIC_TYPE_ORDER = { Trail = 1, Hat = 2, BaseColor = 3 } -- contract types; unknown types sort last

local panel, body
local tabs = {} -- name -> { button, page }
local currentTab = "Upgrades"
local coinLabel
local upgradeCards = {} -- key -> record
local cosmeticCards = {} -- id -> record

----------------------------------------------------------------------
-- value formatting for "now -> next" (presentation only; numbers from Config)
----------------------------------------------------------------------
local function pct(v: number): string
	local p = math.floor((1 - v) * 100 + 0.5)
	if p == 0 then
		return "0%"
	end
	return string.format("-%d%%", p)
end

local FORMAT = {
	WalkSpeed = function(v)
		return tostring(v), "speed"
	end,
	Defense = function(v)
		return pct(v), "damage taken"
	end,
	Damage = function(v)
		return string.format("x%g", v), "damage"
	end,
	TowerSlots = function(v)
		return tostring(v), "slots"
	end,
	HatchSpeed = function(v)
		return pct(v), "hatch time"
	end,
}

local function baseValue(key: string): number
	if key == "WalkSpeed" then
		return Config.Player.BaseWalkSpeed
	elseif key == "TowerSlots" then
		return Config.TowerSlots.Start
	end
	return 1
end

local function formatValue(key: string, v: number): (string, string)
	local f = FORMAT[key]
	if f then
		return f(v)
	end
	return tostring(v), ""
end

----------------------------------------------------------------------
-- card chrome
----------------------------------------------------------------------
local function cardFrame(name: string, order: number, parent: Instance)
	local card = Theme.create("Frame", {
		Name = name,
		LayoutOrder = order,
		BackgroundColor3 = C.PanelLight,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Theme.corner(card, 0.1)
	local stroke = Theme.stroke(card, 3, C.Stroke)
	Theme.gradient(card, Color3.new(1, 1, 1), Color3.fromRGB(170, 175, 205), 90)
	Theme.getScale(card)
	return card, stroke
end

local function priceText(cost: number, affordable: boolean, suffix: string): string
	local color = affordable and "#FFFFFF" or Theme.toHex(C.PriceBad)
	return string.format('<font color="%s">%s %s</font>  %s', color, Theme.Icons.Coin, Theme.formatNumber(cost), suffix)
end

local function needMore(cost: number, card: GuiObject)
	local missing = cost - Store.state.coins
	Toasts.notify("warning", string.format("Need %s more coins!", Theme.formatNumber(missing)))
	Theme.shake(card)
	Theme.sfx("error")
end

----------------------------------------------------------------------
-- upgrades
----------------------------------------------------------------------
local function buildUpgradeCard(key: string, def, order: number, parent: Instance)
	local card, stroke = cardFrame(key, order, parent)
	local levels = def.levels or {}
	Theme.label({
		Name = "Icon",
		Text = Theme.icon(key, Theme.Icons.Upgrade),
		Size = UDim2.fromScale(0.5, 0.2),
		Position = UDim2.fromScale(0.25, 0.04),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = card,
	})
	Theme.label({
		Name = "Name",
		Text = string.upper(def.displayName or key),
		Size = UDim2.fromScale(0.92, 0.1),
		Position = UDim2.fromScale(0.04, 0.25),
		MaxTextSize = 30,
		Parent = card,
	})
	Theme.label({
		Name = "Desc",
		Text = def.description or "",
		Font = Theme.Fonts.Body,
		TextColor3 = C.TextDim,
		Size = UDim2.fromScale(0.9, 0.12),
		Position = UDim2.fromScale(0.05, 0.36),
		MaxTextSize = 20,
		StrokeThickness = 1,
		Parent = card,
	})
	local pipRow = Theme.create("Frame", {
		Name = "Pips",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0.8, 0.06),
		Position = UDim2.fromScale(0.1, 0.51),
		Parent = card,
	})
	Theme.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0.03, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = pipRow,
	})
	local pips = {}
	for i = 1, #levels do
		local pip = Theme.create("Frame", {
			Name = "Pip" .. i,
			LayoutOrder = i,
			Size = UDim2.fromScale(1, 1),
			SizeConstraint = Enum.SizeConstraint.RelativeYY,
			BackgroundColor3 = C.PanelDark,
			Parent = pipRow,
		})
		Theme.corner(pip, 0.5)
		Theme.stroke(pip, 2, C.Stroke)
		pips[i] = pip
	end
	local levelLabel = Theme.label({
		Name = "Level",
		Font = Theme.Fonts.Body,
		Size = UDim2.fromScale(0.8, 0.07),
		Position = UDim2.fromScale(0.1, 0.585),
		MaxTextSize = 20,
		Parent = card,
	})
	local valueLabel = Theme.label({
		Name = "Value",
		RichText = true,
		TextColor3 = Color3.fromRGB(130, 255, 130),
		Size = UDim2.fromScale(0.9, 0.1),
		Position = UDim2.fromScale(0.05, 0.665),
		MaxTextSize = 26,
		Parent = card,
	})
	local rec = { card = card, stroke = stroke, pips = pips, levelLabel = levelLabel, valueLabel = valueLabel, lastLevel = nil }
	local buy, caption = Theme.labelButton({
		Name = "Buy",
		Color = "green",
		RichText = true,
		Size = UDim2.fromScale(0.84, 0.15),
		Position = UDim2.fromScale(0.08, 0.8),
		MaxTextSize = 28,
		onClick = function()
			local lv = Store.upgradeLevel(key)
			local nextLv = levels[lv + 1]
			if not nextLv then
				return
			end
			if Store.state.coins < nextLv.cost then
				needMore(nextLv.cost, card)
				return
			end
			Net.fire("PurchaseRequest", key)
		end,
		Parent = card,
	})
	rec.buy = buy
	rec.caption = caption
	return rec
end

local function refreshUpgrade(key: string, def, rec)
	local levels = def.levels or {}
	local lv = Store.upgradeLevel(key)
	local max = #levels
	for i, pip in rec.pips do
		pip.BackgroundColor3 = i <= lv and C.Gold or C.PanelDark
	end
	rec.levelLabel.Text = string.format("Lv %d/%d", lv, max)
	local nowV = lv > 0 and levels[lv] and levels[lv].value or baseValue(key)
	local nextLv = levels[lv + 1]
	if nextLv then
		local a, unit = formatValue(key, nowV)
		local b = formatValue(key, nextLv.value)
		rec.valueLabel.Text = string.format('%s → <b>%s</b> <font color="#DDE3FF">%s</font>', a, b, unit)
		local affordable = Store.state.coins >= nextLv.cost
		Theme.setButtonColor(rec.buy, affordable and "green" or "grey")
		rec.caption.Text = priceText(nextLv.cost, affordable, "BUY")
		rec.buy.Selectable = true
	else
		local a, unit = formatValue(key, nowV)
		rec.valueLabel.Text = string.format("<b>%s</b> %s", a, unit)
		Theme.setButtonColor(rec.buy, "yellow")
		rec.caption.Text = "MAX ✔"
	end
	if rec.lastLevel and lv > rec.lastLevel then
		Theme.punch(rec.card, 1.12, 0.45)
		Theme.sfx("purchase")
	end
	rec.lastLevel = lv
end

----------------------------------------------------------------------
-- cosmetics
----------------------------------------------------------------------
local function buildCosmeticCard(id: string, def, order: number, parent: Instance)
	local card, stroke = cardFrame(id, order, parent)
	local swatch = Theme.create("Frame", {
		Name = "Swatch",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.05),
		Size = UDim2.fromScale(0.27, 0.27),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundColor3 = def.color or C.Grey,
		Parent = card,
	})
	Theme.corner(swatch, 0.5)
	Theme.stroke(swatch, 3, C.Stroke)
	Theme.label({
		Name = "Icon",
		Text = Theme.icon(def.type, "🎁"),
		Size = UDim2.fromScale(0.7, 0.7),
		Position = UDim2.fromScale(0.15, 0.15),
		MaxTextSize = 100,
		StrokeThickness = 0,
		Parent = swatch,
	})
	Theme.label({
		Name = "Name",
		Text = string.upper(def.displayName or id),
		Size = UDim2.fromScale(0.92, 0.11),
		Position = UDim2.fromScale(0.04, 0.35),
		MaxTextSize = 28,
		Parent = card,
	})
	Theme.label({
		Name = "Type",
		Text = def.type == "BaseColor" and "Base colour" or (def.type or ""),
		Font = Theme.Fonts.Body,
		TextColor3 = C.TextDim,
		Size = UDim2.fromScale(0.9, 0.08),
		Position = UDim2.fromScale(0.05, 0.47),
		MaxTextSize = 20,
		StrokeThickness = 1,
		Parent = card,
	})
	local status = Theme.label({
		Name = "Status",
		RichText = true,
		Size = UDim2.fromScale(0.9, 0.09),
		Position = UDim2.fromScale(0.05, 0.57),
		MaxTextSize = 24,
		Parent = card,
	})
	local rec = { card = card, stroke = stroke, status = status, wasOwned = nil }
	local main, caption = Theme.labelButton({
		Name = "Main",
		Color = "green",
		RichText = true,
		Size = UDim2.fromScale(0.84, 0.14),
		Position = UDim2.fromScale(0.08, 0.68),
		MaxTextSize = 28,
		onClick = function()
			local s = Store.state
			local cost = def.cost or 0
			if s.ownedCosmetics[id] then
				if s.equipped[def.type] ~= id then
					Net.fire("EquipCosmetic", def.type, id)
				end
			elseif s.coins < cost then
				needMore(cost, card)
			else
				Net.fire("PurchaseRequest", id)
			end
		end,
		Parent = card,
	})
	local unequip = Theme.labelButton({
		Name = "Unequip",
		Text = "Unequip",
		Color = "red",
		Size = UDim2.fromScale(0.6, 0.1),
		Position = UDim2.fromScale(0.2, 0.86),
		MaxTextSize = 20,
		Visible = false,
		onClick = function()
			Net.fire("EquipCosmetic", def.type, "")
		end,
		Parent = card,
	})
	rec.main = main
	rec.caption = caption
	rec.unequip = unequip
	return rec
end

local function refreshCosmetic(id: string, def, rec)
	local s = Store.state
	local owned = s.ownedCosmetics[id] == true
	local equipped = owned and s.equipped[def.type] == id
	local cost = def.cost or 0
	if equipped then
		Theme.setButtonColor(rec.main, "green")
		rec.caption.Text = "EQUIPPED ✔"
		rec.status.Text = '<font color="#7CFF7C">Wearing it!</font>'
		rec.stroke.Color = C.Green
	elseif owned then
		Theme.setButtonColor(rec.main, "blue")
		rec.caption.Text = "EQUIP"
		rec.status.Text = "Owned"
		rec.stroke.Color = C.Stroke
	else
		local affordable = s.coins >= cost
		Theme.setButtonColor(rec.main, affordable and "green" or "grey")
		rec.caption.Text = affordable and "BUY" or "LOCKED"
		rec.status.Text = priceText(cost, affordable, "")
		rec.stroke.Color = C.Stroke
	end
	rec.unequip.Visible = equipped
	if rec.wasOwned == false and owned then
		Theme.punch(rec.card, 1.12, 0.45)
		Theme.sfx("purchase")
	end
	rec.wasOwned = owned
end

----------------------------------------------------------------------
-- pages, tabs, layout
----------------------------------------------------------------------
local function makePage(name: string)
	local page = Theme.create("ScrollingFrame", {
		Name = name,
		BackgroundColor3 = C.PanelDark,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Position = UDim2.fromScale(0, 0.15),
		Size = UDim2.fromScale(1, 0.85),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = C.TextDim,
		Selectable = false,
		Visible = false,
		Parent = body,
	})
	Theme.corner(page, 0.03)
	Theme.create("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 18),
		PaddingTop = UDim.new(0, 12),
		PaddingBottom = UDim.new(0, 12),
		Parent = page,
	})
	local grid = Theme.create("UIGridLayout", {
		Name = "Grid",
		SortOrder = Enum.SortOrder.LayoutOrder,
		CellPadding = UDim2.fromOffset(10, 12),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = page,
	})
	local function relayoutGrid()
		local w = page.AbsoluteSize.X - 28
		if w <= 0 then
			return
		end
		local cols = Theme.layout.compact and 2 or 3
		if w < 260 then
			cols = 1
		end
		local cell = math.floor((w - 10 * (cols - 1)) / cols)
		grid.CellSize = UDim2.fromOffset(cell, math.floor(cell * 1.3))
	end
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayoutGrid)
	Theme.layoutChanged:Connect(relayoutGrid)
	relayoutGrid()
	return page
end

local function selectTab(name: string)
	currentTab = name
	for n, t in tabs do
		local on = n == name
		t.page.Visible = on
		Theme.setButtonColor(t.button, on and "blue" or "dark")
		Theme.setStrokeThickness(t.button:FindFirstChildOfClass("UIStroke"), on and 4 or 2)
	end
end

local function refresh()
	if not panel then
		return
	end
	coinLabel.Text = string.format("%s %s", Theme.Icons.Coin, Theme.formatNumber(Store.state.coins))
	for key, rec in upgradeCards do
		refreshUpgrade(key, Config.Upgrades[key], rec)
	end
	for id, rec in cosmeticCards do
		refreshCosmetic(id, Config.Cosmetics[id], rec)
	end
end

local function focusCard(card: GuiObject?)
	if not card then
		return
	end
	task.defer(function()
		local page = card.Parent :: ScrollingFrame
		if not page or not page:IsA("ScrollingFrame") then
			return
		end
		local y = card.AbsolutePosition.Y - page.AbsolutePosition.Y + page.CanvasPosition.Y - 12
		page.CanvasPosition = Vector2.new(0, math.max(0, y))
		Theme.punch(card, 1.1, 0.5)
	end)
end

function Shop.init()
	panel, body = Modal.createPanel({
		name = "Shop",
		title = Theme.Icons.Shop .. " SHOP",
		aspect = 1.6,
		pcSize = UDim2.fromScale(0.6, 0.66),
		compactSize = UDim2.fromScale(0.92, 0.8),
	})

	-- header: tabs (left) + coin balance (right)
	local tabNames = { "Upgrades", "Cosmetics" }
	for i, name in tabNames do
		local btn = Theme.labelButton({
			Name = name .. "Tab",
			Text = string.upper(name),
			Color = "dark",
			Size = UDim2.fromScale(0.24, 0.11),
			Position = UDim2.fromScale((i - 1) * 0.26, 0.01),
			MaxTextSize = 30,
			onClick = function()
				selectTab(name)
			end,
			Parent = body,
		})
		tabs[name] = { button = btn, page = makePage(name .. "Page") }
	end
	local coinBox = Theme.create("Frame", {
		Name = "Balance",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(0.93, 0.015),
		Size = UDim2.fromScale(0.26, 0.1),
		BackgroundColor3 = C.PanelDark,
		Parent = body,
	})
	Theme.corner(coinBox, 0.5)
	Theme.stroke(coinBox, 3, C.Stroke)
	coinLabel = Theme.label({
		Size = UDim2.fromScale(0.9, 0.8),
		Position = UDim2.fromScale(0.05, 0.1),
		TextColor3 = C.Coin,
		MaxTextSize = 30,
		Parent = coinBox,
	})

	-- upgrade cards, ordered by first-level cost then key (deterministic)
	local keys = {}
	for key in Config.Upgrades do
		table.insert(keys, key)
	end
	table.sort(keys, function(a, b)
		local la, lb = Config.Upgrades[a].levels[1], Config.Upgrades[b].levels[1]
		local ca, cb = la and la.cost or 0, lb and lb.cost or 0
		if ca ~= cb then
			return ca < cb
		end
		return a < b
	end)
	for i, key in keys do
		upgradeCards[key] = buildUpgradeCard(key, Config.Upgrades[key], i, tabs.Upgrades.page)
	end

	-- cosmetics grouped by type, then by cost
	local ids = {}
	for id in Config.Cosmetics do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local da, db = Config.Cosmetics[a], Config.Cosmetics[b]
		local ta, tb = COSMETIC_TYPE_ORDER[da.type] or 99, COSMETIC_TYPE_ORDER[db.type] or 99
		if ta ~= tb then
			return ta < tb
		end
		if (da.cost or 0) ~= (db.cost or 0) then
			return (da.cost or 0) < (db.cost or 0)
		end
		return a < b
	end)
	for i, id in ids do
		cosmeticCards[id] = buildCosmeticCard(id, Config.Cosmetics[id], i, tabs.Cosmetics.page)
	end

	selectTab("Upgrades")
	Store.changed:Connect(refresh)
	refresh()

	Modal.register("Shop", {
		panel = panel,
		onOpen = function(args)
			refresh()
			if type(args) == "table" then
				if args.tab and tabs[args.tab] then
					selectTab(args.tab)
				end
				if args.focus then
					local rec = upgradeCards[args.focus] or cosmeticCards[args.focus]
					focusCard(rec and rec.card)
				end
			end
		end,
		defaultSelection = function()
			return tabs[currentTab].button
		end,
	})
end

return Shop
