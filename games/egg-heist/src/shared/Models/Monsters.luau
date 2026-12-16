--!nonstrict
-- Monsters: invading wave monsters (0.8-2x player height). Rarity attribute from Config.Monsters.

local Config = require(script.Parent.Parent.Config)
local Rig = require(script.Parent.Rig)
local Bodies = require(script.Parent.Bodies)

local V = Vector3.new
local C = Color3.fromRGB

local Monsters = {}

local function rigOpts(id, scale)
	local def = Config.Monsters[id]
	return {
		name = id,
		kind = "Monster",
		contentId = id,
		rarity = def and def.rarity or nil,
		scale = scale or 1,
	}
end

-- cylinder from a to b
local function rod(b, parent, a: Vector3, c: Vector3, d: number, o)
	local dir = c - a
	local mid = (a + c) / 2
	o.shape = "Cylinder"
	o.size = V(dir.Magnitude, d, d)
	o.cf = CFrame.lookAt(mid, mid + dir) * Rig.CYL_FWD
	return b:deco(parent, o)
end
Monsters.rod = rod

----------------------------------------------------------------------
local function goblinGrunt(id)
	local skin = C(125, 195, 75)
	local b, p = Bodies.brute(rigOpts(id, 1.05), {
		legH = 1.1,
		legW = 0.6,
		legD = 0.65,
		hipX = 0.4,
		body = V(1.7, 1.7, 1.3),
		head = V(1.9, 1.7, 1.6),
		arm = V(0.5, 1.5, 0.5),
		skin = skin,
		torso = C(135, 88, 52),
		legColor = C(95, 65, 42),
		armColor = skin,
	})
	local hc, hr = p.headC, V(0.95, 0.85, 0.8)
	Bodies.eyesOn(b, p.head, hc, hr, 0.18, 0.72, 0.55, { brow = true, pupil = 0.5 })
	b:deco(p.head, {
		name = "Nose",
		shape = "Sphere",
		size = V(0.42, 0.38, 0.5),
		cf = hc + V(0, -0.12, -0.8),
		color = C(100, 170, 60),
	})
	b:deco(p.head, {
		name = "Mouth",
		shape = "Sphere",
		size = V(0.75, 0.18, 0.2),
		cf = hc + V(0, -0.45, -0.68),
		color = C(60, 25, 25),
	})
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, p.head, hc + V(sx * 0.82, 0.12, 0.05), V(sx, 0.35, 0.15), 0.55, 0.85, 0.12, Vector3.yAxis, {
			color = skin,
			name = "Ear",
		})
		Bodies.spikeAt(b, p.head, hc + V(sx * 0.22, -0.5, -0.66), V(0, 1, 0), 0.14, 0.22, 0.08, nil, {
			color = C(255, 250, 230),
			name = "Tusk",
		})
	end
	b:deco(p.body, {
		name = "Belt",
		size = V(1.65, 0.25, 1.28),
		cf = p.bodyC + V(0, -0.35, 0),
		color = C(60, 40, 30),
	})
	b:deco(p.body, {
		name = "Buckle",
		size = V(0.35, 0.3, 0.1),
		cf = p.bodyC + V(0, -0.35, -0.65),
		color = C(240, 200, 70),
	})
	-- wooden club in the right hand, held up and forward
	local arm = p.arms.ArmR
	local hand = arm.Position / b.s + V(0, -0.65, 0)
	rod(b, arm, hand + V(0, -0.1, 0.1), hand + V(0, 0.55, -1.0), 0.22, { name = "ClubHandle", color = C(120, 80, 45) })
	b:deco(arm, {
		name = "ClubHead",
		shape = "Sphere",
		size = V(0.6, 0.6, 0.85),
		cf = CFrame.lookAt(hand + V(0, 0.75, -1.3), hand + V(0, 1.3, -2.3)),
		color = C(140, 95, 55),
	})
	return b:finish()
end

----------------------------------------------------------------------
local function boneBat(id)
	local b = Rig.new({
		name = id,
		kind = "Monster",
		contentId = id,
		rarity = "Common",
		rig = "Flyer",
		rootSize = V(1.2, 1.0, 1.2),
		hipHeight = 3.2,
	})
	local fur = C(85, 60, 110)
	local bone = C(238, 232, 215)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = V(1.3, 1.3, 1.2),
		cf = V(0, 3.7, 0.2),
		joint = V(0, 3.7, 0.2),
		color = fur,
	})
	for k = 0, 2 do
		b:deco(body, {
			name = "Rib",
			size = V(1.05 - k * 0.15, 0.1, 0.2),
			cf = V(0, 3.85 - k * 0.28, -0.42),
			color = bone,
		})
	end
	local hc, hr = V(0, 4.6, -0.3), V(0.75, 0.68, 0.68)
	local head = b:limb("Head", body, {
		shape = "Sphere",
		size = hr * 2,
		cf = hc,
		joint = V(0, 4.15, -0.1),
		color = bone,
	})
	b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(0.85, 0.28, 0.7),
		cf = V(0, 4.02, -0.55),
		joint = V(0, 4.15, -0.25),
		color = bone,
	})
	Bodies.eyesOn(b, head, hc, hr, 0.1, 0.62, 0.5, {
		pupilColor = C(255, 40, 60),
		pupilMaterial = Enum.Material.Neon,
		brow = true,
		browColor = C(60, 40, 70),
	})
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, head, hc + V(sx * 0.42, 0.45, 0.05), V(sx * 0.35, 1, 0), 0.45, 0.7, 0.12, nil, {
			color = fur,
			name = "Ear",
		})
		Bodies.spikeAt(b, head, hc + V(sx * 0.16, -0.42, -0.55), V(0, -1, 0), 0.12, 0.25, 0.08, nil, {
			color = C(255, 255, 255),
			name = "Fang",
		})
		b:limb(sx < 0 and "LegL" or "LegR", body, {
			shape = "Sphere",
			size = V(0.22, 0.55, 0.22),
			cf = V(sx * 0.3, 2.95, 0.35),
			joint = V(sx * 0.3, 3.2, 0.35),
			color = bone,
		})
	end
	local wo = {
		membrane = C(70, 40, 95),
		bone = bone,
		claw = bone,
		thickness = 0.1,
		boneThickness = 0.14,
	}
	Bodies.wing(b, body, "WingL", -1, V(-0.5, 3.9, 0.2), 2.3, 1.25, 0.1, wo)
	Bodies.wing(b, body, "WingR", 1, V(0.5, 3.9, 0.2), 2.3, 1.25, 0.1, wo)
	return b:finish()
end

----------------------------------------------------------------------
local function slimeBlob(id)
	local b = Rig.new({
		name = id,
		kind = "Monster",
		contentId = id,
		rarity = "Uncommon",
		rig = "Blob",
		scale = 1.3,
		rootSize = V(2.0, 1.6, 2.0),
		hipHeight = 0.3,
	})
	local green = C(90, 225, 110)
	local bc, br = V(0, 1.3, 0), V(1.6, 1.3, 1.6)
	-- Body is an ellipsoid SpecialMesh (squash & stretch: animate Body.Mesh.Scale); pivot at its base.
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = br * 2,
		cf = bc,
		joint = V(0, 0.05, 0),
		color = green,
		transparency = 0.25,
		reflectance = 0.1,
	})
	local mesh = body:FindFirstChildOfClass("SpecialMesh")
	if mesh then
		mesh.Name = "Mesh"
	end
	b:deco(body, {
		name = "Core",
		shape = "Ball",
		size = V(1.1, 1.1, 1.1),
		cf = V(0.1, 1.0, 0.35),
		color = C(40, 140, 60),
	})
	for k, pos in ipairs({ V(-0.7, 0.7, 0.4), V(0.8, 1.5, 0.5), V(-0.3, 1.9, 0.6) }) do
		local d = 0.25 + k * 0.05
		b:deco(body, {
			name = "Bubble",
			shape = "Ball",
			size = V(d, d, d),
			cf = pos,
			color = C(200, 255, 200),
			transparency = 0.3,
		})
	end
	b:deco(body, {
		name = "Drip",
		shape = "Ball",
		size = V(0.7, 0.7, 0.7),
		cf = V(0.1, 2.55, 0.15),
		color = green,
		transparency = 0.25,
	})
	Bodies.eyesOn(b, body, bc, br, 0.35, 1.0, 0.75, { pupil = 0.5 })
	b:deco(body, {
		name = "Mouth",
		shape = "Sphere",
		size = V(0.8, 0.22, 0.2),
		cf = V(0, 1.02, -1.55),
		color = C(30, 80, 40),
	})
	return b:finish()
end

----------------------------------------------------------------------
local function shadowWolf(id)
	local b = Rig.new({
		name = id,
		kind = "Monster",
		contentId = id,
		rarity = "Rare",
		rig = "Quadruped",
		scale = 1.15,
		rootSize = V(1.4, 1.2, 2.6),
		hipHeight = 1.6,
	})
	local fur = C(48, 32, 75)
	local fur2 = C(80, 58, 120)
	local glow = C(200, 110, 255)
	local bc, br = V(0, 2.2, 0.2), V(0.85, 0.8, 1.6)
	local body = b:limb("Body", b.root, { shape = "Sphere", size = br * 2, cf = bc, joint = bc, color = fur })
	b:deco(body, { name = "Chest", shape = "Sphere", size = V(1.5, 1.5, 1.4), cf = V(0, 2.25, -0.9), color = fur2 })
	for i, z in ipairs({ -0.7, -0.15, 0.4, 0.95 }) do
		local y = Bodies.topY(bc, br, 0, z)
		Bodies.spikeAt(b, body, V(0, y - 0.1, z), V(0, 1, 0.6), 0.45, 0.65 - i * 0.07, 0.14, Vector3.zAxis, {
			color = C(30, 20, 50),
			name = "Mane",
		})
	end
	local hc, hr = V(0, 3.0, -1.75), V(0.7, 0.65, 0.75)
	local head = b:limb("Head", body, { shape = "Sphere", size = hr * 2, cf = hc, joint = V(0, 2.65, -1.2), color = fur })
	b:deco(head, { name = "Snout", shape = "Sphere", size = V(0.72, 0.55, 1.0), cf = V(0, 2.7, -2.5), color = fur2 })
	b:deco(head, { name = "Nose", shape = "Ball", size = V(0.25, 0.25, 0.25), cf = V(0, 2.85, -2.98), color = Rig.BLACK })
	b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(0.62, 0.24, 0.9),
		cf = V(0, 2.42, -2.35),
		joint = V(0, 2.55, -1.95),
		color = fur2,
	})
	Bodies.eyesOn(b, head, hc, hr, 0.25, 0.72, 0.48, {
		white = glow,
		whiteMaterial = Enum.Material.Neon,
		brow = true,
		browColor = C(20, 10, 30),
		shine = false,
	})
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, head, V(sx * 0.38, 3.45, -1.55), V(sx * 0.25, 1, 0.15), 0.42, 0.62, 0.14, nil, {
			color = fur,
			name = "Ear",
		})
		Bodies.spikeAt(b, head, V(sx * 0.18, 2.5, -2.82), V(0, -1, 0), 0.12, 0.22, 0.08, nil, {
			color = C(255, 255, 255),
			name = "Fang",
		})
	end
	for _, def in ipairs({
		{ "LegFL", -0.5, -0.85 },
		{ "LegFR", 0.5, -0.85 },
		{ "LegBL", -0.55, 1.05 },
		{ "LegBR", 0.55, 1.05 },
	}) do
		local leg = b:limb(def[1], body, {
			shape = "Sphere",
			size = V(0.5, 1.75, 0.55),
			cf = V(def[2], 0.875, def[3]),
			joint = V(def[2], 1.7, def[3]),
			color = fur,
		})
		Bodies.claws(b, leg, V(def[2], 0.07, def[3] - 0.26), 0.2, 0.13, C(30, 20, 40))
	end
	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(0.55, 0.55, 1.5),
		cf = V(0, 2.6, 2.3),
		joint = V(0, 2.45, 1.65),
		color = fur,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.45, 0.45, 1.2),
		cf = V(0, 2.8, 3.45),
		joint = V(0, 2.7, 2.95),
		color = fur2,
	})
	b:deco(tail2, {
		name = "TailWisp",
		shape = "Ball",
		size = V(0.4, 0.4, 0.4),
		cf = V(0, 2.85, 4.05),
		color = glow,
		material = Enum.Material.Neon,
	})
	Rig.addLight(head, glow, 0.8, 8)
	return b:finish()
end

----------------------------------------------------------------------
local function crystalGolem(id)
	local rock = C(110, 120, 140)
	local crystal = C(110, 235, 255)
	local b, p = Bodies.brute(rigOpts(id, 2.0), {
		legH = 1.0,
		legW = 0.9,
		legD = 0.9,
		hipX = 0.55,
		body = V(2.4, 2.0, 1.6),
		head = V(1.3, 1.1, 1.1),
		headZ = -0.25,
		arm = V(0.85, 2.2, 0.85),
		bodyShape = "Block",
		headShape = "Block",
		armShape = "Block",
		legShape = "Block",
		skin = rock,
		torso = rock,
		legColor = C(95, 105, 125),
		material = Enum.Material.Slate,
	})
	b.model:SetAttribute("Rig", "Biped")
	local hc = p.headC
	b:eyes(p.head, hc + V(0, 0.1, -0.56), 0.55, 0.36, {
		white = crystal,
		whiteMaterial = Enum.Material.Neon,
		pupil = 0.45,
		shine = false,
	})
	b:deco(p.head, { name = "Brow", size = V(1.2, 0.18, 0.3), cf = hc + V(0, 0.38, -0.52), color = C(80, 88, 105) })
	b:deco(p.head, { name = "Mouth", size = V(0.6, 0.1, 0.1), cf = hc + V(0, -0.28, -0.56), color = C(40, 45, 55) })
	-- fists
	for name, arm in pairs(p.arms) do
		local pos = arm.Position / b.s
		b:deco(arm, {
			name = "Fist",
			size = V(1.15, 0.9, 1.15),
			cf = pos + V(0, -1.05, 0),
			color = C(95, 105, 125),
			material = Enum.Material.Slate,
		})
		local sx = name == "ArmL" and -1 or 1
		Bodies.spikeAt(b, arm, pos + V(sx * 0.1, 0.95, 0), V(sx * 0.4, 1, 0.1), 0.45, 0.85, 0.45, nil, {
			color = crystal,
			material = Enum.Material.Neon,
			cross = true,
			name = "Crystal",
		})
	end
	-- back crystals
	for i, def in ipairs({ { -0.6, 0.3 }, { 0.1, 0.5 }, { 0.7, 0.2 } }) do
		Bodies.spikeAt(
			b,
			p.body,
			V(def[1], p.bodyTop - 0.3, 0.6),
			V(def[1] * 0.5, 1, 0.5),
			0.5,
			0.9 + def[2] + (i == 2 and 0.3 or 0),
			0.5,
			nil,
			{ color = crystal, material = Enum.Material.Glass, transparency = 0.15, cross = true, name = "Crystal" }
		)
	end
	b:deco(p.body, {
		name = "ChestGem",
		shape = "Ball",
		size = V(0.5, 0.5, 0.5),
		cf = p.bodyC + V(0, 0.2, -0.78),
		color = crystal,
		material = Enum.Material.Neon,
	})
	Rig.addLight(p.body, crystal, 1.2, 14)
	return b:finish()
end

----------------------------------------------------------------------
local function hydraling(id)
	local b = Rig.new({
		name = id,
		kind = "Monster",
		contentId = id,
		rarity = "Legendary",
		rig = "Serpent",
		scale = 1.35,
		rootSize = V(2.0, 1.2, 2.0),
		hipHeight = 0.3,
	})
	local scale = C(40, 170, 160)
	local belly = C(235, 225, 150)
	local fin = C(255, 120, 90)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = V(3.0, 1.5, 3.0),
		cf = V(0, 0.75, 0.2),
		joint = V(0, 0.75, 0.2),
		color = scale,
	})
	b:deco(body, { name = "Coil", shape = "Sphere", size = V(2.2, 1.0, 2.2), cf = V(0, 1.55, 0.3), color = scale })
	b:deco(body, { name = "BellyBand", shape = "Sphere", size = V(2.1, 1.2, 1.0), cf = V(0, 0.9, -1.0), color = belly })
	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(1.0, 0.9, 2.0),
		cf = V(0.8, 0.45, 2.1),
		joint = V(0.6, 0.5, 1.3),
		color = scale,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.6, 0.55, 1.5),
		cf = V(0.8, 0.32, 3.6),
		joint = V(0.8, 0.38, 3.0),
		color = scale,
	})
	Bodies.spikeAt(b, tail2, V(0.8, 0.4, 4.2), V(0, 0.3, 1), 0.7, 0.6, 0.1, Vector3.yAxis, { color = fin, name = "TailFin" })

	local function headBall(neck, hc: Vector3, k: number, withJaw: boolean)
		local hr = V(0.65, 0.55, 0.75) * k
		b:deco(neck, { name = "HeadBall", shape = "Sphere", size = hr * 2, cf = hc, color = scale })
		b:deco(neck, {
			name = "Snout",
			shape = "Sphere",
			size = V(0.8, 0.45, 0.7) * k,
			cf = hc + V(0, -0.1, -0.55) * k,
			color = scale,
		})
		if not withJaw then
			b:deco(neck, {
				name = "LowerJaw",
				shape = "Sphere",
				size = V(0.7, 0.22, 0.8) * k,
				cf = hc + V(0, -0.42, -0.4) * k,
				color = belly,
			})
		end
		Bodies.eyesOn(b, neck, hc, hr, 0.18 * k, 0.6 * k, 0.42 * k, { brow = true })
		Bodies.spikeAt(b, neck, hc + V(0, hr.Y - 0.1, 0.1), V(0, 1, 0.7), 0.6 * k, 0.6 * k, 0.1, Vector3.zAxis, {
			color = fin,
			name = "HeadFin",
		})
		for _, sx in ipairs({ -1, 1 }) do
			Bodies.spikeAt(b, neck, hc + V(sx * 0.15, -0.3, -0.85) * k, V(0, -1, 0), 0.1 * k, 0.18 * k, 0.06, nil, {
				color = C(255, 255, 255),
				name = "Fang",
			})
		end
	end

	-- center head (axis-aligned neck so the Jaw C0 stays rotation-free)
	local neck = b:limb("Head", body, {
		shape = "Sphere",
		size = V(0.8, 2.6, 0.8),
		cf = V(0, 3.0, 0.1),
		joint = V(0, 1.8, 0.1),
		color = scale,
	})
	local hcC = V(0, 4.4, -0.35)
	headBall(neck, hcC, 1, true)
	b:limb("Jaw", neck, {
		shape = "Sphere",
		size = V(0.8, 0.25, 0.9),
		cf = hcC + V(0, -0.42, -0.35),
		joint = hcC + V(0, -0.3, 0.2),
		color = belly,
	})
	-- side heads (HeadL / HeadR)
	for _, sx in ipairs({ -1, 1 }) do
		local base = V(sx * 0.9, 1.55, 0.25)
		local neckCF = CFrame.new(base) * CFrame.Angles(0, 0, -sx * 0.45)
		local side = b:limb(sx < 0 and "HeadL" or "HeadR", body, {
			shape = "Sphere",
			size = V(0.65, 2.3, 0.65),
			cf = neckCF * CFrame.new(0, 1.1, 0),
			joint = base,
			color = scale,
		})
		local top = (neckCF * CFrame.new(0, 2.15, 0)).Position
		headBall(side, top + V(0, 0.1, -0.3), 0.82, false)
	end
	return b:finish()
end

local BUILDERS = {
	GoblinGrunt = goblinGrunt,
	BoneBat = boneBat,
	SlimeBlob = slimeBlob,
	ShadowWolf = shadowWolf,
	CrystalGolem = crystalGolem,
	Hydraling = hydraling,
}

function Monsters.build(monsterId: string): Model
	local fn = BUILDERS[monsterId]
	if not fn then
		warn(("[Models.Monster] unknown monster id %q, using GoblinGrunt"):format(tostring(monsterId)))
		fn = goblinGrunt
	end
	return fn(monsterId)
end

return Monsters
