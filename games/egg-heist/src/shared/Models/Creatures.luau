--!nonstrict
-- Creatures: hatched baby dragons & dinos (~3-4 studs). Rarity => size, gem/tail-tip tint, glow.

local Rig = require(script.Parent.Rig)
local Bodies = require(script.Parent.Bodies)

local V = Vector3.new
local C = Color3.fromRGB

local Creatures = {}

Creatures.RARITY_SCALE = { Common = 1.0, Uncommon = 1.06, Rare = 1.12, Epic = 1.2, Legendary = 1.28, Mythic = 1.36 }

local function rigOpts(id, rarity)
	return {
		name = id,
		kind = "Creature",
		contentId = id,
		rarity = rarity,
		scale = Creatures.RARITY_SCALE[rarity] or 1,
	}
end

local DRAGONS = {
	Emberling = {
		pal = {
			main = C(255, 125, 50),
			belly = C(255, 220, 130),
			wing = C(255, 80, 60),
			horn = C(255, 245, 220),
			spike = C(255, 205, 70),
		},
		opt = {},
		flame = true,
	},
	Frostwing = {
		pal = {
			main = C(150, 210, 255),
			belly = C(240, 250, 255),
			wing = C(205, 240, 255),
			wingMaterial = Enum.Material.Glass,
			wingTransparency = 0.25,
			horn = C(255, 255, 255),
			spike = C(200, 245, 255),
			spikeMaterial = Enum.Material.Glass,
			spikeTransparency = 0.1,
		},
		opt = { crystals = true },
		light = C(160, 225, 255),
	},
	Cinderjaw = {
		pal = {
			main = C(75, 42, 40),
			belly = C(255, 130, 35),
			bellyMaterial = Enum.Material.Neon,
			wing = C(200, 60, 30),
			horn = C(40, 30, 30),
			spike = C(255, 120, 40),
			spikeMaterial = Enum.Material.Neon,
		},
		opt = { teeth = true },
		light = C(255, 120, 40),
	},
	Nyxdrake = {
		pal = {
			main = C(70, 35, 115),
			belly = C(160, 110, 230),
			wing = C(35, 15, 60),
			bone = C(235, 90, 255),
			boneMaterial = Enum.Material.Neon,
			horn = C(25, 15, 35),
			spike = C(235, 90, 255),
			spikeMaterial = Enum.Material.Neon,
		},
		opt = { teeth = true, eye = { pupilColor = C(120, 20, 160) } },
		light = C(200, 90, 255),
	},
}

local function buildDragon(id, rarity, def)
	local rarityColor = Rig.rarityColor(rarity)
	local rank = Rig.rarityRank(rarity)
	local pal = table.clone(def.pal)
	pal.tailTip = rarityColor
	pal.tailTipMaterial = rank >= 4 and Enum.Material.Neon or nil
	local opt = table.clone(def.opt)
	opt.gem = rarityColor
	opt.gemNeon = rank >= 4
	local b, parts = Bodies.dragon(rigOpts(id, rarity), pal, opt)
	if def.flame then
		local flame = b:deco(parts.tail2, {
			name = "Flame",
			shape = "Ball",
			size = V(0.42, 0.42, 0.42),
			cf = V(0, 1.12, 3.0),
			color = C(255, 150, 30),
			material = Enum.Material.Neon,
		})
		b:deco(parts.tail2, {
			name = "FlameCore",
			shape = "Ball",
			size = V(0.26, 0.26, 0.26),
			cf = V(0, 1.3, 3.0),
			color = C(255, 235, 90),
			material = Enum.Material.Neon,
		})
		Rig.addLight(flame, C(255, 140, 40), 0.8, 6)
	end
	if def.light and rank < 4 then
		Rig.addLight(parts.body, def.light, 0.6, 6)
	end
	Rig.rarityFX(parts.body, rarity, b.s)
	return b:finish()
end

local function buildSproutosaur(id, rarity)
	local rank = Rig.rarityRank(rarity)
	local b, parts = Bodies.quadDino(rigOpts(id, rarity), {
		main = C(120, 205, 90),
		belly = C(235, 245, 170),
	})
	-- leaf plates down the back (seen from the side)
	for i, z in ipairs({ -0.55, -0.05, 0.45, 0.95 }) do
		local y = Bodies.topY(parts.bodyC, parts.bodyR, 0, z)
		Bodies.spikeAt(b, parts.body, V(0, y - 0.1, z), V(0, 1, 0.2), 0.55, (i == 2 or i == 3) and 0.7 or 0.55, 0.12, Vector3.zAxis, {
			color = (i % 2 == 0) and C(70, 165, 60) or C(95, 190, 70),
			name = "LeafPlate",
		})
	end
	-- flower on the head; flower heart = rarity colour
	local top = Vector3.new(0, parts.headC.Y + parts.headR.Y - 0.05, parts.headC.Z + 0.15)
	b:deco(parts.head, {
		name = "Stem",
		shape = "Cylinder",
		size = V(0.4, 0.1, 0.1),
		cf = CFrame.new(top + V(0, 0.15, 0)) * Rig.CYL_UP,
		color = C(70, 150, 50),
	})
	for k = 0, 3 do
		local a = k * math.pi / 2
		b:deco(parts.head, {
			name = "Petal",
			shape = "Ball",
			size = V(0.26, 0.26, 0.26),
			cf = top + V(math.cos(a) * 0.17, 0.38, math.sin(a) * 0.17),
			color = C(255, 140, 190),
		})
	end
	b:deco(parts.head, {
		name = "FlowerHeart",
		shape = "Ball",
		size = V(0.2, 0.2, 0.2),
		cf = top + V(0, 0.42, 0),
		color = Rig.rarityColor(rarity),
		material = rank >= 4 and Enum.Material.Neon or nil,
	})
	-- leaf tail tip
	b:deco(parts.tail2, {
		name = "TailLeaf",
		shape = "Sphere",
		size = V(0.5, 0.1, 0.8),
		cf = V(0, 1.25, 3.5),
		color = C(95, 190, 70),
	})
	Rig.rarityFX(parts.body, rarity, b.s)
	return b:finish()
end

local function buildRockhorn(id, rarity)
	local rank = Rig.rarityRank(rarity)
	local b, parts = Bodies.quadDino(rigOpts(id, rarity), {
		main = C(150, 135, 115),
		belly = C(215, 200, 170),
	})
	local frillCF = CFrame.new(0, 2.5, -1.05) * CFrame.Angles(0.45, 0, 0)
	b:deco(parts.head, {
		name = "FrillRim",
		shape = "Sphere",
		size = V(2.45, 2.0, 0.28),
		cf = frillCF * CFrame.new(0, 0.02, 0.1),
		color = Rig.rarityColor(rarity),
		material = rank >= 4 and Enum.Material.Neon or nil,
	})
	b:deco(parts.head, {
		name = "Frill",
		shape = "Sphere",
		size = V(2.25, 1.85, 0.32),
		cf = frillCF,
		color = C(120, 105, 90),
	})
	local ivory = C(250, 240, 215)
	for _, sx in ipairs({ -1, 1 }) do
		Bodies.spikeAt(b, parts.head, V(sx * 0.36, 2.45, -2.15), V(sx * 0.12, 0.55, -1), 0.24, 0.75, 0.24, nil, {
			color = ivory,
			cross = true,
			name = "Horn",
		})
	end
	Bodies.spikeAt(b, parts.head, V(0, 2.02, -2.6), V(0, 1, -0.35), 0.24, 0.42, 0.24, nil, {
		color = ivory,
		cross = true,
		name = "NoseHorn",
	})
	-- rocky back plates
	for i, z in ipairs({ -0.4, 0.25, 0.85 }) do
		local y = Bodies.topY(parts.bodyC, parts.bodyR, 0, z)
		b:deco(parts.body, {
			name = "RockPlate",
			shape = "Sphere",
			size = V(1.0 - i * 0.1, 0.35, 0.7),
			cf = V(0, y - 0.05, z),
			color = C(110, 100, 90),
			material = Enum.Material.Slate,
		})
	end
	Rig.rarityFX(parts.body, rarity, b.s)
	return b:finish()
end

local function buildVoltraptor(id, rarity)
	local rank = Rig.rarityRank(rarity)
	local blue = C(60, 190, 255)
	local b, parts = Bodies.raptor(rigOpts(id, rarity), {
		main = C(255, 220, 60),
		belly = C(255, 250, 200),
		foot = C(240, 180, 40),
	})
	-- neon crest (seen from the side)
	for i, z in ipairs({ -1.25, -0.9, -0.55 }) do
		local y = Bodies.topY(parts.headC, parts.headR, 0, z)
		Bodies.spikeAt(b, parts.head, V(0, y - 0.08, z), V(0, 1, 0.5), 0.35, 0.45 + i * 0.08, 0.1, Vector3.zAxis, {
			color = blue,
			material = Enum.Material.Neon,
			name = "Crest",
		})
	end
	-- lightning stripes
	for _, sx in ipairs({ -1, 1 }) do
		for k, z in ipairs({ -0.3, 0.25, 0.8 }) do
			b:deco(parts.body, {
				name = "Stripe",
				shape = "Sphere",
				size = V(0.12, 0.8 - k * 0.1, 0.24),
				cf = CFrame.new(sx * 0.7, 2.15, z) * CFrame.Angles(0.5, 0, 0),
				color = blue,
				material = Enum.Material.Neon,
			})
		end
	end
	Bodies.spikeAt(b, parts.tail2, V(0, 2.15, 3.65), V(0, 0.1, 1), 0.45, 0.5, 0.12, Vector3.yAxis, {
		color = Rig.rarityColor(rarity),
		material = rank >= 4 and Enum.Material.Neon or nil,
		name = "TailTip",
	})
	if rank < 4 then
		Rig.addLight(parts.head, blue, 0.6, 6)
	end
	Rig.rarityFX(parts.body, rarity, b.s)
	return b:finish()
end

function Creatures.build(creatureId: string, rarity: string?): Model
	rarity = rarity or "Common"
	local def = DRAGONS[creatureId]
	if def then
		return buildDragon(creatureId, rarity, def)
	elseif creatureId == "Sproutosaur" then
		return buildSproutosaur(creatureId, rarity)
	elseif creatureId == "Rockhorn" then
		return buildRockhorn(creatureId, rarity)
	elseif creatureId == "Voltraptor" then
		return buildVoltraptor(creatureId, rarity)
	end
	warn(("[Models.Creature] unknown creature id %q, using Emberling"):format(tostring(creatureId)))
	local m = buildDragon(creatureId, rarity, DRAGONS.Emberling)
	return m
end

return Creatures
