--!nonstrict
-- Rig: a tiny toolkit for building chunky, toy-like procedural characters out of Parts.
--
-- Conventions (shared by every model in this folder):
--   * Design space: ground is y = 0, the model faces -Z (LookVector), its right is +X.
--   * All sizes / positions passed to the builder are in "design units" and multiplied by
--     the builder scale `s`, so the same body plan can be a 3-stud baby or a 16-stud guardian.
--   * Rig limbs are joined with Motor6D named exactly like the child part (Motor lives in the
--     child part, R15 style). Joint frames are axis-aligned with the model, located at the
--     natural pivot (shoulder, hip, neck, tail base...), so for the animator:
--        Transform = CFrame.Angles(x, 0, 0)  -> pitch  (positive lifts forward-pointing parts up)
--        Transform = CFrame.Angles(0, y, 0)  -> yaw    (tail wag / head turn)
--        Transform = CFrame.Angles(0, 0, z)  -> roll   (positive raises the +X / right side)
--     e.g. wing flap up: WingL Angles(0,0,-a), WingR Angles(0,0,a).
--   * Decorative bits (eyes, spikes, horns) are attached with plain Welds named after the
--     decoration, never Motor6D, so animators can iterate Motor6Ds safely.

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Parent.Config)

local Rig = {}
Rig.__index = Rig

Rig.ANIMATED_TAG = "Animated"

-- Rotation presets for Cylinder parts (Roblox cylinders run along their local X axis).
Rig.CYL_UP = CFrame.Angles(0, 0, math.pi / 2) -- axis -> world Y (size = (height, d, d))
Rig.CYL_FWD = CFrame.Angles(0, math.pi / 2, 0) -- axis -> world Z (size = (length, d, d))

Rig.BLACK = Color3.fromRGB(25, 20, 30)
Rig.WHITE = Color3.fromRGB(255, 255, 255)

local RARITY_RANK = {}
for i, r in ipairs(Config.Rarities) do
	RARITY_RANK[r] = i
end

function Rig.rarityRank(rarity: string?): number
	return (rarity and RARITY_RANK[rarity]) or 1
end

function Rig.rarityColor(rarity: string?): Color3
	return (rarity and Config.RarityColors[rarity]) or Config.RarityColors.Common
end

local function toCF(v)
	if typeof(v) == "Vector3" then
		return CFrame.new(v)
	end
	return v or CFrame.identity
end
Rig.toCF = toCF

----------------------------------------------------------------------
-- Raw part factory (also used by Eggs / Props / WorldBuilder).
-- o = { name, shape = "Block"|"Ball"|"Cylinder"|"Sphere"(ellipsoid mesh)|"Wedge"|"Corner",
--       size: Vector3, cf: CFrame|Vector3, color, material, transparency, reflectance,
--       anchored, canCollide }
----------------------------------------------------------------------
function Rig.makePart(o)
	local shape = o.shape or "Block"
	local className = "Part"
	if shape == "Wedge" then
		className = "WedgePart"
	elseif shape == "Corner" then
		className = "CornerWedgePart"
	end
	local p = Instance.new(className)
	p.Name = o.name or "Part"
	if shape == "Ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "Cylinder" then
		p.Shape = Enum.PartType.Cylinder
	end
	p.Size = o.size
	p.CFrame = toCF(o.cf)
	p.Color = o.color or Color3.fromRGB(200, 200, 200)
	p.Material = o.material or Enum.Material.SmoothPlastic
	p.Transparency = o.transparency or 0
	p.Reflectance = o.reflectance or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Anchored = o.anchored == true
	p.CanCollide = o.canCollide == true
	if o.castShadow == false then
		p.CastShadow = false
	end
	if shape == "Sphere" then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	end
	return p
end

-- Two mirrored wedges forming an isosceles triangle ("spike"/"fin") in the XY plane of `cf`,
-- apex pointing along cf.UpVector. Returns a list of { cf, size } for WedgeParts.
function Rig.spikeShapes(cf: CFrame, w: number, h: number, d: number)
	return {
		{ cf = cf * CFrame.new(w / 4, 0, 0) * CFrame.Angles(0, -math.pi / 2, 0), size = Vector3.new(d, h, w / 2) },
		{ cf = cf * CFrame.new(-w / 4, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), size = Vector3.new(d, h, w / 2) },
	}
end

----------------------------------------------------------------------
-- Effects
----------------------------------------------------------------------
function Rig.addLight(part: BasePart, color: Color3, brightness: number?, range: number?)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness or 1.5
	light.Range = range or 10
	light.Shadows = false
	light.Parent = part
	return light
end

function Rig.addSparkles(part: BasePart, color: Color3, rate: number?, size: number?, rainbow: boolean?)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Sparkles"
	-- default texture (sparkle) is used: no asset ids
	if rainbow then
		pe.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 120)),
			ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 220, 60)),
			ColorSequenceKeypoint.new(0.7, Color3.fromRGB(80, 220, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 90, 255)),
		})
	else
		pe.Color = ColorSequence.new(color)
	end
	local sz = size or 0.4
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, sz),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pe.LightEmission = 1
	pe.Lifetime = NumberRange.new(0.8, 1.4)
	pe.Rate = rate or 6
	pe.Speed = NumberRange.new(1, 2.5)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.RotSpeed = NumberRange.new(-90, 90)
	pe.Parent = part
	return pe
end

-- Rarity glow: Epic+ PointLight, Legendary+ sparkles, Mythic rainbow sparkles.
function Rig.rarityFX(part: BasePart, rarity: string?, scale: number?)
	local rank = Rig.rarityRank(rarity)
	local color = Rig.rarityColor(rarity)
	local s = scale or 1
	if rank >= 4 then
		Rig.addLight(part, color, 1 + (rank - 4) * 0.5, 8 * s + rank)
	end
	if rank >= 5 then
		Rig.addSparkles(part, color, rank == 6 and 14 or 7, 0.35 * s, rank == 6)
	end
end

----------------------------------------------------------------------
-- Character builder
----------------------------------------------------------------------
-- o = { name, kind, rig, contentId, rarity?, scale?, rootSize: Vector3 (design), hipHeight (design) }
function Rig.new(o)
	local self = setmetatable({}, Rig)
	self.s = o.scale or 1
	local s = self.s

	local model = Instance.new("Model")
	model.Name = o.name or o.contentId or "Character"
	self.model = model

	local rootSize = o.rootSize * s
	local hip = o.hipHeight * s
	local rootY = hip + rootSize.Y / 2

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = rootSize
	root.CFrame = CFrame.new(0, rootY, 0)
	root.Transparency = 1
	root.CanCollide = true
	root.Massless = false
	root.Anchored = false
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	-- Pivot at the feet: model:PivotTo(groundCFrame) puts the feet on that point.
	root.PivotOffset = CFrame.new(0, -rootY, 0)
	root.Parent = model
	model.PrimaryPart = root
	self.root = root

	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15
	hum.AutomaticScalingEnabled = false
	hum.HipHeight = hip
	hum.RequiresNeck = false
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	hum.Parent = model
	self.humanoid = hum

	model:SetAttribute("Rig", o.rig)
	model:SetAttribute("Kind", o.kind)
	model:SetAttribute("ContentId", o.contentId)
	if o.rarity then
		model:SetAttribute("Rarity", o.rarity)
	end
	model:SetAttribute("Scale", s)
	return self
end

function Rig:scaledCF(cf)
	cf = toCF(cf)
	return CFrame.new(cf.Position * self.s) * cf.Rotation
end

function Rig:_part(name, o)
	local p = Rig.makePart({
		name = name,
		shape = o.shape,
		size = o.size * self.s,
		cf = self:scaledCF(o.cf),
		color = o.color,
		material = o.material,
		transparency = o.transparency,
		reflectance = o.reflectance,
		castShadow = o.castShadow,
	})
	p.Anchored = false
	p.CanCollide = false
	p.Massless = true
	p.Parent = self.model
	return p
end

-- A rig limb joined to `parent` by a Motor6D named `name`, pivoting at o.joint (design units).
function Rig:limb(name: string, parent: BasePart, o)
	local p = self:_part(name, o)
	local jointPos = (o.joint or toCF(o.cf).Position) * self.s
	local jointCF = CFrame.new(jointPos)
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = parent
	m.Part1 = p
	m.C0 = parent.CFrame:Inverse() * jointCF
	m.C1 = p.CFrame:Inverse() * jointCF
	m.Parent = p
	return p
end

-- A decorative part welded rigidly to `parent`.
function Rig:deco(parent: BasePart, o)
	local p = self:_part(o.name or "Deco", o)
	local w = Instance.new("Weld")
	w.Name = p.Name
	w.Part0 = parent
	w.Part1 = p
	w.C0 = parent.CFrame:Inverse() * p.CFrame
	w.C1 = CFrame.identity
	w.Parent = p
	return p
end

-- Spike / horn / fin (two wedges) welded to parent. cf in design units, apex along cf.UpVector.
function Rig:spike(parent: BasePart, cf, w: number, h: number, d: number, o)
	o = o or {}
	local shapes = Rig.spikeShapes(toCF(cf), w, h, d)
	if o.cross then
		for _, sh in ipairs(Rig.spikeShapes(toCF(cf) * CFrame.Angles(0, math.pi / 2, 0), w, h, d)) do
			table.insert(shapes, sh)
		end
	end
	for _, sh in ipairs(shapes) do
		self:deco(parent, {
			name = o.name or "Spike",
			shape = "Wedge",
			size = sh.size,
			cf = sh.cf,
			color = o.color,
			material = o.material,
			transparency = o.transparency,
		})
	end
end

-- Big cartoon eyes: white ball + black pupil (+ tiny shine). center = midpoint between eyes
-- on the face (design units); eyes look toward -Z.
function Rig:eyes(head: BasePart, center: Vector3, spacing: number, d: number, o)
	o = o or {}
	local pupilRatio = o.pupil or 0.55
	for _, side in ipairs({ -1, 1 }) do
		local pos = center + Vector3.new(side * spacing / 2, 0, 0)
		local suffix = side < 0 and "L" or "R"
		self:deco(head, {
			name = "Eye" .. suffix,
			shape = "Ball",
			size = Vector3.new(d, d, d),
			cf = pos,
			color = o.white or Rig.WHITE,
			material = o.whiteMaterial,
		})
		local pd = d * pupilRatio
		local pupilPos = pos + Vector3.new(-side * d * 0.04, d * 0.04, -(d / 2 - pd * 0.55))
		self:deco(head, {
			name = "Pupil" .. suffix,
			shape = "Ball",
			size = Vector3.new(pd, pd, pd),
			cf = pupilPos,
			color = o.pupilColor or Rig.BLACK,
			material = o.pupilMaterial,
		})
		if o.shine ~= false then
			local sd = d * 0.18
			self:deco(head, {
				name = "Shine" .. suffix,
				shape = "Ball",
				size = Vector3.new(sd, sd, sd),
				cf = pupilPos + Vector3.new(-d * 0.1, d * 0.12, -pd * 0.42),
				color = Rig.WHITE,
				material = Enum.Material.Neon,
			})
		end
		if o.brow then
			self:deco(head, {
				name = "Brow" .. suffix,
				size = Vector3.new(d * 1.05, d * 0.2, d * 0.25),
				cf = CFrame.new(pos + Vector3.new(0, d * 0.62, -d * 0.2)) * CFrame.Angles(0, 0, side * 0.45),
				color = o.browColor or Rig.BLACK,
			})
		end
	end
end

function Rig:finish()
	local model = self.model
	CollectionService:AddTag(model, Rig.ANIMATED_TAG)
	local ok, size = pcall(function()
		return model:GetExtentsSize()
	end)
	if ok and size then
		model:SetAttribute("ModelHeight", size.Y)
	end
	return model
end

return Rig
