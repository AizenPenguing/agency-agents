-- Modal: one-at-a-time panel manager (Shop, Creatures). Shared backdrop (tap to close),
-- open/close motion, Escape / gamepad B to close, console selection on open.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")

local Theme = require(script.Parent.Theme)
local Signal = require(script.Parent.Signal)

local Modal = {}
Modal.current = nil :: string?
Modal.changed = Signal.new() -- (currentName?)

local registry = {}
local backdrop: TextButton
local root: ScreenGui
local closeToken = 0
local pendingHide = nil -- def of a panel whose close animation is still running

local CLOSE_ACTION = "EggHeist_CloseModal"

function Modal.init(gui: ScreenGui)
	root = gui
	backdrop = Theme.create("TextButton", {
		Name = "Backdrop",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 1,
		Parent = gui,
	})
	backdrop.Activated:Connect(function()
		Modal.close()
	end)
end

-- Builds the standard panel chrome. opts: name, title, aspect, pcSize, compactSize, compactAspect.
-- Returns (panel, body, closeButton). `body` is the padded content area under the title tab.
function Modal.createPanel(opts: { [string]: any })
	local panel = Theme.create("Frame", {
		Name = opts.name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.52),
		Size = opts.pcSize or UDim2.fromScale(0.6, 0.66),
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.05,
		BorderSizePixel = 0,
		Active = true, -- sink clicks so they don't reach the backdrop
		Visible = false,
		ZIndex = 2,
		Parent = root,
	})
	Theme.corner(panel, 0.04)
	Theme.stroke(panel, 4, Theme.Colors.Stroke)
	Theme.gradient(panel, Color3.fromRGB(255, 255, 255), Color3.fromRGB(205, 210, 235), 90)
	Theme.getScale(panel)
	local arc = Theme.aspect(panel, opts.aspect or 1.6)

	-- Title tab overlapping the top edge
	local tab = Theme.create("Frame", {
		Name = "TitleTab",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(0.34, 0.11),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 3,
		Parent = panel,
	})
	Theme.corner(tab, 0.3)
	Theme.stroke(tab, 4, Theme.Colors.Stroke)
	Theme.gradient(tab, Theme.ButtonColors.yellow[1], Theme.ButtonColors.yellow[2], 90)
	Theme.label({
		Name = "Title",
		Size = UDim2.fromScale(0.9, 0.8),
		Position = UDim2.fromScale(0.05, 0.1),
		Text = opts.title or "",
		MaxTextSize = 44,
		StrokeThickness = 3,
		ZIndex = 4,
		Parent = tab,
	})

	-- Close X on the top-right corner (red, square, sized from panel height)
	local close = Theme.labelButton({
		Name = "Close",
		Text = "X",
		Color = "red",
		Corner = 0.3,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromScale(0.11, 0.11),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		MaxTextSize = 40,
		ZIndex = 5,
		Parent = panel,
		onClick = function()
			Modal.close()
		end,
	})
	Theme.aspect(close, 1)

	local body = Theme.create("Frame", {
		Name = "Body",
		BackgroundTransparency = 1,
		Position = UDim2.fromScale(0.03, 0.09),
		Size = UDim2.fromScale(0.94, 0.88),
		ZIndex = 2,
		Parent = panel,
	})

	-- Responsive: phones get a near-full-screen panel without the aspect lock.
	local function relayout(l)
		if l.compact then
			panel.Size = opts.compactSize or UDim2.fromScale(0.92, 0.8)
			arc.Parent = nil
		else
			panel.Size = opts.pcSize or UDim2.fromScale(0.6, 0.66)
			arc.Parent = panel
		end
	end
	Theme.layoutChanged:Connect(relayout)
	relayout(Theme.layout)

	return panel, body, close
end

-- def: { panel, onOpen(args)?, onClose()?, defaultSelection: () -> GuiObject? }
function Modal.register(name: string, def: { [string]: any })
	registry[name] = def
end

local function bindClose()
	ContextActionService:BindActionAtPriority(CLOSE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin and Modal.current then
			Modal.close()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Escape, Enum.KeyCode.ButtonB)
end

local function hideImmediately(name: string)
	local def = registry[name]
	if def then
		def.panel.Visible = false
		if def.onClose then
			def.onClose()
		end
	end
end

function Modal.open(name: string, args: any?)
	local def = registry[name]
	if not def then
		return
	end
	closeToken += 1
	if pendingHide and pendingHide ~= def then
		pendingHide.panel.Visible = false
	end
	pendingHide = nil
	if Modal.current == name then
		if def.onOpen then
			def.onOpen(args)
		end
		return
	end
	if Modal.current then
		hideImmediately(Modal.current)
	end
	Modal.current = name
	Theme.sfx("pop")

	backdrop.Visible = true
	Theme.tween(backdrop, 0.2, { BackgroundTransparency = 0.45 })

	local panel = def.panel
	local scale = Theme.getScale(panel)
	scale.Scale = 0.6
	panel.Visible = true
	Theme.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	if def.onOpen then
		def.onOpen(args)
	end
	bindClose()

	if Theme.usingGamepad() and def.defaultSelection then
		local sel = def.defaultSelection()
		if sel then
			GuiService.SelectedObject = sel
		end
	end
	Modal.changed:Fire(name)
end

function Modal.close()
	local name = Modal.current
	if not name then
		return
	end
	local def = registry[name]
	Modal.current = nil
	ContextActionService:UnbindAction(CLOSE_ACTION)

	local sel = GuiService.SelectedObject
	if sel and def and sel:IsDescendantOf(def.panel) then
		GuiService.SelectedObject = nil
	end

	closeToken += 1
	local token = closeToken
	pendingHide = def
	Theme.tween(backdrop, 0.15, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	if def then
		Theme.tween(Theme.getScale(def.panel), 0.15, { Scale = 0.75 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		if def.onClose then
			def.onClose()
		end
	end
	task.delay(0.16, function()
		if token ~= closeToken then
			return -- re-opened in the meantime
		end
		backdrop.Visible = false
		pendingHide = nil
		if def then
			def.panel.Visible = false
		end
	end)
	Modal.changed:Fire(nil)
end

function Modal.toggle(name: string, args: any?)
	if Modal.current == name then
		Modal.close()
	else
		Modal.open(name, args)
	end
end

function Modal.isOpen(name: string?): boolean
	if name then
		return Modal.current == name
	end
	return Modal.current ~= nil
end

return Modal
