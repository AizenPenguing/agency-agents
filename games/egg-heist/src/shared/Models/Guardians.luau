--!nonstrict
-- Guardians: big sleeping zone bosses (~13-20 studs tall), cartoony but intimidating.

local Rig = require(script.Parent.Rig)
local Bodies = require(script.Parent.Bodies)

local V = Vector3.new
local C = Color3.fromRGB

local Guardians = {}

local function rigOpts(id, scale, rig)
	return { name = id, kind = "Guardian", contentId = id, scale = scale, rig = rig }
end

local function ellipsoidNormal(c: Vector3, r: Vector3, p: Vector3): Vector3
	local d = p - c
	return V(d.X / (r.X * r.X), d.Y / (r.Y * r.Y), d.Z / (r.Z * r.Z)).Unit
end

local function surfacePatch(b, parent, c, r, x, z, size, o)
	local y = Bodies.topY(c, r, x, z)
	local p = V(x, y, z)
	local n = ellipsoidNormal(c, r, p)
	o.shape = o.shape or "Sphere"
	o.size = size
	local up = math.abs(n.Y) > 0.98 and Vector3.zAxis or Vector3.yAxis
	o.cf = CFrame.lookAt(p - n * 0.02, p + n, up)
	return b:deco(parent, o)
end

local function emberEmitter(part, color, rate)
	local pe = Instance.new("ParticleEmitter")
	pe.Name = "Embers"
	pe.Color = ColorSequence.new(color)
	pe.LightEmission = 1
	pe.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	pe.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	pe.Lifetime = NumberRange.new(1, 2)
	pe.Rate = rate or 10
	pe.Speed = NumberRange.new(3, 6)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.EmissionDirection = Enum.NormalId.Top
	pe.Parent = part
	return pe
end

----------------------------------------------------------------------
local function mossTurtle(id)
	local b = Rig.new({
		name = id,
		kind = "Guardian",
		contentId = id,
		rig = "Quadruped",
		scale = 4,
		rootSize = V(2.4, 1.2, 3.0),
		hipHeight = 0.9,
	})
	local skin = C(150, 195, 110)
	local shellCol = C(95, 145, 70)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = V(3.0, 1.4, 3.6),
		cf = V(0, 1.5, 0),
		joint = V(0, 1.5, 0),
		color = skin,
	})
	local sc, sr = V(0, 2.3, 0.1), V(1.8, 1.3, 2.1)
	local shell = b:limb("Shell", body, {
		shape = "Sphere",
		size = sr * 2,
		cf = sc,
		joint = V(0, 1.8, 0.1),
		color = shellCol,
	})
	b:deco(shell, { name = "Rim", shape = "Sphere", size = V(3.9, 0.55, 4.5), cf = V(0, 1.75, 0.1), color = C(215, 180, 105) })
	-- shell plates
	for _, xz in ipairs({ { 0, 0.1 }, { -0.95, -0.8 }, { 0.95, -0.8 }, { -0.95, 0.95 }, { 0.95, 0.95 }, { 0, -1.35 }, { 0, 1.5 } }) do
		surfacePatch(b, shell, sc, sr, xz[1], xz[2], V(1.05, 1.05, 0.2), { name = "Plate", color = C(70, 115, 55) })
	end
	-- moss + flowers + a little tree
	for _, xz in ipairs({ { -0.5, 0.6 }, { 0.6, -0.3 }, { -0.3, -0.7 } }) do
		surfacePatch(b, shell, sc, sr, xz[1], xz[2], V(1.0, 0.8, 0.35), {
			name = "Moss",
			color = C(110, 185, 70),
			material = Enum.Material.Grass,
		})
	end
	local flowerCols = { C(255, 120, 170), C(255, 230, 80), C(255, 255, 255), C(160, 140, 255) }
	for i, xz in ipairs({ { -1.2, 0.2 }, { 1.1, 0.4 }, { 0.3, 1.2 }, { -0.6, -1.2 }, { 1.0, -1.1 } }) do
		local y = Bodies.topY(sc, sr, xz[1], xz[2])
		b:deco(shell, {
			name = "Flower",
			shape = "Ball",
			size = V(0.3, 0.3, 0.3),
			cf = V(xz[1], y + 0.08, xz[2]),
			color = flowerCols[(i - 1) % #flowerCols + 1],
		})
	end
	local treeBase = V(0.35, Bodies.topY(sc, sr, 0.35, 0.4) - 0.1, 0.4)
	b:deco(shell, {
		name = "Trunk",
		shape = "Cylinder",
		size = V(0.9, 0.28, 0.28),
		cf = CFrame.new(treeBase + V(0, 0.45, 0)) * Rig.CYL_UP,
		color = C(120, 85, 55),
	})
	for _, off in ipairs({ V(0, 1.05, 0), V(-0.28, 0.85, 0.1), V(0.25, 0.9, -0.15) }) do
		b:deco(shell, {
			name = "Leaves",
			shape = "Ball",
			size = V(0.7, 0.7, 0.7),
			cf = treeBase + off,
			color = C(80, 175, 70),
		})
	end

	local hc, hr = V(0, 2.2, -2.45), V(0.75, 0.7, 0.8)
	local head = b:limb("Head", body, { shape = "Sphere", size = hr * 2, cf = hc, joint = V(0, 1.9, -1.8), color = skin })
	b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(1.1, 0.35, 1.0),
		cf = V(0, 1.68, -2.75),
		joint = V(0, 1.82, -2.25),
		color = C(200, 220, 150),
	})
	Bodies.eyesOn(b, head, hc, hr, 0.22, 0.76, 0.5, { pupil = 0.55 })
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(head, {
			name = "Cheek",
			shape = "Sphere",
			size = V(0.3, 0.2, 0.1),
			cf = hc + V(sx * 0.5, -0.12, -0.6),
			color = C(255, 150, 160),
		})
		b:deco(head, {
			name = "Nostril",
			shape = "Ball",
			size = V(0.08, 0.08, 0.08),
			cf = hc + V(sx * 0.12, 0.0, -0.8),
			color = Rig.BLACK,
		})
	end
	for _, def in ipairs({
		{ "LegFL", -1.25, -1.2 },
		{ "LegFR", 1.25, -1.2 },
		{ "LegBL", -1.25, 1.3 },
		{ "LegBR", 1.25, 1.3 },
	}) do
		local leg = b:limb(def[1], body, {
			shape = "Sphere",
			size = V(0.95, 1.2, 0.95),
			cf = V(def[2], 0.6, def[3]),
			joint = V(def[2], 1.15, def[3]),
			color = skin,
		})
		Bodies.claws(b, leg, V(def[2], 0.08, def[3] - 0.45), 0.35, 0.18)
	end
	b:limb("Tail", body, {
		shape = "Sphere",
		size = V(0.5, 0.45, 0.9),
		cf = V(0, 1.25, 2.0),
		joint = V(0, 1.3, 1.6),
		color = skin,
	})
	return b:finish()
end

----------------------------------------------------------------------
local function frostYeti(id)
	local fur = C(240, 246, 255)
	local face = C(150, 190, 235)
	local b, p = Bodies.brute(rigOpts(id, 3.3), {
		legH = 1.1,
		legW = 0.85,
		legD = 0.85,
		hipX = 0.5,
		body = V(2.4, 2.3, 1.8),
		head = V(1.6, 1.5, 1.4),
		headZ = -0.15,
		arm = V(0.85, 2.3, 0.85),
		skin = fur,
		torso = fur,
	})
	local hc = p.headC
	b:deco(p.head, { name = "Face", shape = "Sphere", size = V(1.25, 1.05, 0.5), cf = hc + V(0, -0.08, -0.5), color = face })
	b:eyes(p.head, hc + V(0, 0.12, -0.78), 0.55, 0.42, { brow = true, browColor = C(90, 120, 170) })
	b:deco(p.head, { name = "Mouth", shape = "Sphere", size = V(0.6, 0.22, 0.2), cf = hc + V(0, -0.33, -0.72), color = C(50, 50, 90) })
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, p.head, hc + V(sx * 0.18, -0.42, -0.74), V(0, 1, 0), 0.12, 0.2, 0.07, nil, {
			color = C(255, 255, 255),
			name = "Fang",
		})
		-- curled horns: outward then up
		local hb = hc + V(sx * 0.65, 0.45, 0.05)
		Bodies.spikeAt(b, p.head, hb, V(sx, 0.2, 0), 0.4, 0.55, 0.4, Vector3.yAxis, {
			color = C(175, 190, 210),
			cross = true,
			name = "Horn",
		})
		Bodies.spikeAt(b, p.head, hb + V(sx * 0.45, 0, 0), V(sx * 0.2, 1, 0.1), 0.3, 0.6, 0.3, nil, {
			color = C(175, 190, 210),
			cross = true,
			name = "HornTip",
		})
	end
	b:deco(p.body, { name = "BellyPatch", shape = "Sphere", size = V(1.6, 1.6, 0.6), cf = p.bodyC + V(0, -0.1, -0.68), color = face })
	for name, arm in pairs(p.arms) do
		local pos = arm.Position / b.s
		local sx = name == "ArmL" and -1 or 1
		b:deco(arm, { name = "Fist", shape = "Ball", size = V(1.15, 1.15, 1.15), cf = pos + V(0, -1.0, 0), color = fur })
		b:deco(arm, { name = "Palm", shape = "Sphere", size = V(0.7, 0.5, 0.3), cf = pos + V(0, -1.05, -0.5), color = face })
		-- icicles on the shoulders
		for k = -1, 1 do
			Bodies.spikeAt(b, arm, pos + V(sx * 0.1 + k * 0.22, 0.95, k * 0.15), V(sx * 0.3, 1, 0), 0.22, 0.55 - math.abs(k) * 0.15, 0.22, nil, {
				color = C(190, 240, 255),
				material = Enum.Material.Glass,
				transparency = 0.1,
				cross = true,
				name = "Icicle",
			})
		end
	end
	for _, leg in pairs(p.legs) do
		local pos = leg.Position / b.s
		b:deco(leg, { name = "Foot", shape = "Sphere", size = V(1.0, 0.45, 1.3), cf = V(pos.X, 0.22, -0.2), color = face })
	end
	local snow = emberEmitter(p.body, C(230, 245, 255), 6)
	snow.Name = "Snow"
	snow.EmissionDirection = Enum.NormalId.Bottom
	Rig.addLight(p.head, C(170, 220, 255), 0.8, 18)
	return b:finish()
end

----------------------------------------------------------------------
local function magmaDrake(id)
	local b, parts = Bodies.dragon(rigOpts(id, 4.6, "Dragon"), {
		main = C(72, 42, 38),
		mainMaterial = Enum.Material.Basalt,
		belly = C(255, 125, 30),
		bellyMaterial = Enum.Material.Neon,
		wing = C(160, 45, 25),
		horn = C(35, 25, 25),
		spike = C(255, 145, 40),
		spikeMaterial = Enum.Material.Neon,
		tailTip = C(255, 145, 40),
		tailTipMaterial = Enum.Material.Neon,
	}, { adult = true, eye = { white = C(255, 230, 150) } })
	-- glowing lava cracks on the flanks
	for _, sx in ipairs({ -1, 1 }) do
		for k, z in ipairs({ -0.35, 0.15, 0.6 }) do
			b:deco(parts.body, {
				name = "LavaCrack",
				size = V(0.06, 0.55 - k * 0.08, 0.1),
				cf = CFrame.new(sx * 0.9, 1.6, z) * CFrame.Angles(0.4 * k, 0, 0),
				color = C(255, 120, 30),
				material = Enum.Material.Neon,
			})
		end
	end
	Rig.addLight(parts.body, C(255, 120, 40), 2, 30)
	emberEmitter(parts.body, C(255, 140, 40), 12)
	return b:finish()
end

----------------------------------------------------------------------
local function mechRex(id)
	local cyan = C(0, 255, 220)
	local metal = C(150, 160, 175)
	local b, parts = Bodies.raptor(rigOpts(id, 4.5, "Biped"), {
		main = metal,
		mainMaterial = Enum.Material.Metal,
		belly = C(85, 90, 105),
		bellyMaterial = Enum.Material.DiamondPlate,
		foot = C(70, 75, 90),
		claw = C(230, 235, 240),
		eye = {
			white = cyan,
			whiteMaterial = Enum.Material.Neon,
			pupil = 0.45,
			brow = true,
			browColor = C(50, 55, 65),
			shine = false,
		},
	}, { headScale = 1.3, teeth = true, toothColor = C(230, 235, 240), toothMaterial = Enum.Material.Metal })
	local hc, hr = parts.headC, parts.headR
	-- antenna
	local top = V(0.25, Bodies.topY(hc, hr, 0.25, hc.Z + 0.3), hc.Z + 0.3)
	b:deco(parts.head, {
		name = "Antenna",
		shape = "Cylinder",
		size = V(0.7, 0.08, 0.08),
		cf = CFrame.new(top + V(0, 0.3, 0)) * Rig.CYL_UP,
		color = C(60, 65, 75),
	})
	b:deco(parts.head, {
		name = "AntennaLight",
		shape = "Ball",
		size = V(0.2, 0.2, 0.2),
		cf = top + V(0, 0.7, 0),
		color = C(255, 50, 60),
		material = Enum.Material.Neon,
	})
	-- back plates (seen from the side)
	for i, z in ipairs({ -0.5, 0.0, 0.5 }) do
		local y = Bodies.topY(parts.bodyC, parts.bodyR, 0, z)
		b:deco(parts.body, {
			name = "BackPlate",
			size = V(0.12, 0.55 + (i == 2 and 0.15 or 0), 0.4),
			cf = V(0, y + 0.15, z),
			color = C(90, 95, 110),
			material = Enum.Material.DiamondPlate,
		})
	end
	for _, sx in ipairs({ -1, 1 }) do
		for k, z in ipairs({ -0.35, 0.2, 0.75 }) do
			b:deco(parts.body, {
				name = "NeonStripe",
				size = V(0.06, 0.12, 0.45 - k * 0.05),
				cf = V(sx * 0.73, 1.9 + (k - 2) * 0.18, z),
				color = cyan,
				material = Enum.Material.Neon,
			})
		end
		-- glowing hip joints
		b:deco(parts.legs[sx < 0 and "LegL" or "LegR"], {
			name = "HipLight",
			shape = "Cylinder",
			size = V(0.08, 0.4, 0.4),
			cf = V(sx * 0.77, 1.35, 0.25),
			color = cyan,
			material = Enum.Material.Neon,
		})
	end
	b:deco(parts.body, {
		name = "Reactor",
		shape = "Ball",
		size = V(0.45, 0.45, 0.45),
		cf = V(0, 1.9, -0.92),
		color = cyan,
		material = Enum.Material.Neon,
	})
	for _, z in ipairs({ 2.4, 3.0 }) do
		b:deco(parts.tail2, {
			name = "TailRing",
			shape = "Cylinder",
			size = V(0.1, 0.52, 0.52),
			cf = CFrame.new(0, 2.12, z) * Rig.CYL_FWD,
			color = cyan,
			material = Enum.Material.Neon,
		})
	end
	Rig.addLight(parts.body, cyan, 1.5, 28)
	return b:finish()
end

----------------------------------------------------------------------
local function voidWyrm(id)
	local b = Rig.new({
		name = id,
		kind = "Guardian",
		contentId = id,
		rig = "Serpent",
		scale = 2.9,
		rootSize = V(2.4, 1.6, 2.4),
		hipHeight = 0.2,
	})
	local scale = C(55, 25, 90)
	local belly = C(130, 80, 190)
	local neon = C(235, 80, 255)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = V(3.4, 1.4, 3.4),
		cf = V(0, 0.7, 0.6),
		joint = V(0, 0.7, 0.6),
		color = scale,
	})
	b:deco(body, { name = "Coil", shape = "Sphere", size = V(2.6, 1.1, 2.6), cf = V(0, 1.6, 0.6), color = scale })
	for k = 0, 5 do
		local a = k * math.pi / 3
		Bodies.spikeAt(b, body, V(math.cos(a) * 1.15, 1.9, 0.6 + math.sin(a) * 1.15), V(math.cos(a) * 0.4, 1, math.sin(a) * 0.4), 0.4, 0.5, 0.12, nil, {
			color = neon,
			material = Enum.Material.Neon,
			name = "CoilSpine",
		})
	end
	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(1.0, 0.9, 2.2),
		cf = V(-1.3, 0.45, 2.6),
		joint = V(-0.9, 0.5, 1.8),
		color = scale,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.6, 0.5, 1.8),
		cf = V(-1.4, 0.3, 4.2),
		joint = V(-1.35, 0.35, 3.5),
		color = scale,
	})
	Bodies.spikeAt(b, tail2, V(-1.4, 0.35, 5.0), V(0, 0.2, 1), 0.7, 0.8, 0.12, Vector3.yAxis, {
		color = neon,
		material = Enum.Material.Neon,
		name = "TailBlade",
	})

	-- Head limb = the rearing neck (axis-aligned so Jaw / wing C0s stay rotation-free)
	local neck = b:limb("Head", body, {
		shape = "Sphere",
		size = V(1.25, 3.6, 1.25),
		cf = V(0, 3.3, 0.25),
		joint = V(0, 1.7, 0.35),
		color = scale,
	})
	b:deco(neck, { name = "NeckBelly", shape = "Sphere", size = V(0.9, 3.2, 0.6), cf = V(0, 3.2, -0.2), color = belly })
	b:deco(neck, {
		name = "UpperNeck",
		shape = "Sphere",
		size = V(1.0, 1.7, 1.0),
		cf = CFrame.new(0, 4.95, -0.15) * CFrame.Angles(-0.5, 0, 0),
		color = scale,
	})
	local hc, hr = V(0, 5.6, -0.85), V(0.9, 0.7, 1.1)
	b:deco(neck, { name = "HeadBall", shape = "Sphere", size = hr * 2, cf = hc, color = scale })
	b:deco(neck, { name = "Snout", shape = "Sphere", size = V(1.2, 0.7, 1.2), cf = V(0, 5.38, -1.75), color = scale })
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(neck, {
			name = "Nostril",
			shape = "Ball",
			size = V(0.14, 0.14, 0.14),
			cf = V(sx * 0.25, 5.55, -2.3),
			color = neon,
			material = Enum.Material.Neon,
		})
		Bodies.spikeAt(b, neck, V(sx * 0.5, 6.05, -0.6), V(sx * 0.45, 0.6, 1), 0.4, 1.3, 0.4, nil, {
			color = C(30, 15, 45),
			cross = true,
			name = "Horn",
		})
		for _, x in ipairs({ 0.18, 0.42 }) do
			Bodies.spikeAt(b, neck, V(sx * x, 5.05, -2.05), V(0, -1, 0), 0.13, 0.26, 0.08, nil, {
				color = C(250, 240, 255),
				name = "Tooth",
			})
		end
	end
	Bodies.eyesOn(b, neck, hc, hr, 0.22, 0.95, 0.5, {
		pupilColor = neon,
		pupilMaterial = Enum.Material.Neon,
		brow = true,
		browColor = C(20, 8, 30),
	})
	b:limb("Jaw", neck, {
		shape = "Sphere",
		size = V(1.1, 0.35, 1.5),
		cf = V(0, 4.98, -1.5),
		joint = V(0, 5.12, -0.8),
		color = belly,
	})
	-- spines down the back of the neck
	for i, y in ipairs({ 2.2, 2.9, 3.6, 4.3 }) do
		Bodies.spikeAt(b, neck, V(0, y, 0.8), V(0, 0.4, 1), 0.5, 0.75 - i * 0.05, 0.12, Vector3.yAxis, {
			color = neon,
			material = Enum.Material.Neon,
			name = "Spine",
		})
	end
	local wo = {
		membrane = C(40, 15, 70),
		bone = neon,
		boneMaterial = Enum.Material.Neon,
		claw = neon,
		thickness = 0.1,
		boneThickness = 0.14,
	}
	Bodies.wing(b, neck, "WingL", -1, V(-0.55, 3.6, 0.45), 2.6, 1.8, 0.4, wo)
	Bodies.wing(b, neck, "WingR", 1, V(0.55, 3.6, 0.45), 2.6, 1.8, 0.4, wo)

	Rig.addLight(neck, neon, 2, 30)
	Rig.addSparkles(body, neon, 10, 1.2)
	return b:finish()
end

local BUILDERS = {
	MossTurtle = mossTurtle,
	FrostYeti = frostYeti,
	MagmaDrake = magmaDrake,
	MechRex = mechRex,
	VoidWyrm = voidWyrm,
}

function Guardians.build(guardianId: string): Model
	local fn = BUILDERS[guardianId]
	if not fn then
		warn(("[Models.Guardian] unknown guardian id %q, using MossTurtle"):format(tostring(guardianId)))
		fn = mossTurtle
	end
	return fn(guardianId)
end

return Guardians
