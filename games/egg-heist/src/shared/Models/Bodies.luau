--!nonstrict
-- Bodies: reusable body plans (dragon, quadruped dino, raptor, brute biped) + small helpers.
-- Every plan creates its own Rig builder, builds the base body and returns (builder, parts)
-- so callers can add themed features before calling builder:finish().
--
-- Rule kept everywhere: any limb that has child limbs (Body, Head, Tail) is axis-aligned, so
-- every Motor6D.C0 is rotation-free and sits at the real pivot (neck base, hip, shoulder...).

local Rig = require(script.Parent.Rig)

local V = Vector3.new
local Bodies = {}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------

-- y of the top surface of an ellipsoid (center c, radii r) at (x, z); nil if outside
function Bodies.topY(c: Vector3, r: Vector3, x: number, z: number): number
	local k = 1 - ((x - c.X) / r.X) ^ 2 - ((z - c.Z) / r.Z) ^ 2
	return c.Y + r.Y * math.sqrt(math.max(k, 0))
end

-- CFrame whose UpVector = dir; the spike triangle lies in the plane of dir and `hint`
-- (hint X = triangle seen from the front, hint Z = seen from the side).
function Bodies.aim(pos: Vector3, dir: Vector3, hint: Vector3?): CFrame
	dir = dir.Unit
	local h = hint or Vector3.xAxis
	local r = h - dir * h:Dot(dir)
	if r.Magnitude < 1e-3 then
		r = Vector3.zAxis - dir * dir.Z
		if r.Magnitude < 1e-3 then
			r = Vector3.xAxis - dir * dir.X
		end
	end
	return CFrame.fromMatrix(pos, r.Unit, dir)
end

-- spike whose base center is `base`, pointing along `dir`
function Bodies.spikeAt(b, parent, base: Vector3, dir: Vector3, w: number, h: number, d: number, hint: Vector3?, o)
	local cf = Bodies.aim(base + dir.Unit * (h / 2), dir, hint)
	b:spike(parent, cf, w, h, d, o)
end

-- big eyes on the front of an ellipsoid head (center c, radii r), dy above the center
function Bodies.eyesOn(b, head, c: Vector3, r: Vector3, dy: number, spacing: number, d: number, o)
	local x = spacing / 2
	local k = 1 - (x / r.X) ^ 2 - (dy / r.Y) ^ 2
	local z = c.Z - r.Z * math.sqrt(math.max(k, 0.05))
	b:eyes(head, V(c.X, c.Y + dy, z + d * 0.12), spacing, d, o)
end

-- triangular membrane wing (rig limb) + leading-edge bone + claw.
-- side -1 = left (-X), +1 = right. Joint at the shoulder.
function Bodies.wing(b, parent, name: string, side: number, shoulder: Vector3, L: number, H: number, tilt: number, o)
	local W = CFrame.new(shoulder) * CFrame.Angles(tilt, 0, 0)
	local mid = W * CFrame.new(side * L / 2, H / 2, 0)
	local mem = b:limb(name, parent, {
		shape = "Wedge",
		size = V(o.thickness or 0.08, H, L),
		cf = mid * CFrame.Angles(0, side * math.pi / 2, 0),
		joint = shoulder,
		color = o.membrane,
		material = o.membraneMaterial,
		transparency = o.membraneTransparency,
	})
	local len = math.sqrt(L * L + H * H)
	local ang = math.atan2(H, side * L)
	local bt = o.boneThickness or 0.16
	b:deco(mem, {
		name = "WingBone",
		size = V(len, bt, bt),
		cf = mid * CFrame.Angles(0, 0, ang),
		color = o.bone,
		material = o.boneMaterial,
	})
	b:deco(mem, {
		name = "WingClaw",
		shape = "Ball",
		size = V(bt * 1.6, bt * 1.6, bt * 1.6),
		cf = (W * CFrame.new(side * L, H, 0)).Position,
		color = o.claw or o.bone,
		material = o.boneMaterial,
	})
	-- lower finger bone for a bat-wing read
	b:deco(mem, {
		name = "WingBone2",
		size = V(L * 0.95, bt * 0.7, bt * 0.7),
		cf = W * CFrame.new(side * L * 0.5, H * 0.02, 0),
		color = o.bone,
		material = o.boneMaterial,
	})
	return mem
end

local function claws(b, leg, footFront: Vector3, spacing: number, d: number, color)
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(leg, {
			name = "Claw",
			shape = "Ball",
			size = V(d, d, d),
			cf = footFront + V(sx * spacing / 2, 0, 0),
			color = color or Color3.fromRGB(250, 245, 230),
		})
	end
end
Bodies.claws = claws

----------------------------------------------------------------------
-- Dragon (baby or adult). ~3.6 studs tall at scale 1.
-- pal: main, belly, wing, horn, spike, (mainMaterial, bellyMaterial, wingMaterial,
--      wingTransparency, bone, boneMaterial, spikeMaterial, spikeTransparency, tailTip)
-- opt: adult, teeth, crystals, eye (Rig:eyes options), gem (Color3), gemNeon
----------------------------------------------------------------------
function Bodies.dragon(rigOpts, pal, opt)
	opt = opt or {}
	rigOpts.rootSize = V(1.5, 1.1, 2)
	rigOpts.hipHeight = 0.85
	rigOpts.rig = rigOpts.rig or "Dragon"
	local b = Rig.new(rigOpts)
	local adult = opt.adult == true

	local bodyC, bodyR = V(0, 1.45, 0.05), V(0.95, 0.85, 1.15)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = bodyR * 2,
		cf = bodyC,
		joint = bodyC,
		color = pal.main,
		material = pal.mainMaterial,
	})
	b:deco(body, {
		name = "Belly",
		shape = "Sphere",
		size = V(1.5, 1.35, 1.7),
		cf = V(0, 1.3, -0.3),
		color = pal.belly,
		material = pal.bellyMaterial,
	})

	local headC, headR = V(0, 2.55, -1.05), V(0.85, 0.775, 0.775)
	local head = b:limb("Head", body, {
		shape = "Sphere",
		size = headR * 2,
		cf = headC,
		joint = V(0, 2.0, -0.75),
		color = pal.main,
		material = pal.mainMaterial,
	})
	b:deco(head, {
		name = "Snout",
		shape = "Sphere",
		size = V(1.05, 0.66, 0.95),
		cf = V(0, 2.22, -1.75),
		color = pal.main,
		material = pal.mainMaterial,
	})
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(head, {
			name = "Nostril",
			shape = "Ball",
			size = V(0.13, 0.13, 0.13),
			cf = V(sx * 0.2, 2.4, -2.13),
			color = Rig.BLACK,
		})
	end
	local jaw = b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(0.95, 0.32, 0.85),
		cf = V(0, 1.96, -1.65),
		joint = V(0, 2.08, -1.25),
		color = pal.belly,
		material = pal.bellyMaterial,
	})
	if adult or opt.teeth then
		local n = adult and { -0.3, -0.1, 0.1, 0.3 } or { -0.22, 0.22 }
		for _, x in ipairs(n) do
			Bodies.spikeAt(b, head, V(x, 2.0, -2.0), V(0, -1, 0), 0.14, adult and 0.22 or 0.16, 0.08, nil, {
				color = Color3.fromRGB(255, 250, 235),
				name = "Tooth",
			})
		end
	end

	local eyeOpts = opt.eye or {}
	if adult then
		eyeOpts.brow = true
		eyeOpts.pupil = eyeOpts.pupil or 0.5
	end
	Bodies.eyesOn(b, head, headC, headR, 0.27, 0.8, adult and 0.46 or 0.6, eyeOpts)

	-- horns
	local hornH = adult and 1.05 or 0.6
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, head, V(sx * 0.42, 3.08, -0.85), V(sx * 0.3, 1, 0.6), 0.3, hornH, 0.3, nil, {
			color = pal.horn,
			material = pal.hornMaterial,
			cross = true,
			name = "Horn",
		})
	end
	if opt.gem then
		b:deco(head, {
			name = "Gem",
			shape = "Ball",
			size = V(0.26, 0.26, 0.26),
			cf = V(0, 3.05, -1.6),
			color = opt.gem,
			material = opt.gemNeon and Enum.Material.Neon or Enum.Material.SmoothPlastic,
		})
	end

	-- back spikes / crystals
	local spikeZ = adult and { -0.45, -0.05, 0.35, 0.75 } or { -0.3, 0.2, 0.7 }
	for i, z in ipairs(spikeZ) do
		local y = Bodies.topY(bodyC, bodyR, 0, z)
		local h = (opt.crystals and 0.65 or 0.48) * (adult and 1.3 or 1) * (i == 2 and 1.15 or 1)
		Bodies.spikeAt(b, body, V(0, y - 0.08, z), V(0, 1, opt.crystals and 0.05 or 0.35), 0.45, h, 0.16, Vector3.zAxis, {
			color = pal.spike,
			material = pal.spikeMaterial,
			transparency = pal.spikeTransparency,
			cross = opt.crystals,
			name = "BackSpike",
		})
	end

	-- wings
	local wingO = {
		membrane = pal.wing,
		membraneMaterial = pal.wingMaterial,
		membraneTransparency = pal.wingTransparency,
		bone = pal.bone or pal.main,
		boneMaterial = pal.boneMaterial or pal.mainMaterial,
		claw = pal.horn,
	}
	local L, H = adult and 2.1 or 1.5, adult and 1.55 or 1.15
	local wingL = Bodies.wing(b, body, "WingL", -1, V(-0.55, 2.1, 0.15), L, H, 0.35, wingO)
	local wingR = Bodies.wing(b, body, "WingR", 1, V(0.55, 2.1, 0.15), L, H, 0.35, wingO)

	-- tail
	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(0.72, 0.66, 1.4),
		cf = V(0, 1.15, 1.45),
		joint = V(0, 1.25, 0.95),
		color = pal.main,
		material = pal.mainMaterial,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.46, 0.42, 1.2),
		cf = V(0, 0.98, 2.4),
		joint = V(0, 1.03, 1.95),
		color = pal.main,
		material = pal.mainMaterial,
	})
	Bodies.spikeAt(b, tail2, V(0, 0.98, 2.88), V(0, 0.15, 1), 0.55, 0.55, 0.14, Vector3.yAxis, {
		color = pal.tailTip or pal.spike,
		material = pal.tailTipMaterial or pal.spikeMaterial,
		name = "TailTip",
	})

	-- legs
	local legs = {}
	for _, def in ipairs({
		{ "LegFL", -0.55, -0.55 },
		{ "LegFR", 0.55, -0.55 },
		{ "LegBL", -0.6, 0.6 },
		{ "LegBR", 0.6, 0.6 },
	}) do
		local leg = b:limb(def[1], body, {
			shape = "Sphere",
			size = V(0.6, 0.95, 0.66),
			cf = V(def[2], 0.475, def[3]),
			joint = V(def[2], 0.92, def[3]),
			color = pal.main,
			material = pal.mainMaterial,
		})
		if def[3] < 0 then
			claws(b, leg, V(def[2], 0.08, def[3] - 0.3), 0.24, 0.15)
		end
		legs[def[1]] = leg
	end

	return b,
		{
			body = body,
			head = head,
			jaw = jaw,
			tail = tail,
			tail2 = tail2,
			wingL = wingL,
			wingR = wingR,
			legs = legs,
			bodyC = bodyC,
			bodyR = bodyR,
			headC = headC,
			headR = headR,
		}
end

----------------------------------------------------------------------
-- Quadruped dino (stego / trike babies). ~3 studs tall at scale 1.
-- pal: main, belly, (mainMaterial)
----------------------------------------------------------------------
function Bodies.quadDino(rigOpts, pal)
	rigOpts.rootSize = V(1.6, 1.1, 2.2)
	rigOpts.hipHeight = 0.85
	rigOpts.rig = rigOpts.rig or "Quadruped"
	local b = Rig.new(rigOpts)

	local bodyC, bodyR = V(0, 1.45, 0.1), V(1.05, 0.8, 1.35)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = bodyR * 2,
		cf = bodyC,
		joint = bodyC,
		color = pal.main,
		material = pal.mainMaterial,
	})
	b:deco(body, {
		name = "Belly",
		shape = "Sphere",
		size = V(1.7, 1.2, 2.0),
		cf = V(0, 1.25, -0.15),
		color = pal.belly,
	})
	local headC, headR = V(0, 2.05, -1.65), V(0.775, 0.675, 0.8)
	local head = b:limb("Head", body, {
		shape = "Sphere",
		size = headR * 2,
		cf = headC,
		joint = V(0, 1.8, -1.05),
		color = pal.main,
		material = pal.mainMaterial,
	})
	b:deco(head, {
		name = "Snout",
		shape = "Sphere",
		size = V(1.1, 0.7, 0.8),
		cf = V(0, 1.75, -2.3),
		color = pal.main,
		material = pal.mainMaterial,
	})
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(head, {
			name = "Nostril",
			shape = "Ball",
			size = V(0.13, 0.13, 0.13),
			cf = V(sx * 0.2, 1.86, -2.64),
			color = Rig.BLACK,
		})
	end
	local jaw = b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(1.0, 0.3, 0.85),
		cf = V(0, 1.47, -2.05),
		joint = V(0, 1.6, -1.6),
		color = pal.belly,
	})
	Bodies.eyesOn(b, head, headC, headR, 0.24, 0.8, 0.58, pal.eye)

	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(0.85, 0.8, 1.5),
		cf = V(0, 1.35, 1.75),
		joint = V(0, 1.45, 1.2),
		color = pal.main,
		material = pal.mainMaterial,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.5, 0.48, 1.3),
		cf = V(0, 1.2, 2.8),
		joint = V(0, 1.28, 2.35),
		color = pal.main,
		material = pal.mainMaterial,
	})

	local legs = {}
	for _, def in ipairs({
		{ "LegFL", -0.65, -0.65 },
		{ "LegFR", 0.65, -0.65 },
		{ "LegBL", -0.7, 0.75 },
		{ "LegBR", 0.7, 0.75 },
	}) do
		local leg = b:limb(def[1], body, {
			shape = "Sphere",
			size = V(0.75, 0.95, 0.8),
			cf = V(def[2], 0.475, def[3]),
			joint = V(def[2], 0.92, def[3]),
			color = pal.main,
			material = pal.mainMaterial,
		})
		if def[3] < 0 then
			claws(b, leg, V(def[2], 0.08, def[3] - 0.36), 0.3, 0.17)
		end
		legs[def[1]] = leg
	end

	return b,
		{
			body = body,
			head = head,
			jaw = jaw,
			tail = tail,
			tail2 = tail2,
			legs = legs,
			bodyC = bodyC,
			bodyR = bodyR,
			headC = headC,
			headR = headR,
		}
end

----------------------------------------------------------------------
-- Raptor biped (raptor baby, robot T-rex). ~3.6 studs tall at scale 1.
----------------------------------------------------------------------
function Bodies.raptor(rigOpts, pal, opt)
	opt = opt or {}
	rigOpts.rootSize = V(1.2, 1.1, 1.5)
	rigOpts.hipHeight = 1.4
	rigOpts.rig = rigOpts.rig or "Biped"
	local b = Rig.new(rigOpts)
	local hs = opt.headScale or 1

	local bodyC, bodyR = V(0, 1.95, 0.1), V(0.75, 0.75, 1.05)
	local body = b:limb("Body", b.root, {
		shape = "Sphere",
		size = bodyR * 2,
		cf = bodyC,
		joint = bodyC,
		color = pal.main,
		material = pal.mainMaterial,
	})
	b:deco(body, {
		name = "Belly",
		shape = "Sphere",
		size = V(1.15, 1.1, 1.5),
		cf = V(0, 1.75, -0.2),
		color = pal.belly,
		material = pal.bellyMaterial,
	})
	local headC, headR = V(0, 2.95 + (hs - 1) * 0.5, -1.15 - (hs - 1) * 0.6), V(0.65, 0.6, 0.8) * hs
	local head = b:limb("Head", body, {
		shape = "Sphere",
		size = headR * 2,
		cf = headC,
		joint = V(0, 2.45, -0.7),
		color = pal.main,
		material = pal.mainMaterial,
	})
	local jaw = b:limb("Jaw", head, {
		shape = "Sphere",
		size = V(0.85, 0.28, 1.0) * hs,
		cf = headC + V(0, -0.5 * hs, -0.4 * hs),
		joint = headC + V(0, -0.35 * hs, 0.2 * hs),
		color = pal.belly,
		material = pal.bellyMaterial,
	})
	if opt.teeth then
		for _, x in ipairs({ -0.28, -0.1, 0.1, 0.28 }) do
			Bodies.spikeAt(
				b,
				head,
				headC + V(x * hs, -0.38 * hs, -0.62 * hs),
				V(0, -1, 0),
				0.13 * hs,
				0.2 * hs,
				0.08 * hs,
				nil,
				{ color = opt.toothColor or Color3.fromRGB(255, 250, 235), material = opt.toothMaterial, name = "Tooth" }
			)
		end
	end
	Bodies.eyesOn(b, head, headC, headR, 0.16 * hs, 0.68 * hs, 0.52 * hs, pal.eye)
	for _, sx in ipairs({ -1, 1 }) do
		b:deco(head, {
			name = "Nostril",
			shape = "Ball",
			size = V(0.11, 0.11, 0.11) * hs,
			cf = headC + V(sx * 0.17 * hs, 0.05 * hs, -0.79 * hs),
			color = Rig.BLACK,
		})
	end

	local arms = {}
	for _, sx in ipairs({ -1, 1 }) do
		local name = sx < 0 and "ArmL" or "ArmR"
		arms[name] = b:limb(name, body, {
			shape = "Sphere",
			size = V(0.28, 0.28, 0.75),
			cf = CFrame.new(sx * 0.55, 1.82, -0.85) * CFrame.Angles(0.7, 0, 0),
			joint = V(sx * 0.5, 2.05, -0.6),
			color = pal.main,
			material = pal.mainMaterial,
		})
	end

	local legs = {}
	for _, sx in ipairs({ -1, 1 }) do
		local name = sx < 0 and "LegL" or "LegR"
		local leg = b:limb(name, body, {
			shape = "Sphere",
			size = V(0.62, 1.45, 0.8),
			cf = V(sx * 0.45, 0.8, 0.25),
			joint = V(sx * 0.45, 1.5, 0.25),
			color = pal.main,
			material = pal.mainMaterial,
		})
		b:deco(leg, {
			name = "Foot",
			shape = "Sphere",
			size = V(0.58, 0.28, 0.95),
			cf = V(sx * 0.45, 0.14, -0.05),
			color = pal.foot or pal.main,
			material = pal.mainMaterial,
		})
		claws(b, leg, V(sx * 0.45, 0.1, -0.5), 0.26, 0.15, pal.claw)
		legs[name] = leg
	end

	local tail = b:limb("Tail", body, {
		shape = "Sphere",
		size = V(0.8, 0.75, 1.6),
		cf = V(0, 2.0, 1.6),
		joint = V(0, 2.0, 1.0),
		color = pal.main,
		material = pal.mainMaterial,
	})
	local tail2 = b:limb("Tail2", tail, {
		shape = "Sphere",
		size = V(0.5, 0.45, 1.5),
		cf = V(0, 2.12, 2.95),
		joint = V(0, 2.05, 2.35),
		color = pal.main,
		material = pal.mainMaterial,
	})

	return b,
		{
			body = body,
			head = head,
			jaw = jaw,
			tail = tail,
			tail2 = tail2,
			arms = arms,
			legs = legs,
			bodyC = bodyC,
			bodyR = bodyR,
			headC = headC,
			headR = headR,
		}
end

----------------------------------------------------------------------
-- Brute biped (goblin, golem, yeti). Fully parametric.
-- p = { legH, legW, legD, hipX, body: Vector3, head: Vector3, arm: Vector3 (w, len, d),
--       bodyShape/headShape/armShape/legShape ("Sphere"|"Block"), headZ, skin, torso, legColor,
--       armColor, material }
----------------------------------------------------------------------
function Bodies.brute(rigOpts, p)
	local legH = p.legH
	local bodyY = legH - 0.15 + p.body.Y / 2
	local bodyTop = bodyY + p.body.Y / 2
	local headY = bodyTop - p.head.Y * 0.12 + p.head.Y / 2
	local headZ = p.headZ or 0

	rigOpts.rootSize = V(p.body.X * 0.6, p.body.Y * 0.6, p.body.Z * 0.6)
	rigOpts.hipHeight = bodyY - p.body.Y * 0.3
	rigOpts.rig = rigOpts.rig or "Biped"
	local b = Rig.new(rigOpts)

	local bodyC = V(0, bodyY, 0)
	local body = b:limb("Body", b.root, {
		shape = p.bodyShape or "Sphere",
		size = p.body,
		cf = bodyC,
		joint = bodyC,
		color = p.torso,
		material = p.material,
	})
	local headC = V(0, headY, headZ)
	local head = b:limb("Head", body, {
		shape = p.headShape or "Sphere",
		size = p.head,
		cf = headC,
		joint = V(0, bodyTop - 0.1, headZ * 0.5),
		color = p.skin,
		material = p.headMaterial or p.material,
	})

	local arms = {}
	for _, sx in ipairs({ -1, 1 }) do
		local name = sx < 0 and "ArmL" or "ArmR"
		local shoulder = V(sx * (p.body.X / 2 + p.arm.X * 0.2), bodyTop - p.arm.X * 0.55, 0)
		arms[name] = b:limb(name, body, {
			shape = p.armShape or "Sphere",
			size = p.arm,
			cf = shoulder - V(0, p.arm.Y / 2 - p.arm.X * 0.4, 0),
			joint = shoulder,
			color = p.armColor or p.skin,
			material = p.material,
		})
	end

	local legs = {}
	for _, sx in ipairs({ -1, 1 }) do
		local name = sx < 0 and "LegL" or "LegR"
		legs[name] = b:limb(name, body, {
			shape = p.legShape or "Sphere",
			size = V(p.legW, legH + 0.1, p.legD),
			cf = V(sx * p.hipX, (legH + 0.1) / 2, 0),
			joint = V(sx * p.hipX, legH, 0),
			color = p.legColor or p.skin,
			material = p.material,
		})
	end

	return b, {
		body = body,
		head = head,
		arms = arms,
		legs = legs,
		bodyC = bodyC,
		bodyTop = bodyTop,
		headC = headC,
	}
end

return Bodies
