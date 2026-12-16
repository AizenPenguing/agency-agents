--!nonstrict
-- ModelFactory: safe wrapper around ReplicatedStorage.Shared.Models (graphic designer's factory).
-- If the factory is missing or throws, a simple placeholder that satisfies the same contract
-- (PrimaryPart, Humanoid + HumanoidRootPart for characters, attributes, "Animated" tag) is
-- returned so gameplay keeps working while assets are in progress.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ModelFactory = {}

local modelsModule = nil
local triedRequire = false
local warned = {}

local function getModels()
	if not triedRequire then
		triedRequire = true
		local shared = ReplicatedStorage:FindFirstChild("Shared")
		local folder = shared and shared:FindFirstChild("Models")
		if folder then
			local ok, result = pcall(require, folder)
			if ok then
				modelsModule = result
			else
				warn("[ModelFactory] Models failed to load: " .. tostring(result))
			end
		else
			warn("[ModelFactory] ReplicatedStorage.Shared.Models not found; using placeholders")
		end
	end
	return modelsModule
end

local function warnOnce(key, msg)
	if not warned[key] then
		warned[key] = true
		warn("[ModelFactory] " .. msg)
	end
end

local function part(name, size, color, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	return p
end

local function placeholderCharacter(kind, contentId, rarity, size, color)
	local model = Instance.new("Model")
	model.Name = contentId
	local root = part("HumanoidRootPart", size, color)
	root.Transparency = 1
	root.CanCollide = true
	root.Parent = model
	local body = part("Body", size, color)
	body.CanCollide = false
	body.Massless = true
	body.Parent = model
	local motor = Instance.new("Motor6D")
	motor.Name = "Body"
	motor.Part0 = root
	motor.Part1 = body
	motor.Parent = body
	local head = part("Head", size * 0.5, color:Lerp(Color3.new(1, 1, 1), 0.3))
	head.CanCollide = false
	head.Massless = true
	head.CFrame = root.CFrame * CFrame.new(0, size.Y * 0.6, -size.Z * 0.3)
	head.Parent = model
	local neck = Instance.new("Motor6D")
	neck.Name = "Head"
	neck.Part0 = root
	neck.Part1 = head
	neck.C0 = CFrame.new(0, size.Y * 0.6, -size.Z * 0.3)
	neck.Parent = head
	local hum = Instance.new("Humanoid")
	hum.HipHeight = 0
	hum.RequiresNeck = false
	hum.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("Rig", "Blob")
	model:SetAttribute("Kind", kind)
	model:SetAttribute("ContentId", contentId)
	if rarity then
		model:SetAttribute("Rarity", rarity)
	end
	CollectionService:AddTag(model, "Animated")
	return model
end

local function placeholderEgg(eggId, rarity)
	local model = Instance.new("Model")
	model.Name = eggId
	local scale = 1 + 0.1 * ((table.find(Config.Rarities, rarity) or 1) - 1)
	local shell = part("Shell", Vector3.new(2.2, 3, 2.2) * scale, Config.RarityColors[rarity] or Color3.new(1, 1, 1), Enum.PartType.Ball)
	shell.CanCollide = false
	shell.Material = Enum.Material.SmoothPlastic
	shell.Parent = model
	model.PrimaryPart = shell
	model:SetAttribute("Rig", "Egg")
	model:SetAttribute("Kind", "Egg")
	model:SetAttribute("ContentId", eggId)
	model:SetAttribute("Rarity", rarity)
	CollectionService:AddTag(model, "Animated")
	return model
end

local function validate(model, needsHumanoid)
	if typeof(model) ~= "Instance" or not model:IsA("Model") or not model.PrimaryPart then
		return false
	end
	if needsHumanoid and not model:FindFirstChildOfClass("Humanoid") then
		return false
	end
	return true
end

local function build(kind, needsHumanoid, fallback, ...)
	local Models = getModels()
	local ctor = Models and Models[kind]
	if type(ctor) == "function" then
		local ok, model = pcall(ctor, ...)
		if ok and validate(model, needsHumanoid) then
			if needsHumanoid then
				local hum = model:FindFirstChildOfClass("Humanoid")
				hum.RequiresNeck = false
				hum.BreakJointsOnDeath = false
			end
			if model:GetAttribute("AnimState") == nil and kind ~= "Egg" then
				model:SetAttribute("AnimState", "Idle")
			end
			return model
		end
		warnOnce(kind .. tostring((...)), string.format("Models.%s(%s) failed: %s", kind, tostring((...)), tostring(model)))
	else
		warnOnce(kind, "Models." .. kind .. " missing; using placeholder")
	end
	local model = fallback(...)
	if kind ~= "Egg" then
		model:SetAttribute("AnimState", "Idle")
	end
	return model
end

function ModelFactory.egg(eggId: string, rarity: string): Model
	return build("Egg", false, placeholderEgg, eggId, rarity)
end

function ModelFactory.creature(creatureId: string, rarity: string): Model
	return build("Creature", true, function(id, r)
		return placeholderCharacter("Creature", id, r, Vector3.new(2.5, 2.5, 2.5), Config.RarityColors[r] or Color3.new(1, 1, 1))
	end, creatureId, rarity)
end

function ModelFactory.monster(monsterId: string): Model
	return build("Monster", true, function(id)
		local cfg = Config.Monsters[id]
		local rarity = cfg and cfg.rarity or "Common"
		return placeholderCharacter("Monster", id, rarity, Vector3.new(3, 4, 3), Color3.fromRGB(90, 60, 110))
	end, monsterId)
end

function ModelFactory.guardian(guardianId: string): Model
	return build("Guardian", true, function(id)
		return placeholderCharacter("Guardian", id, nil, Vector3.new(8, 12, 8), Color3.fromRGB(60, 120, 60))
	end, guardianId)
end

return ModelFactory
