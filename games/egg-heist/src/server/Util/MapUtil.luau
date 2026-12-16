--!nonstrict
-- MapUtil: nil-safe lookups into workspace.Map (built by WorldBuilder, see ARCHITECTURE.md)
-- plus small placement / physics helpers shared by the services.

local Players = game:GetService("Players")

local MapUtil = {}

local UP = Vector3.yAxis

function MapUtil.getMap(): Instance?
	return workspace:FindFirstChild("Map")
end

function MapUtil.getPlot(index: number): Model?
	local map = MapUtil.getMap()
	local plots = map and map:FindFirstChild("Plots")
	return plots and plots:FindFirstChild("Plot" .. index) or nil
end

function MapUtil.getZone(index: number): Model?
	local map = MapUtil.getMap()
	local road = map and map:FindFirstChild("Road")
	return road and road:FindFirstChild("Zone" .. index) or nil
end

-- Child lookup through a path of names, e.g. MapUtil.find(plot, "Tower", "Slots", "Slot1")
function MapUtil.find(root: Instance?, ...: string): Instance?
	local current = root
	for _, name in { ... } do
		if current == nil then
			return nil
		end
		current = current:FindFirstChild(name)
	end
	return current
end

-- Numbered children "Prefix1..PrefixN" sorted by number.
function MapUtil.numbered(folder: Instance?, prefix: string): { Instance }
	local list = {}
	if not folder then
		return list
	end
	for _, child in folder:GetChildren() do
		local n = tonumber(string.match(child.Name, "^" .. prefix .. "(%d+)$"))
		if n then
			table.insert(list, { n = n, inst = child })
		end
	end
	table.sort(list, function(a, b)
		return a.n < b.n
	end)
	local out = {}
	for _, e in list do
		table.insert(out, e.inst)
	end
	return out
end

-- World position of the centre of a part's top face.
function MapUtil.topOf(part: BasePart): Vector3
	return (part.CFrame * CFrame.new(0, part.Size.Y / 2, 0)).Position
end

-- Pivot `model` so the bottom of its bounding box rests on `surface` (a world point),
-- rotated by `facing` (only its rotation is used).
function MapUtil.placeOnSurface(model: Model, surface: Vector3, facing: CFrame?)
	local rot = if facing then facing.Rotation else CFrame.identity
	model:PivotTo(CFrame.new(surface) * rot)
	local bbCF, size = model:GetBoundingBox()
	local bottomY = bbCF.Position.Y - size.Y / 2
	model:PivotTo(model:GetPivot() + UP * (surface.Y - bottomY))
end

-- Rotation-only CFrame looking from `from` to `to` on the horizontal plane.
function MapUtil.flatFacing(from: Vector3, to: Vector3): CFrame
	local delta = (to - from) * Vector3.new(1, 0, 1)
	if delta.Magnitude < 1e-3 then
		return CFrame.identity
	end
	return CFrame.lookAt(Vector3.zero, delta.Unit)
end

function MapUtil.characterExcludes(extra: { Instance }?): { Instance }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local runtime = workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(list, runtime)
	end
	if extra then
		for _, inst in extra do
			table.insert(list, inst)
		end
	end
	return list
end

-- Ground point below `pos` (ignores characters and runtime objects). nil if nothing is hit.
function MapUtil.groundBelow(pos: Vector3, extraExcludes: { Instance }?, depth: number?): Vector3?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = MapUtil.characterExcludes(extraExcludes)
	params.IgnoreWater = true
	local result = workspace:Raycast(pos + UP * 4, -UP * (depth or 80), params)
	return result and result.Position or nil
end

function MapUtil.getRoot(character: Model?): BasePart?
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function MapUtil.getHumanoid(character: Model?): Humanoid?
	if not character then
		return nil
	end
	return character:FindFirstChildOfClass("Humanoid")
end

-- Root + humanoid of a living player character, or nil.
function MapUtil.getAliveCharacter(player: Player): (Model?, BasePart?, Humanoid?)
	local char = player.Character
	local root = MapUtil.getRoot(char)
	local hum = MapUtil.getHumanoid(char)
	if char and root and hum and hum.Health > 0 and char.Parent then
		return char, root, hum
	end
	return nil, nil, nil
end

-- Lazily created workspace.Runtime.<name> folder for objects spawned at runtime.
function MapUtil.runtimeFolder(name: string): Folder
	local runtime = workspace:FindFirstChild("Runtime")
	if not runtime then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = workspace
	end
	local folder = runtime:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = runtime
	end
	return folder
end

-- Make a display model static: root anchored, every part non-colliding (no player blocking).
function MapUtil.prepareStatic(model: Model, keepCollision: boolean?)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
			if not keepCollision then
				d.CanCollide = false
			end
			d.CanTouch = false
		end
	end
	if model.PrimaryPart then
		model.PrimaryPart.Anchored = true
	end
end

function MapUtil.setNetworkOwnerServer(part: BasePart?)
	if part and not part.Anchored and part:IsDescendantOf(workspace) then
		pcall(function()
			if part:CanSetNetworkOwnership() then
				part:SetNetworkOwner(nil)
			end
		end)
	end
end

-- Server-created ProximityPrompt.
function MapUtil.makePrompt(parent: Instance, actionText: string, objectText: string?, hold: number?, distance: number?): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Prompt_" .. string.gsub(actionText, "%s", "")
	prompt.ActionText = actionText
	prompt.ObjectText = objectText or ""
	prompt.HoldDuration = hold or 0
	prompt.MaxActivationDistance = distance or 10
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Parent = parent
	return prompt
end

return MapUtil
