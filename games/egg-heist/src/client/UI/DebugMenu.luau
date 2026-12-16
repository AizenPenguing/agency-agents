-- DebugMenu: playtest-only dev panel, rendered GENERICALLY from the DebugState remote:
--   DebugState(payload) S->C, payload = {
--     authorized: boolean,
--     values:  { { path, label, group, value, min, max, step } },   -- number (or boolean) tunables
--     actions: { { id, label, group, args?, confirm? } },   godMode: boolean,
--   }
-- Sends DebugAction(actionId, argsTable); values send DebugAction("SetValue", { path = ..., value = ... }).
-- Nothing at all is created unless authorized == true. Toggle: HUD-less "🛠 DEBUG" chip (top-right)
-- or Config.Debug.ToggleKey (F2). The server re-checks authorization on every call.
--
-- Arg specs (action.args) may be an array of names / tables, or a { name = type | spec } map.
-- Server ArgSpec: { name, type = "number"|"enum"|"string", default?, min?, max?, integer?, options?, optional? }
-- (also accepted: "boolean", presets = { numbers }). enum + options -> cycling button. Without a type the kind is guessed
-- from the name: *rarity* -> Config.Rarities, *monster* -> Config.Monsters keys, *zone* -> 0..#Config.Zones,
-- *creature*/*pet* (not *uid*) -> Config.Creatures keys, *egg* -> Config.Eggs keys, else a number box.
-- "amount" on a coin action gets +100 / +1000 / +10000 preset buttons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Net = require(script.Parent.Net)

local DebugMenu = {}

local player = Players.LocalPlayer
local TOGGLE_ACTION = "EggHeist_ToggleDebug"
local FONT = Enum.Font.Code

local D = {
	bg = Color3.fromRGB(14, 15, 20),
	bg2 = Color3.fromRGB(24, 26, 34),
	btn = Color3.fromRGB(42, 45, 58),
	btnHot = Color3.fromRGB(60, 64, 82),
	accent = Color3.fromRGB(0, 255, 140),
	text = Color3.fromRGB(220, 225, 235),
	dim = Color3.fromRGB(130, 136, 150),
	changed = Color3.fromRGB(255, 180, 60),
	danger = Color3.fromRGB(200, 50, 50),
	ok = Color3.fromRGB(40, 150, 80),
	bad = Color3.fromRGB(255, 80, 80),
}

local DANGEROUS = { ResetMyData = true, ResetValues = true }

local authorized = false
local gui: ScreenGui? = nil
local isOpen = false
local panel, toggleBtn, listFrame, searchBox, readout, grip
local values = {} -- array (server order)
local actions = {}
local initial = {} -- path -> first value received
local valueRows = {} -- path -> record
local groups = {} -- name -> { header, container, rows = { record } }
local collapsed = {} -- group name -> bool
local signature = ""
local godMode = false
local query = ""
local geom = { x = 0, y = 0, w = 0, h = 0, placed = false }
local fps, frames, fpsClock = 0, 0, os.clock()
local fpsConn = nil
local conns = {} -- global connections made by build(); dropped on teardown

----------------------------------------------------------------------
-- tiny widgets (deliberately NOT the chunky game style: this must look like a dev tool)
----------------------------------------------------------------------
local function rowH(): number
	return Theme.layout.compact and 36 or 28
end

local function textSize(): number
	return Theme.layout.compact and 16 or 14
end

local function mkLabel(props)
	props.BackgroundTransparency = 1
	props.Font = FONT
	props.TextSize = props.TextSize or textSize()
	props.TextColor3 = props.TextColor3 or D.text
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextTruncate = Enum.TextTruncate.AtEnd
	return Theme.create("TextLabel", props)
end

local function mkButton(props, onClick: (TextButton) -> ())
	props.BackgroundColor3 = props.BackgroundColor3 or D.btn
	props.BorderSizePixel = 0
	props.AutoButtonColor = true
	props.Font = FONT
	props.TextSize = props.TextSize or textSize()
	props.TextColor3 = props.TextColor3 or D.text
	props.Selectable = true
	props.TextTruncate = Enum.TextTruncate.AtEnd
	local b = Theme.create("TextButton", props)
	Theme.corner(b, 0, 4)
	b.Activated:Connect(function()
		onClick(b)
	end)
	return b
end

local function mkBox(props)
	props.BackgroundColor3 = props.BackgroundColor3 or D.bg
	props.BorderSizePixel = 0
	props.Font = FONT
	props.TextSize = props.TextSize or textSize()
	props.TextColor3 = props.TextColor3 or D.text
	props.PlaceholderColor3 = D.dim
	props.ClearTextOnFocus = false
	props.Selectable = true
	local b = Theme.create("TextBox", props)
	Theme.corner(b, 0, 4)
	local s = Instance.new("UIStroke")
	s.Color = D.btnHot
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = b
	return b
end

local function flash(obj: GuiObject, color: Color3)
	local base = obj.BackgroundColor3
	obj.BackgroundColor3 = color
	Theme.tween(obj, 0.35, { BackgroundColor3 = base })
end

----------------------------------------------------------------------
-- number helpers
----------------------------------------------------------------------
local function decimalsOf(step: number?): number
	if not step then
		return 4
	end
	local s = string.format("%.6f", step):gsub("0+$", "")
	local dot = s:find("%.")
	return dot and math.min(6, #s - dot) or 0
end

local function roundTo(v: number, decimals: number): number
	local m = 10 ^ decimals
	return math.floor(v * m + 0.5) / m
end

local function fmt(v: any): string
	if type(v) == "number" then
		if v == math.floor(v) and math.abs(v) < 1e15 then
			return string.format("%d", v)
		end
		local s = string.format("%.4f", v):gsub("0+$", ""):gsub("%.$", "")
		return s
	end
	return tostring(v)
end

local function clampValue(d, v: number): number
	local lo, hi = tonumber(d.min), tonumber(d.max)
	if lo then
		v = math.max(lo, v)
	end
	if hi then
		v = math.min(hi, v)
	end
	local step = tonumber(d.step)
	if step and step == math.floor(step) and (not lo or lo == math.floor(lo)) then
		v = math.floor(v + 0.5) -- integer tunable
	else
		v = roundTo(v, math.max(decimalsOf(step), 2))
	end
	return v
end

local function sameValue(a: any, b: any): boolean
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 1e-9
	end
	return a == b
end

----------------------------------------------------------------------
-- values
----------------------------------------------------------------------
local function refreshValueRow(rec)
	local d = rec.data
	local changed = initial[d.path] ~= nil and not sameValue(initial[d.path], d.value)
	rec.label.TextColor3 = changed and D.changed or D.text
	rec.label.Text = (changed and "• " or "") .. tostring(d.label or d.path)
	rec.reset.Visible = changed
	if rec.toggle then
		rec.toggle.Text = d.value and "ON" or "OFF"
		rec.toggle.BackgroundColor3 = d.value and D.ok or D.btn
	elseif rec.box and not rec.box:IsFocused() then
		rec.box.Text = fmt(d.value)
		rec.box.TextColor3 = changed and D.changed or D.text
	end
end

local function sendValue(rec, v: any)
	rec.data.value = v
	refreshValueRow(rec)
	Net.fire("DebugAction", "SetValue", { path = rec.data.path, value = v })
end

local function buildValueRow(d, parent: Instance)
	local h = rowH()
	local row = Theme.create("Frame", {
		Name = "V_" .. tostring(d.path),
		BackgroundColor3 = D.bg2,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, h),
		Parent = parent,
	})
	local rec = { row = row, data = d, kind = "value" }
	rec.label = mkLabel({
		Name = "Label",
		Position = UDim2.fromOffset(4, 0),
		Size = UDim2.new(0.42, -4, 1, 0),
		Parent = row,
	})
	local range = (d.min or d.max) and string.format("  [%s..%s]", fmt(d.min or "-∞"), fmt(d.max or "∞")) or ""
	rec.hint = tostring(d.path) .. range
	if type(d.value) == "boolean" then
		rec.toggle = mkButton({
			Name = "Toggle",
			Position = UDim2.fromScale(0.43, 0.1),
			Size = UDim2.fromScale(0.39, 0.8),
			Parent = row,
		}, function()
			sendValue(rec, not rec.data.value)
		end)
	else
		local function stepBy(sign: number)
			local cur = tonumber(rec.data.value) or 0
			local step = tonumber(rec.data.step) or 1
			local v = roundTo(cur + sign * step, decimalsOf(step))
			sendValue(rec, clampValue(rec.data, v))
		end
		rec.minus = mkButton({
			Name = "Minus",
			Text = "−",
			Position = UDim2.fromScale(0.43, 0.1),
			Size = UDim2.fromScale(0.08, 0.8),
			Parent = row,
		}, function()
			stepBy(-1)
		end)
		rec.box = mkBox({
			Name = "Value",
			Position = UDim2.fromScale(0.52, 0.1),
			Size = UDim2.fromScale(0.21, 0.8),
			PlaceholderText = fmt(d.value),
			Parent = row,
		})
		rec.box.FocusLost:Connect(function()
			local n = tonumber(rec.box.Text)
			if n == nil then
				flash(rec.box, D.danger)
				refreshValueRow(rec)
				return
			end
			local v = clampValue(rec.data, n)
			if v ~= n then
				flash(rec.box, D.changed) -- clamped
			end
			if not sameValue(v, rec.data.value) then
				sendValue(rec, v)
			else
				refreshValueRow(rec)
			end
		end)
		rec.plus = mkButton({
			Name = "Plus",
			Text = "+",
			Position = UDim2.fromScale(0.74, 0.1),
			Size = UDim2.fromScale(0.08, 0.8),
			Parent = row,
		}, function()
			stepBy(1)
		end)
	end
	rec.reset = mkButton({
		Name = "Reset",
		Text = "↺",
		TextColor3 = D.changed,
		Position = UDim2.fromScale(0.84, 0.1),
		Size = UDim2.new(0.14, -4, 0.8, 0),
		Visible = false,
		Parent = row,
	}, function()
		local v = initial[rec.data.path]
		if v ~= nil then
			sendValue(rec, v)
		end
	end)
	-- hovering the label shows path + range in the label itself (no tooltip system needed)
	row.MouseEnter:Connect(function()
		rec.label.Text = rec.hint
		rec.label.TextColor3 = D.dim
	end)
	row.MouseLeave:Connect(function()
		refreshValueRow(rec)
	end)
	refreshValueRow(rec)
	valueRows[d.path] = rec
	return rec
end

----------------------------------------------------------------------
-- actions
----------------------------------------------------------------------
local function sortedKeys(t: any): { string }
	local keys = {}
	if type(t) == "table" then
		for k in t do
			table.insert(keys, tostring(k))
		end
	end
	table.sort(keys)
	return keys
end

local function normalizeArgs(args: any): { any }
	local out = {}
	if type(args) ~= "table" then
		return out
	end
	if #args > 0 then
		for _, a in args do
			if type(a) == "string" then
				table.insert(out, { name = a })
			elseif type(a) == "table" then
				local spec = table.clone(a)
				spec.name = spec.name or spec.id or spec.key or ("arg" .. #out + 1)
				table.insert(out, spec)
			end
		end
	else
		for _, k in sortedKeys(args) do
			local v = args[k]
			if type(v) == "string" then
				table.insert(out, { name = k, type = v })
			elseif type(v) == "table" then
				local spec = table.clone(v)
				spec.name = spec.name or k
				table.insert(out, spec)
			else
				table.insert(out, { name = k, default = v })
			end
		end
	end
	for _, spec in out do
		local name = string.lower(tostring(spec.name))
		local t = string.lower(tostring(spec.type or ""))
		local function has(word: string): boolean
			return t == word or ((t == "" or t == "enum") and name:find(word, 1, true) ~= nil)
		end
		if type(spec.options) == "table" and #spec.options > 0 then
			spec.kind = "cycle"
		elseif t == "boolean" or t == "bool" or type(spec.default) == "boolean" then
			spec.kind = "bool"
		elseif t == "string" or name:find("uid", 1, true) then
			spec.kind = "text"
		elseif has("rarity") then
			spec.kind, spec.options = "cycle", table.clone(Config.Rarities)
		elseif has("monster") then
			spec.kind, spec.options = "cycle", sortedKeys(Config.Monsters)
		elseif has("zone") then
			local opts = {}
			for i = 0, #Config.Zones do
				table.insert(opts, i)
			end
			spec.kind, spec.options = "cycle", opts
		elseif has("creature") or has("pet") then
			spec.kind, spec.options = "cycle", sortedKeys(Config.Creatures)
		elseif has("egg") then
			spec.kind, spec.options = "cycle", sortedKeys(Config.Eggs)
		elseif has("cosmetic") then
			spec.kind, spec.options = "cycle", sortedKeys(Config.Cosmetics)
		elseif has("upgrade") then
			spec.kind, spec.options = "cycle", sortedKeys(Config.Upgrades)
		else
			spec.kind = "number"
		end
		if spec.kind == "cycle" then
			spec.index = math.max(1, table.find(spec.options, spec.default) or 1)
			spec.value = spec.options[spec.index]
		elseif spec.kind == "bool" then
			spec.value = spec.default == true
		elseif spec.kind == "text" then
			spec.value = spec.default ~= nil and tostring(spec.default) or ""
		elseif spec.optional and spec.default == nil then
			spec.value = nil
		else
			spec.value = tonumber(spec.default) or tonumber(spec.min) or 0
		end
	end
	return out
end

local function isDangerous(a): boolean
	return a.danger == true or a.dangerous == true or a.confirm == true or DANGEROUS[a.id] == true
end

local function buildActionRow(a, parent: Instance)
	local h = rowH()
	local specs = normalizeArgs(a.args)
	local row = Theme.create("Frame", {
		Name = "A_" .. tostring(a.id),
		BackgroundColor3 = D.bg2,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, h),
		Parent = parent,
	})
	local rec = { row = row, data = a, kind = "action", specs = specs, armedUntil = 0 }

	-- presets (e.g. AddCoins amount +100/+1000/+10000)
	local presets, presetSpec = nil, nil
	for _, spec in specs do
		if type(spec.presets) == "table" and #spec.presets > 0 then
			presets, presetSpec = spec.presets, spec
		elseif spec.kind == "number" and string.lower(spec.name) == "amount" and string.lower(tostring(a.id)):find("coin") then
			presets, presetSpec = { 100, 1000, 10000 }, spec
		end
	end

	local argCount = #specs + (presets and #presets or 0)
	local btnW = argCount == 0 and 1 or 0.36
	local danger = isDangerous(a)
	local caption = tostring(a.label or a.id)
	local function collect(): { [string]: any }
		local t = {}
		for _, spec in specs do
			t[spec.name] = spec.value
		end
		return t
	end
	local function fire(args, btn: GuiObject)
		Net.fire("DebugAction", a.id, args)
		flash(btn, D.ok)
	end
	local main
	main = mkButton({
		Name = "Run",
		Text = (danger and "⚠ " or "▶ ") .. caption,
		TextColor3 = danger and Color3.fromRGB(255, 170, 170) or D.text,
		Position = UDim2.fromScale(0, 0.08),
		Size = UDim2.new(btnW, -4, 0.84, 0),
		Parent = row,
	}, function(btn)
		if danger and os.clock() > rec.armedUntil then
			rec.armedUntil = os.clock() + 3
			btn.Text = "Are you sure? (click again)"
			btn.BackgroundColor3 = D.danger
			task.delay(3.05, function()
				if os.clock() >= rec.armedUntil and btn.Parent then
					btn.Text = "⚠ " .. caption
					btn.BackgroundColor3 = D.btn
				end
			end)
			return
		end
		rec.armedUntil = 0
		btn.Text = (danger and "⚠ " or "▶ ") .. caption
		btn.BackgroundColor3 = D.btn
		fire(collect(), btn)
	end)
	rec.main = main

	if argCount > 0 then
		local slotW = (1 - btnW) / argCount
		local i = 0
		local function slot(): UDim2
			local pos = UDim2.fromScale(btnW + slotW * i, 0.08)
			i += 1
			return pos
		end
		for _, spec in specs do
			local size = UDim2.new(slotW, -4, 0.84, 0)
			if spec.kind == "cycle" then
				local b
				b = mkButton({
					Name = "Arg_" .. spec.name,
					Text = tostring(spec.value),
					TextColor3 = D.accent,
					Position = slot(),
					Size = size,
					Parent = row,
				}, function()
					spec.index = spec.index % #spec.options + 1
					spec.value = spec.options[spec.index]
					b.Text = tostring(spec.value)
				end)
				b.MouseButton2Click:Connect(function()
					spec.index = (spec.index - 2) % #spec.options + 1
					spec.value = spec.options[spec.index]
					b.Text = tostring(spec.value)
				end)
			elseif spec.kind == "bool" then
				local b
				b = mkButton({
					Name = "Arg_" .. spec.name,
					Text = spec.name .. ": " .. (spec.value and "on" or "off"),
					Position = slot(),
					Size = size,
					Parent = row,
				}, function()
					spec.value = not spec.value
					b.Text = spec.name .. ": " .. (spec.value and "on" or "off")
				end)
			else
				local box = mkBox({
					Name = "Arg_" .. spec.name,
					Text = spec.kind == "text" and spec.value or (spec.value == nil and "" or fmt(spec.value)),
					PlaceholderText = spec.name,
					Position = slot(),
					Size = size,
					Parent = row,
				})
				box.FocusLost:Connect(function()
					if spec.kind == "text" then
						spec.value = box.Text
						return
					end
					if spec.optional and box.Text == "" then
						spec.value = nil
						return
					end
					local n = tonumber(box.Text)
					if n == nil then
						flash(box, D.danger)
						box.Text = fmt(spec.value)
						return
					end
					local lo, hi = tonumber(spec.min), tonumber(spec.max)
					if lo then
						n = math.max(lo, n)
					end
					if hi then
						n = math.min(hi, n)
					end
					if spec.integer then
						n = math.floor(n + 0.5)
					end
					spec.value = n
					box.Text = fmt(n)
				end)
			end
		end
		if presets then
			for _, p in presets do
				local amount = tonumber(p) or 0
				mkButton({
					Name = "Preset_" .. tostring(amount),
					Text = (amount >= 0 and "+" or "") .. Theme.formatNumber(amount),
					TextColor3 = Color3.fromRGB(255, 214, 70),
					Position = slot(),
					Size = UDim2.new(slotW, -4, 0.84, 0),
					Parent = row,
				}, function(btn)
					local args = collect()
					args[presetSpec.name] = amount
					fire(args, btn)
				end)
			end
		end
	end
	rec.search = string.lower(caption .. " " .. tostring(a.id) .. " " .. tostring(a.group or ""))
	return rec
end

----------------------------------------------------------------------
-- list (groups, filter)
----------------------------------------------------------------------
local function applyFilter()
	local q = string.lower(query)
	for name, g in groups do
		local any = false
		for _, rec in g.rows do
			local hay = rec.search
			if not hay then
				hay = string.lower(tostring(rec.data.label) .. " " .. tostring(rec.data.path) .. " " .. name)
				rec.search = hay
			end
			local match = q == "" or hay:find(q, 1, true) ~= nil
			rec.row.Visible = match
			any = any or match
		end
		g.header.Visible = any
		local open = q ~= "" or not collapsed[name]
		g.container.Visible = any and open
		g.header.Text = string.format("%s %s  (%d)", open and "▾" or "▸", name, #g.rows)
	end
end

local function rebuildList()
	for _, g in groups do
		g.header:Destroy()
		g.container:Destroy()
	end
	groups = {}
	valueRows = {}
	local orderN = 0
	local function group(name: string)
		local g = groups[name]
		if g then
			return g
		end
		orderN += 1
		local header
		header = mkButton({
			Name = "G_" .. name,
			LayoutOrder = orderN * 2,
			BackgroundColor3 = D.bg,
			TextColor3 = D.accent,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, rowH()),
			Parent = listFrame,
		}, function()
			collapsed[name] = not collapsed[name]
			applyFilter()
		end)
		Theme.create("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = header })
		local container = Theme.create("Frame", {
			Name = "C_" .. name,
			LayoutOrder = orderN * 2 + 1,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Parent = listFrame,
		})
		Theme.create("UIListLayout", {
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, 2),
			Parent = container,
		})
		g = { header = header, container = container, rows = {} }
		groups[name] = g
		return g
	end
	for i, d in values do
		if type(d) == "table" and d.path ~= nil then
			local g = group(tostring(d.group or "Values"))
			local rec = buildValueRow(d, g.container)
			rec.row.LayoutOrder = i
			table.insert(g.rows, rec)
		end
	end
	for i, a in actions do
		if type(a) == "table" and a.id ~= nil then
			local g = group(tostring(a.group or "Actions"))
			local rec = buildActionRow(a, g.container)
			rec.row.LayoutOrder = 10000 + i
			table.insert(g.rows, rec)
		end
	end
	applyFilter()
end

----------------------------------------------------------------------
-- panel geometry: right side ~30% on PC (drag header, resize grip bottom-left); bottom sheet on mobile
----------------------------------------------------------------------
local function applyGeom()
	if not panel then
		return
	end
	local l = Theme.layout
	local vp: Vector2 = l.viewport
	if l.compact then
		panel.Position = UDim2.fromScale(0, 0.3)
		panel.Size = UDim2.fromScale(1, 0.7)
		grip.Visible = false
		return
	end
	grip.Visible = true
	local top = Theme.topbarHeight() + 40
	if not geom.placed then
		geom.w = math.clamp(vp.X * 0.3, 340, 620)
		geom.h = math.max(260, vp.Y - top - 20)
		geom.x = vp.X - geom.w - 10
		geom.y = top
		geom.placed = true
	end
	geom.w = math.clamp(geom.w, 280, math.max(280, vp.X - 20))
	geom.h = math.clamp(geom.h, 220, math.max(220, vp.Y - 20))
	geom.x = math.clamp(geom.x, 0, math.max(0, vp.X - 80))
	geom.y = math.clamp(geom.y, 0, math.max(0, vp.Y - 40))
	panel.Position = UDim2.fromOffset(geom.x, geom.y)
	panel.Size = UDim2.fromOffset(geom.w, geom.h)
end

local function dragHandle(handle: GuiObject, onDelta: (Vector2, { x: number, y: number, w: number, h: number }) -> ())
	local dragging = nil
	handle.InputBegan:Connect(function(input)
		if Theme.layout.compact then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = { input = input, start = Vector2.new(input.Position.X, input.Position.Y), from = table.clone(geom) }
		end
	end)
	table.insert(conns, UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseMovement or input == dragging.input then
			local delta = Vector2.new(input.Position.X, input.Position.Y) - dragging.start
			onDelta(delta, dragging.from)
			applyGeom()
		end
	end))
	table.insert(conns, UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragging.input) then
			dragging = nil
		end
	end))
end

----------------------------------------------------------------------
-- open / close, readout
----------------------------------------------------------------------
local function setOpen(on: boolean)
	isOpen = on and authorized
	if not panel then
		return
	end
	panel.Visible = isOpen
	toggleBtn.BackgroundColor3 = isOpen and D.ok or D.bg
	if isOpen then
		applyGeom()
		frames, fpsClock = 0, os.clock()
		if not fpsConn then
			fpsConn = RunService.RenderStepped:Connect(function()
				frames += 1
			end)
		end
		DebugMenu.tick(workspace:GetServerTimeNow())
	elseif fpsConn then
		fpsConn:Disconnect()
		fpsConn = nil
	end
end

function DebugMenu.toggle()
	if authorized then
		setOpen(not isOpen)
	end
end

function DebugMenu.tick(now: number)
	if not isOpen or not readout then
		return
	end
	local t = os.clock()
	if t - fpsClock >= 0.5 then
		fps = frames / (t - fpsClock)
		frames, fpsClock = 0, t
	end
	local okPing, ping = pcall(function()
		return player:GetNetworkPing()
	end)
	local s = Store.state
	local tower = s.towerHp and string.format("%s/%s%s", fmt(math.floor(s.towerHp)), fmt(s.towerMaxHp or 0), s.towerDestroyed and " DESTROYED" or "") or "-"
	readout.Text = string.format(
		"phase %-8s %s  zone %d%s\ncoins %s  tower %s\n%3d fps  ping %s",
		tostring(Store.cycle.phase or "?"),
		Theme.formatTime(Store.cycle.endsAt - now),
		Store.zone,
		godMode and "  [GOD]" or "",
		Theme.formatNumber(s.coins),
		tower,
		math.floor(fps + 0.5),
		okPing and type(ping) == "number" and string.format("%d ms", math.floor(ping * 1000 + 0.5)) or "?"
	)
end

local function build()
	local playerGui = player:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("EggHeist_Debug")
	if old then
		old:Destroy()
	end
	gui = Theme.create("ScreenGui", {
		Name = "EggHeist_Debug",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 20,
		Parent = playerGui,
	})

	toggleBtn = mkButton({
		Name = "DebugToggle",
		Text = Theme.Icons.Debug .. " DEBUG",
		TextColor3 = D.accent,
		BackgroundColor3 = D.bg,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(1, 0),
		Parent = gui,
	}, function()
		DebugMenu.toggle()
	end)
	local ts = Instance.new("UIStroke")
	ts.Color = D.accent
	ts.Transparency = 0.4
	ts.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ts.Parent = toggleBtn

	panel = Theme.create("Frame", {
		Name = "DebugPanel",
		BackgroundColor3 = D.bg,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
		Active = true,
		Visible = false,
		Parent = gui,
	})
	Theme.corner(panel, 0, 6)
	local ps = Instance.new("UIStroke")
	ps.Color = D.accent
	ps.Thickness = 1
	ps.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ps.Parent = panel

	local h = rowH()
	local header = Theme.create("Frame", {
		Name = "Header",
		BackgroundColor3 = D.bg2,
		BorderSizePixel = 0,
		Active = true,
		Size = UDim2.new(1, 0, 0, h),
		Parent = panel,
	})
	Theme.corner(header, 0, 6)
	mkLabel({
		Name = "Title",
		Text = Theme.Icons.Debug .. " DEBUG MENU · playtest only (" .. Config.Debug.ToggleKey.Name .. ")",
		TextColor3 = D.accent,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -50, 1, 0),
		Parent = header,
	})
	mkButton({
		Name = "Close",
		Text = "X",
		BackgroundColor3 = D.danger,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(h - 6, h - 6),
		Parent = header,
	}, function()
		setOpen(false)
	end)

	readout = mkLabel({
		Name = "Readout",
		TextColor3 = D.accent,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(8, h + 4),
		Size = UDim2.new(1, -16, 0, textSize() * 3 + 8),
		Parent = panel,
	})
	readout.TextTruncate = Enum.TextTruncate.None
	local afterReadout = h + 4 + textSize() * 3 + 12

	searchBox = mkBox({
		Name = "Search",
		Text = "",
		PlaceholderText = "filter…",
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(6, afterReadout),
		Size = UDim2.new(1, -12, 0, h),
		Parent = panel,
	})
	Theme.create("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = searchBox })
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		query = searchBox.Text
		applyFilter()
	end)

	local listTop = afterReadout + h + 6
	listFrame = Theme.create("ScrollingFrame", {
		Name = "List",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(6, listTop),
		Size = UDim2.new(1, -12, 1, -listTop - 18),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6,
		ScrollBarImageColor3 = D.accent,
		Selectable = false,
		Parent = panel,
	})
	Theme.create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 3),
		Parent = listFrame,
	})
	Theme.create("UIPadding", { PaddingRight = UDim.new(0, 8), Parent = listFrame })

	grip = Theme.create("TextLabel", {
		Name = "ResizeGrip",
		Text = "◣",
		Font = FONT,
		TextSize = 16,
		TextColor3 = D.accent,
		BackgroundTransparency = 1,
		Active = true,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(18, 18),
		Parent = panel,
	})

	dragHandle(header, function(delta, from)
		geom.x = from.x + delta.X
		geom.y = from.y + delta.Y
	end)
	dragHandle(grip, function(delta, from)
		-- bottom-left grip: grow leftwards / downwards, keep the right edge put
		local w = math.max(280, from.w - delta.X)
		geom.x = from.x + (from.w - w)
		geom.w = w
		geom.h = from.h + delta.Y
	end)

	local function relayout(l)
		local th = l.compact and 40 or 26
		toggleBtn.Size = UDim2.fromOffset(l.compact and 110 or 96, th)
		toggleBtn.Position = UDim2.new(1, -8, 0, Theme.topbarHeight() + 6)
		applyGeom()
	end
	table.insert(conns, Theme.layoutChanged:Connect(relayout))
	relayout(Theme.layout)

	ContextActionService:BindAction(TOGGLE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			DebugMenu.toggle()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Config.Debug.ToggleKey)
end

local function teardown()
	authorized = false
	isOpen = false
	ContextActionService:UnbindAction(TOGGLE_ACTION)
	if fpsConn then
		fpsConn:Disconnect()
		fpsConn = nil
	end
	for _, c in conns do
		c:Disconnect()
	end
	conns = {}
	if gui then
		gui:Destroy()
	end
	gui, panel, toggleBtn, listFrame, searchBox, readout, grip = nil, nil, nil, nil, nil, nil, nil
	groups, valueRows = {}, {}
	signature = ""
end

local function onDebugState(payload: any)
	if type(payload) ~= "table" or payload.authorized ~= true then
		if authorized or gui then
			teardown()
		end
		return
	end
	godMode = payload.godMode == true
	values = type(payload.values) == "table" and payload.values or {}
	actions = type(payload.actions) == "table" and payload.actions or {}
	if not authorized then
		authorized = true
		build()
	end
	local parts = {}
	for _, d in values do
		if type(d) == "table" then
			table.insert(parts, "v:" .. tostring(d.path) .. ":" .. tostring(d.group) .. ":" .. type(d.value))
			if initial[d.path] == nil and d.value ~= nil then
				initial[d.path] = d.value
			end
		end
	end
	for _, a in actions do
		if type(a) == "table" then
			table.insert(parts, "a:" .. tostring(a.id) .. ":" .. tostring(a.group))
		end
	end
	local sig = table.concat(parts, "|")
	if sig ~= signature then
		signature = sig
		rebuildList()
	else
		-- same entries: update values in place (keeps scroll position, focus and arg inputs)
		for _, d in values do
			local rec = type(d) == "table" and valueRows[d.path]
			if rec then
				rec.data = d
				refreshValueRow(rec)
			end
		end
	end
end

function DebugMenu.init()
	Net.on("DebugState", onDebugState)
end

function DebugMenu.isAuthorized(): boolean
	return authorized
end

return DebugMenu
