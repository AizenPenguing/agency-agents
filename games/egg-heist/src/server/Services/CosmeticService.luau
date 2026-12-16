--!nonstrict
-- CosmeticService: applies equipped cosmetics server-side (so everyone sees them).
--   Trail      two Attachments on the HumanoidRootPart + Trail (RainbowTrail = rainbow ColorSequence)
--   Hat        small part-built model welded to the Head
--   BaseColor  colour of the owner's plot Floor

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)

local TRAIL_NAME = "EH_Trail"
local HAT_NAME = "EH_Hat"

local CosmeticService = {}

local Services

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 60, 60)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 160, 40)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 240, 60)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 230, 90)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(60, 140, 255)),
	ColorSequenceKeypoint.new(1.0, Color3.fromRGB(190, 80, 255)),
})

local function clearNamed(parent: Instance?, name: string)
	if not parent then
		return
	end
	for _, child in parent:GetChildren() do
		if child.Name == name then
			child:Destroy()
		end
	end
end

local function applyTrail(char: Model, itemId: string?)
	local root = MapUtil.getRoot(char)
	if not root then
		return
	end
	clearNamed(root, TRAIL_NAME)
	clearNamed(root, TRAIL_NAME .. "_A0")
	clearNamed(root, TRAIL_NAME .. "_A1")
	local cfg = itemId and Config.Cosmetics[itemId]
	if not cfg or cfg.type ~= "Trail" then
		return
	end
	local a0 = Instance.new("Attachment")
	a0.Name = TRAIL_NAME .. "_A0"
	a0.Position = Vector3.new(0, 0.9, 0.4)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Name = TRAIL_NAME .. "_A1"
	a1.Position = Vector3.new(0, -0.9, 0.4)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = TRAIL_NAME
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.6
	trail.MinLength = 0.05
	trail.LightEmission = 0.6
	trail.FaceCamera = true
	trail.Color = if itemId == "RainbowTrail" then RAINBOW else ColorSequence.new(cfg.color)
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	trail.Parent = root
end

local function hatPart(model: Model, name: string, size: Vector3, color: Color3, shape: Enum.PartType?, offset: CFrame, head: BasePart)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.CFrame = head.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = p
	weld.Parent = p
	p.Parent = model
	return p
end

local function buildHat(itemId: string, head: BasePart): Model?
	local cfg = Config.Cosmetics[itemId]
	if not cfg then
		return nil
	end
	local hat = Instance.new("Model")
	hat.Name = HAT_NAME
	local top = head.Size.Y / 2
	local color = cfg.color
	if itemId == "EggHat" then
		hatPart(hat, "Shell", Vector3.new(1.6, 1.3, 1.6), color, Enum.PartType.Ball, CFrame.new(0, top + 0.35, 0), head)
		hatPart(hat, "Crack", Vector3.new(1.65, 0.12, 1.65), color:Lerp(Color3.new(0, 0, 0), 0.25), Enum.PartType.Cylinder, CFrame.new(0, top + 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), head)
	elseif itemId == "DragonHorns" then
		for _, side in { -1, 1 } do
			hatPart(hat, "HornBase", Vector3.new(0.35, 0.7, 0.35), color, nil, CFrame.new(0.4 * side, top + 0.25, 0) * CFrame.Angles(0, 0, -0.35 * side), head)
			hatPart(hat, "HornTip", Vector3.new(0.22, 0.6, 0.22), color:Lerp(Color3.new(1, 1, 1), 0.3), nil, CFrame.new(0.62 * side, top + 0.75, 0.05) * CFrame.Angles(-0.2, 0, -0.6 * side), head)
		end
	else -- CrownOfEggs (and any future hat id): a golden band with little eggs on top
		hatPart(hat, "Band", Vector3.new(0.45, 1.5, 1.5), color, Enum.PartType.Cylinder, CFrame.new(0, top + 0.15, 0) * CFrame.Angles(0, 0, math.pi / 2), head)
		for i = 0, 2 do
			local a = i * (2 * math.pi / 3)
			hatPart(hat, "Egg" .. i, Vector3.new(0.4, 0.55, 0.4), Color3.fromRGB(255, 250, 235), Enum.PartType.Ball, CFrame.new(math.cos(a) * 0.55, top + 0.6, math.sin(a) * 0.55), head)
		end
	end
	return hat
end

local function applyHat(char: Model, itemId: string?)
	clearNamed(char, HAT_NAME)
	if not itemId then
		return
	end
	local head = char:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local hat = buildHat(itemId, head)
	if hat then
		hat.Parent = char
	end
end

function CosmeticService.applyCharacter(player: Player)
	local data = Services.Data.get(player)
	local char = player.Character
	if not data or not char then
		return
	end
	applyTrail(char, data.equipped.Trail)
	applyHat(char, data.equipped.Hat)
end

function CosmeticService.applyBaseColor(player: Player)
	local data = Services.Data.get(player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	if not data or not plotIndex then
		return
	end
	local id = data.equipped.BaseColor
	local cfg = id and Config.Cosmetics[id]
	Services.Plot.setFloorColor(plotIndex, cfg and cfg.color or nil)
end

-- Validated by the caller (ShopService). itemId nil = unequip.
function CosmeticService.equip(player: Player, cosmeticType: string, itemId: string?)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	data.equipped[cosmeticType] = itemId
	if cosmeticType == "BaseColor" then
		CosmeticService.applyBaseColor(player)
	else
		CosmeticService.applyCharacter(player)
	end
end

function CosmeticService.init(services)
	Services = services
end

function CosmeticService.start()
	Services.Plot.PlotAssigned:Connect(function(player)
		CosmeticService.applyBaseColor(player)
	end)
end

return CosmeticService
