-- Preview: optional 3D previews in ViewportFrames using the shared Models factory.
-- Fully defensive: if Shared.Models is missing or errors, callers fall back to emoji icons.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Preview = {}

local models = nil -- nil = not tried, false = unavailable, table = factory

local function getModels()
	if models ~= nil then
		return models or nil
	end
	models = false
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local mod = shared and shared:FindFirstChild("Models")
	if mod and mod:IsA("ModuleScript") then
		local ok, res = pcall(require, mod)
		if ok and type(res) == "table" then
			models = res
		else
			warn("[UI] Models unavailable for previews:", res)
		end
	end
	return models or nil
end

-- Returns a preview record { viewport, model, camera, center, dist, lift } or nil.
-- The viewport fills `parent`.
function Preview.creature(creatureId: string, rarity: string, parent: Instance)
	local m = getModels()
	if not m or type(m.Creature) ~= "function" then
		return nil
	end
	local ok, model = pcall(m.Creature, creatureId, rarity)
	if not ok or typeof(model) ~= "Instance" or not model:IsA("Model") then
		return nil
	end
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Preview"
	vp.BackgroundTransparency = 1
	vp.Size = UDim2.fromScale(1, 1)
	vp.Ambient = Color3.fromRGB(170, 170, 190)
	vp.LightColor = Color3.fromRGB(255, 250, 235)
	vp.LightDirection = Vector3.new(-1, -1, -0.6)
	local cam = Instance.new("Camera")
	cam.FieldOfView = 35
	cam.Parent = vp
	vp.CurrentCamera = cam
	model.Parent = vp
	local cf, size = model:GetBoundingBox()
	local radius = size.Magnitude * 0.5
	local rec = {
		viewport = vp,
		model = model,
		camera = cam,
		center = cf.Position,
		dist = radius / math.tan(math.rad(cam.FieldOfView * 0.5)) * 1.05,
		lift = radius * 0.25,
	}
	Preview.orbit(rec, 0)
	vp.Parent = parent
	return rec
end

-- Spin the camera around the model; cheap enough to call each frame while visible.
function Preview.orbit(rec, angle: number)
	local offset = Vector3.new(math.sin(angle) * rec.dist, rec.lift, math.cos(angle) * rec.dist)
	rec.camera.CFrame = CFrame.lookAt(rec.center + offset, rec.center)
end

return Preview
