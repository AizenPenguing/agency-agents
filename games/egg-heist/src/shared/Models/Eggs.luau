--!nonstrict
-- Eggs: procedural eggs. Shell (ellipsoid, PrimaryPart) + welded decorations.
-- Base size 2.2 x 3 x 2.2 studs, multiplied by rarity (Common 1.0 ... Mythic 1.5).
-- Shell.PivotOffset puts the model pivot at the BOTTOM of the egg:
--   egg:PivotTo(pedestal.CFrame * CFrame.new(0, pedestal.Size.Y / 2, 0)) sits it on top.

local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent.Parent.Config)
local Rig = require(script.Parent.Rig)

local Eggs = {}

Eggs.RARITY_SCALE = { Common = 1.0, Uncommon = 1.1, Rare = 1.2, Epic = 1.3, Legendary = 1.4, Mythic = 1.5 }

-- pattern: "spikes" (dragon) | "spots" (dino)
local THEMES = {
	SproutDinoEgg = {
		base = Color3.fromRGB(160, 225, 110),
		spot = Color3.fromRGB(70, 160, 60),
		spot2 = Color3.fromRGB(240, 240, 150),
		pattern = "spots",
		extra = "sprout",
	},
	EmberDragonEgg = {
		base = Color3.fromRGB(255, 125, 50),
		spike = Color3.fromRGB(255, 215, 90),
		plate = Color3.fromRGB(225, 70, 40),
		pattern = "spikes",
	},
	FrostDragonEgg = {
		base = Color3.fromRGB(180, 228, 255),
		spike = Color3.fromRGB(225, 250, 255),
		spikeMaterial = Enum.Material.Glass,
		spikeTransparency = 0.15,
		plate = Color3.fromRGB(110, 185, 255),
		pattern = "spikes",
		light = Color3.fromRGB(150, 220, 255),
	},
	StoneDinoEgg = {
		base = Color3.fromRGB(165, 152, 135),
		baseMaterial = Enum.Material.Slate,
		spot = Color3.fromRGB(95, 88, 82),
		spot2 = Color3.fromRGB(215, 205, 185),
		pattern = "spots",
		speckles = true,
	},
	MagmaDragonEgg = {
		base = Color3.fromRGB(60, 36, 34),
		baseMaterial = Enum.Material.Basalt,
		spike = Color3.fromRGB(110, 55, 40),
		plate = Color3.fromRGB(255, 115, 30),
		plateMaterial = Enum.Material.Neon,
		pattern = "spikes",
		light = Color3.fromRGB(255, 120, 40),
	},
	VoltDinoEgg = {
		base = Color3.fromRGB(255, 225, 60),
		spot = Color3.fromRGB(50, 190, 255),
		spotMaterial = Enum.Material.Neon,
		spot2 = Color3.fromRGB(255, 255, 210),
		pattern = "spots",
		light = Color3.fromRGB(80, 200, 255),
	},
	VoidDragonEgg = {
		base = Color3.fromRGB(55, 22, 88),
		spike = Color3.fromRGB(235, 90, 255),
		spikeMaterial = Enum.Material.Neon,
		plate = Color3.fromRGB(120, 55, 190),
		pattern = "spikes",
		light = Color3.fromRGB(200, 80, 255),
	},
}
Eggs.THEMES = THEMES

local A, B = 1.1, 1.5 -- ellipsoid radii (x/z, y) in design units

local function seedOf(str: string): number
	local n = 7
	for i = 1, #str do
		n = (n * 31 + string.byte(str, i)) % 2147483647
	end
	return n
end

-- point + outward normal on the egg ellipsoid (centered at origin). theta: azimuth, phi: polar from top
local function surface(theta: number, phi: number)
	local p = Vector3.new(A * math.sin(phi) * math.cos(theta), B * math.cos(phi), A * math.sin(phi) * math.sin(theta))
	local n = Vector3.new(p.X / (A * A), p.Y / (B * B), p.Z / (A * A)).Unit
	return p, n
end

function Eggs.build(eggId: string, rarity: string?): Model
	rarity = rarity or "Common"
	local theme = THEMES[eggId]
	if not theme then
		warn(("[Models.Egg] unknown egg id %q, using SproutDinoEgg look"):format(tostring(eggId)))
		theme = THEMES.SproutDinoEgg
	end
	local s = Eggs.RARITY_SCALE[rarity] or 1
	local rank = Rig.rarityRank(rarity)
	local rarityColor = Rig.rarityColor(rarity)
	local center = Vector3.new(0, B * s, 0)

	local model = Instance.new("Model")
	model.Name = eggId

	local shell = Rig.makePart({
		name = "Shell",
		shape = "Sphere",
		size = Vector3.new(2 * A, 2 * B, 2 * A) * s,
		cf = CFrame.new(center),
		color = theme.base,
		material = theme.baseMaterial,
	})
	shell.Anchored = false
	shell.CanCollide = false
	shell.Massless = true
	shell.PivotOffset = CFrame.new(0, -B * s, 0)
	shell.Parent = model
	model.PrimaryPart = shell

	-- everything below is given relative to the egg center, unscaled
	local function deco(o)
		local cf = Rig.toCF(o.cf)
		o.cf = CFrame.new(center + cf.Position * s) * cf.Rotation
		o.size = o.size * s
		local p = Rig.makePart(o)
		p.Anchored = false
		p.CanCollide = false
		p.Massless = true
		local w = Instance.new("Weld")
		w.Name = p.Name
		w.Part0 = shell
		w.Part1 = p
		w.C0 = shell.CFrame:Inverse() * p.CFrame
		w.Parent = p
		p.Parent = model
		return p
	end

	local rng = Random.new(seedOf(eggId))

	if theme.pattern == "spikes" then
		-- ridge of spikes over the top, front to back
		local phis = { -0.42, -0.21, 0, 0.21, 0.42 }
		for i, f in ipairs(phis) do
			local phi = f * math.pi
			local p = Vector3.new(0, B * math.cos(phi), A * math.sin(phi))
			local n = Vector3.new(0, p.Y / (B * B), p.Z / (A * A)).Unit
			local t = Vector3.new(0, -B * math.sin(phi), A * math.cos(phi)).Unit
			local h = (i == 3) and 0.6 or 0.45
			local w = 0.5
			local base = CFrame.fromMatrix(p + n * (h / 2 - 0.1), t, n)
			for _, sh in ipairs(Rig.spikeShapes(base, w, h, 0.14)) do
				deco({
					name = "Spike",
					shape = "Wedge",
					size = sh.size,
					cf = sh.cf,
					color = theme.spike,
					material = theme.spikeMaterial,
					transparency = theme.spikeTransparency,
				})
			end
		end
		-- small side horns
		for _, side in ipairs({ -1, 1 }) do
			local theta = side > 0 and 0 or math.pi
			local p, n = surface(theta, 0.38 * math.pi)
			local t = Vector3.new(0, 0, 1)
			local right = t:Cross(n).Unit
			local base = CFrame.fromMatrix(p + n * 0.15, right, n)
			for _, sh in ipairs(Rig.spikeShapes(base, 0.35, 0.4, 0.12)) do
				deco({
					name = "Spike",
					shape = "Wedge",
					size = sh.size,
					cf = sh.cf,
					color = theme.spike,
					material = theme.spikeMaterial,
					transparency = theme.spikeTransparency,
				})
			end
		end
		-- scale plates
		for i = 1, 8 do
			local theta = (i / 8) * math.pi * 2 + rng:NextNumber(-0.25, 0.25)
			local phi = (i % 2 == 0) and 0.55 * math.pi or 0.78 * math.pi
			local p, n = surface(theta, phi)
			local d = rng:NextNumber(0.45, 0.65)
			deco({
				name = "Scale",
				shape = "Sphere",
				size = Vector3.new(d, d * 0.8, 0.16),
				cf = CFrame.lookAt(p, p + n),
				color = theme.plate,
				material = theme.plateMaterial,
			})
		end
	else
		-- spotted / speckled dino egg
		local count = theme.speckles and 10 or 9
		for i = 1, count do
			local theta = (i / count) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
			local phi = rng:NextNumber(0.2, 0.8) * math.pi
			local p, n = surface(theta, phi)
			local d = rng:NextNumber(0.4, 0.8)
			deco({
				name = "Spot",
				shape = "Sphere",
				size = Vector3.new(d, d * rng:NextNumber(0.7, 1), 0.14),
				cf = CFrame.lookAt(p, p + n),
				color = (i % 3 == 0) and theme.spot2 or theme.spot,
				material = if i % 3 == 0 then nil else theme.spotMaterial,
			})
		end
		if theme.speckles then
			for _ = 1, 10 do
				local p, n = surface(rng:NextNumber(0, math.pi * 2), rng:NextNumber(0.15, 0.85) * math.pi)
				deco({
					name = "Speckle",
					shape = "Ball",
					size = Vector3.new(0.18, 0.18, 0.18),
					cf = CFrame.new(p + n * 0.02),
					color = theme.spot,
				})
			end
		end
	end

	if theme.extra == "sprout" then
		deco({
			name = "Stem",
			shape = "Cylinder",
			size = Vector3.new(0.5, 0.12, 0.12),
			cf = CFrame.new(0, B + 0.15, 0) * Rig.CYL_UP,
			color = Color3.fromRGB(70, 150, 50),
		})
		for _, side in ipairs({ -1, 1 }) do
			deco({
				name = "Leaf",
				shape = "Sphere",
				size = Vector3.new(0.7, 0.12, 0.35),
				cf = CFrame.new(side * 0.32, B + 0.42, 0) * CFrame.Angles(0, 0, side * 0.45),
				color = Color3.fromRGB(110, 210, 70),
			})
		end
	end

	-- rarity band (+ gem)
	local bandY = -0.15
	local bandR = A * math.sqrt(1 - (bandY / B) ^ 2) + 0.04
	local bandMaterial = rank >= 4 and Enum.Material.Neon or Enum.Material.SmoothPlastic
	deco({
		name = "RarityBand",
		shape = "Cylinder",
		size = Vector3.new(0.3, bandR * 2, bandR * 2),
		cf = CFrame.new(0, bandY, 0) * Rig.CYL_UP,
		color = rarityColor,
		material = bandMaterial,
	})
	deco({
		name = "RarityGem",
		shape = "Ball",
		size = Vector3.new(0.38, 0.38, 0.38),
		cf = CFrame.new(0, bandY, -bandR),
		color = rarityColor,
		material = Enum.Material.Neon,
	})
	if rank >= 6 then
		local y2 = 0.75
		local r2 = A * math.sqrt(1 - (y2 / B) ^ 2) + 0.04
		deco({
			name = "RarityBand2",
			shape = "Cylinder",
			size = Vector3.new(0.18, r2 * 2, r2 * 2),
			cf = CFrame.new(0, y2, 0) * Rig.CYL_UP,
			color = Color3.fromRGB(255, 255, 255),
			material = Enum.Material.Neon,
		})
	end

	-- glow
	if rank >= 4 then
		Rig.rarityFX(shell, rarity, s)
	elseif theme.light then
		Rig.addLight(shell, theme.light, 0.8, 7 * s)
	end

	model:SetAttribute("Rig", "Egg")
	model:SetAttribute("Kind", "Egg")
	model:SetAttribute("ContentId", eggId)
	model:SetAttribute("Rarity", rarity)
	model:SetAttribute("Family", Config.Eggs[eggId] and Config.Eggs[eggId].family or "Dino")
	model:SetAttribute("ModelHeight", 2 * B * s)
	CollectionService:AddTag(model, Rig.ANIMATED_TAG)
	return model
end

return Eggs
