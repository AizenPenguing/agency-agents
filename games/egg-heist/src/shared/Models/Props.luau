--!nonstrict
-- Props: static, anchored scenery models for the WorldBuilder.
-- Every function takes a ground CFrame (base of the prop, Y = ground) and returns an anchored Model
-- (unparented). `rng` (Random) is optional and only adds variety.

local Rig = require(script.Parent.Rig)

local V = Vector3.new
local C = Color3.fromRGB

local Props = {}

local function newModel(name: string)
	local m = Instance.new("Model")
	m.Name = name
	return m
end

-- o.cf is local to `base`
local function add(model, base: CFrame, o)
	local p = Rig.makePart({
		name = o.name,
		shape = o.shape,
		size = o.size,
		cf = base * Rig.toCF(o.cf),
		color = o.color,
		material = o.material,
		transparency = o.transparency,
		reflectance = o.reflectance,
		anchored = true,
		canCollide = o.solid == true,
		castShadow = o.castShadow,
	})
	p.Parent = model
	return p
end
Props.add = add

-- crossed spike (4 wedges): w = base width, h = height, apex along local Y of cf
local function crossSpike(model, base: CFrame, cf: CFrame, w: number, h: number, o)
	local list = Rig.spikeShapes(cf, w, h, w * 0.5)
	for _, sh in ipairs(Rig.spikeShapes(cf * CFrame.Angles(0, math.pi / 2, 0), w, h, w * 0.5)) do
		table.insert(list, sh)
	end
	for _, sh in ipairs(list) do
		add(model, base, {
			name = o.name or "Spike",
			shape = "Wedge",
			size = sh.size,
			cf = sh.cf,
			color = o.color,
			material = o.material,
			transparency = o.transparency,
			solid = o.solid,
		})
	end
end
Props.crossSpike = crossSpike

local function rnd(rng, a, b)
	if rng then
		return rng:NextNumber(a, b)
	end
	return (a + b) / 2
end

----------------------------------------------------------------------
-- Meadow
----------------------------------------------------------------------
function Props.Tree(base: CFrame, rng: Random?)
	local m = newModel("Tree")
	local s = rnd(rng, 0.85, 1.25)
	add(m, base, {
		name = "Trunk",
		shape = "Cylinder",
		size = V(8 * s, 1.8 * s, 1.8 * s),
		cf = CFrame.new(0, 4 * s, 0) * Rig.CYL_UP,
		color = C(130, 90, 60),
		solid = true,
	})
	local leaf = C(85, 185, 70)
	local leaf2 = C(110, 205, 80)
	add(m, base, { name = "Leaves", shape = "Ball", size = V(8, 8, 8) * s, cf = V(0, 10 * s, 0), color = leaf, solid = true })
	add(m, base, { name = "Leaves", shape = "Ball", size = V(5.5, 5.5, 5.5) * s, cf = V(2.8 * s, 8.6 * s, 1 * s), color = leaf2 })
	add(m, base, { name = "Leaves", shape = "Ball", size = V(5, 5, 5) * s, cf = V(-2.6 * s, 9 * s, -1.2 * s), color = leaf2 })
	-- a few apples / fruit
	for k = 0, 2 do
		local a = k * 2.1
		add(m, base, {
			name = "Fruit",
			shape = "Ball",
			size = V(0.8, 0.8, 0.8) * s,
			cf = V(math.cos(a) * 3.6 * s, 9.2 * s, math.sin(a) * 3.6 * s),
			color = C(240, 70, 60),
		})
	end
	return m
end

function Props.Flower(base: CFrame, rng: Random?)
	local m = newModel("Flower")
	local cols = { C(255, 120, 170), C(255, 230, 80), C(255, 255, 255), C(170, 140, 255), C(255, 150, 60) }
	local col = cols[rng and rng:NextInteger(1, #cols) or 1]
	local h = rnd(rng, 1.2, 2)
	add(m, base, {
		name = "Stem",
		shape = "Cylinder",
		size = V(h, 0.2, 0.2),
		cf = CFrame.new(0, h / 2, 0) * Rig.CYL_UP,
		color = C(80, 160, 60),
	})
	for k = 0, 4 do
		local a = k * math.pi * 2 / 5
		add(m, base, { name = "Petal", shape = "Ball", size = V(0.6, 0.6, 0.6), cf = V(math.cos(a) * 0.4, h, math.sin(a) * 0.4), color = col })
	end
	add(m, base, { name = "Heart", shape = "Ball", size = V(0.5, 0.5, 0.5), cf = V(0, h + 0.1, 0), color = C(255, 210, 60) })
	return m
end

function Props.Bush(base: CFrame, rng: Random?)
	local m = newModel("Bush")
	local s = rnd(rng, 0.8, 1.3)
	add(m, base, { name = "Bush", shape = "Ball", size = V(4, 4, 4) * s, cf = V(0, 1.4 * s, 0), color = C(75, 170, 65), solid = true })
	add(m, base, { name = "Bush", shape = "Ball", size = V(3, 3, 3) * s, cf = V(1.8 * s, 1.1 * s, 0.6 * s), color = C(95, 190, 75) })
	add(m, base, { name = "Berry", shape = "Ball", size = V(0.5, 0.5, 0.5), cf = V(0.4 * s, 3.2 * s, -1.2 * s), color = C(230, 60, 90) })
	return m
end

function Props.Mushroom(base: CFrame, rng: Random?)
	local m = newModel("Mushroom")
	local s = rnd(rng, 0.8, 1.4)
	add(m, base, {
		name = "Stalk",
		shape = "Cylinder",
		size = V(2 * s, 1 * s, 1 * s),
		cf = CFrame.new(0, s, 0) * Rig.CYL_UP,
		color = C(250, 240, 220),
	})
	add(m, base, { name = "Cap", shape = "Sphere", size = V(3, 1.6, 3) * s, cf = V(0, 2.2 * s, 0), color = C(235, 60, 60) })
	for k = 0, 2 do
		local a = k * 2.2
		add(m, base, {
			name = "Dot",
			shape = "Ball",
			size = V(0.5, 0.5, 0.5) * s,
			cf = V(math.cos(a) * 0.8 * s, 2.85 * s, math.sin(a) * 0.8 * s),
			color = C(255, 255, 255),
		})
	end
	return m
end

----------------------------------------------------------------------
-- Frost
----------------------------------------------------------------------
function Props.SnowPine(base: CFrame, rng: Random?)
	local m = newModel("SnowPine")
	local s = rnd(rng, 0.85, 1.3)
	add(m, base, {
		name = "Trunk",
		shape = "Cylinder",
		size = V(3 * s, 1.2 * s, 1.2 * s),
		cf = CFrame.new(0, 1.5 * s, 0) * Rig.CYL_UP,
		color = C(110, 80, 60),
		solid = true,
	})
	local green = C(50, 120, 90)
	for k = 0, 2 do
		local w = (7 - k * 1.8) * s
		local h = (5.5 - k * 0.9) * s
		local y = (2.5 + k * 3.4) * s
		crossSpike(m, base, CFrame.new(0, y + h / 2, 0) * CFrame.Angles(0, k * 0.4, 0), w, h, { color = green, name = "Needles" })
		-- snow cap
		crossSpike(m, base, CFrame.new(0, y + h * 0.78, 0) * CFrame.Angles(0, k * 0.4, 0), w * 0.42, h * 0.44, {
			color = C(245, 250, 255),
			material = Enum.Material.Snow,
			name = "Snow",
		})
	end
	return m
end

function Props.IceSpike(base: CFrame, rng: Random?)
	local m = newModel("IceSpike")
	local s = rnd(rng, 0.7, 1.4)
	local tilt = CFrame.Angles(rnd(rng, -0.25, 0.25), rnd(rng, 0, 3), rnd(rng, -0.25, 0.25))
	crossSpike(m, base, tilt * CFrame.new(0, 5 * s, 0), 3 * s, 10 * s, {
		color = C(160, 225, 255),
		material = Enum.Material.Glass,
		transparency = 0.2,
		name = "Ice",
		solid = true,
	})
	crossSpike(m, base, CFrame.new(2 * s, 2 * s, 0.5 * s) * CFrame.Angles(0, 0, -0.4), 1.6 * s, 4 * s, {
		color = C(200, 240, 255),
		material = Enum.Material.Glass,
		transparency = 0.15,
		name = "Ice",
	})
	return m
end

function Props.SnowRock(base: CFrame, rng: Random?)
	local m = newModel("SnowRock")
	local s = rnd(rng, 0.8, 1.6)
	add(m, base, {
		name = "Rock",
		size = V(4, 3, 3.5) * s,
		cf = CFrame.new(0, 1.2 * s, 0) * CFrame.Angles(0.2, rnd(rng, 0, 3), 0.15),
		color = C(130, 140, 155),
		material = Enum.Material.Slate,
		solid = true,
	})
	add(m, base, { name = "Snow", shape = "Sphere", size = V(4.2, 1, 3.6) * s, cf = V(0, 2.7 * s, 0), color = C(245, 250, 255), material = Enum.Material.Snow })
	return m
end

----------------------------------------------------------------------
-- Volcano
----------------------------------------------------------------------
function Props.LavaRock(base: CFrame, rng: Random?)
	local m = newModel("LavaRock")
	local s = rnd(rng, 0.8, 1.8)
	local rot = CFrame.Angles(rnd(rng, -0.3, 0.3), rnd(rng, 0, 3), rnd(rng, -0.3, 0.3))
	add(m, base, {
		name = "Rock",
		size = V(4, 3.5, 4) * s,
		cf = CFrame.new(0, 1.4 * s, 0) * rot,
		color = C(55, 40, 40),
		material = Enum.Material.Basalt,
		solid = true,
	})
	add(m, base, {
		name = "Glow",
		size = V(0.3, 2.5, 0.3) * s,
		cf = CFrame.new(0, 1.4 * s, 0) * rot * CFrame.new(2.02 * s, 0, 0) * CFrame.Angles(0, 0, 0.5),
		color = C(255, 110, 30),
		material = Enum.Material.Neon,
	})
	return m
end

function Props.LavaPool(base: CFrame, rng: Random?)
	local m = newModel("LavaPool")
	local d = rnd(rng, 8, 14)
	add(m, base, {
		name = "Rim",
		shape = "Cylinder",
		size = V(0.6, d + 2, d + 2),
		cf = CFrame.new(0, 0.2, 0) * Rig.CYL_UP,
		color = C(45, 30, 30),
		material = Enum.Material.Basalt,
	})
	local lava = add(m, base, {
		name = "Lava",
		shape = "Cylinder",
		size = V(0.6, d, d),
		cf = CFrame.new(0, 0.3, 0) * Rig.CYL_UP,
		color = C(255, 100, 20),
		material = Enum.Material.Neon,
	})
	Rig.addLight(lava, C(255, 110, 30), 1.5, d * 1.5)
	return m
end

function Props.Volcano(base: CFrame)
	local m = newModel("Volcano")
	local rock = C(70, 45, 40)
	for k = 0, 4 do
		local d = 60 - k * 11
		add(m, base, {
			name = "Slope",
			shape = "Cylinder",
			size = V(8, d, d),
			cf = CFrame.new(0, 4 + k * 7.5, 0) * Rig.CYL_UP,
			color = k % 2 == 0 and rock or C(85, 55, 45),
			material = Enum.Material.Basalt,
			solid = true,
		})
	end
	local crater = add(m, base, {
		name = "Crater",
		shape = "Cylinder",
		size = V(1, 12, 12),
		cf = CFrame.new(0, 34.2, 0) * Rig.CYL_UP,
		color = C(255, 110, 20),
		material = Enum.Material.Neon,
	})
	for k = 0, 3 do
		local a = k * math.pi / 2 + 0.4
		add(m, base, {
			name = "LavaFlow",
			size = V(2.5, 1, 26),
			cf = CFrame.new(math.cos(a) * 14, 20, math.sin(a) * 14) * CFrame.Angles(0, -a + math.pi / 2, 0) * CFrame.Angles(-0.9, 0, 0),
			color = C(255, 120, 30),
			material = Enum.Material.Neon,
		})
	end
	Rig.addLight(crater, C(255, 120, 40), 3, 60)
	local smoke = Instance.new("Smoke")
	smoke.Color = C(80, 70, 70)
	smoke.Opacity = 0.3
	smoke.RiseVelocity = 8
	smoke.Size = 12
	smoke.Parent = crater
	return m
end

----------------------------------------------------------------------
-- City
----------------------------------------------------------------------
local NEONS = { C(0, 255, 220), C(255, 60, 200), C(255, 220, 40), C(90, 140, 255) }

function Props.NeonBuilding(base: CFrame, rng: Random?, size: Vector3?)
	local m = newModel("NeonBuilding")
	local w = size and size.X or rnd(rng, 14, 22)
	local d = size and size.Z or rnd(rng, 14, 22)
	local h = size and size.Y or rnd(rng, 26, 60)
	local neon = NEONS[rng and rng:NextInteger(1, #NEONS) or 1]
	local wall = rng and (rng:NextNumber() < 0.5 and C(45, 45, 60) or C(60, 55, 75)) or C(45, 45, 60)
	add(m, base, { name = "Block", size = V(w, h, d), cf = V(0, h / 2, 0), color = wall, material = Enum.Material.Concrete, solid = true })
	-- window strips on all four faces
	local rows = math.floor(h / 7)
	for r = 1, rows do
		local y = r * 7 - 2
		add(m, base, { name = "Windows", size = V(w * 0.8, 1.4, d + 0.3), cf = V(0, y, 0), color = C(255, 230, 150), material = Enum.Material.Neon })
		add(m, base, { name = "Windows", size = V(w + 0.3, 1.4, d * 0.8), cf = V(0, y, 0), color = C(255, 230, 150), material = Enum.Material.Neon })
	end
	-- neon edges
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			add(m, base, { name = "Edge", size = V(0.6, h, 0.6), cf = V(sx * w / 2, h / 2, sz * d / 2), color = neon, material = Enum.Material.Neon })
		end
	end
	add(m, base, { name = "Roof", size = V(w + 1, 1, d + 1), cf = V(0, h + 0.5, 0), color = neon, material = Enum.Material.Neon })
	add(m, base, { name = "Antenna", size = V(0.5, 8, 0.5), cf = V(w * 0.25, h + 5, d * 0.2), color = C(90, 90, 100) })
	add(m, base, { name = "Beacon", shape = "Ball", size = V(1.2, 1.2, 1.2), cf = V(w * 0.25, h + 9, d * 0.2), color = C(255, 50, 60), material = Enum.Material.Neon })
	return m
end

function Props.StreetLight(base: CFrame, color: Color3?)
	local m = newModel("StreetLight")
	local col = color or C(0, 255, 220)
	add(m, base, { name = "Pole", shape = "Cylinder", size = V(12, 0.6, 0.6), cf = CFrame.new(0, 6, 0) * Rig.CYL_UP, color = C(60, 60, 70), solid = true })
	add(m, base, { name = "Arm", size = V(0.5, 0.5, 3), cf = V(0, 12, -1.3), color = C(60, 60, 70) })
	local bulb = add(m, base, { name = "Bulb", size = V(1.2, 0.5, 2), cf = V(0, 11.7, -2.4), color = col, material = Enum.Material.Neon })
	Rig.addLight(bulb, col, 1.5, 22)
	return m
end

function Props.Billboard(base: CFrame, text: string, color: Color3?)
	local m = newModel("Billboard")
	local col = color or C(255, 60, 200)
	for _, sx in ipairs({ -1, 1 }) do
		add(m, base, { name = "Post", size = V(0.8, 14, 0.8), cf = V(sx * 6, 7, 0), color = C(60, 60, 70), solid = true })
	end
	local board = add(m, base, { name = "Board", size = V(16, 7, 0.6), cf = V(0, 16, 0), color = C(25, 25, 35) })
	add(m, base, { name = "Frame", size = V(17, 8, 0.4), cf = V(0, 16, 0.3), color = col, material = Enum.Material.Neon })
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = col
	label.Parent = gui
	return m
end

----------------------------------------------------------------------
-- Void
----------------------------------------------------------------------
function Props.VoidCrystal(base: CFrame, rng: Random?, height: number?)
	local m = newModel("VoidCrystal")
	local s = rnd(rng, 0.7, 1.5)
	local y = height or rnd(rng, 4, 12)
	local col = rng and (rng:NextNumber() < 0.5 and C(200, 80, 255) or C(120, 90, 255)) or C(200, 80, 255)
	local rot = CFrame.Angles(rnd(rng, -0.3, 0.3), rnd(rng, 0, 3), rnd(rng, -0.3, 0.3))
	local center = CFrame.new(0, y, 0) * rot
	crossSpike(m, base, center * CFrame.new(0, 2.5 * s, 0), 2.6 * s, 5 * s, { color = col, material = Enum.Material.Neon, name = "Crystal" })
	crossSpike(m, base, center * CFrame.Angles(math.pi, 0, 0) * CFrame.new(0, 1.5 * s, 0), 2.6 * s, 3 * s, {
		color = col,
		material = Enum.Material.Glass,
		transparency = 0.1,
		name = "Crystal",
	})
	local core = add(m, base, { name = "Core", shape = "Ball", size = V(1.2, 1.2, 1.2) * s, cf = center, color = C(255, 255, 255), material = Enum.Material.Neon })
	Rig.addLight(core, col, 1, 14 * s)
	return m
end

function Props.FloatingRock(base: CFrame, rng: Random?)
	local m = newModel("FloatingRock")
	local s = rnd(rng, 0.8, 1.8)
	local y = rnd(rng, 8, 20)
	add(m, base, {
		name = "Rock",
		shape = "Sphere",
		size = V(7, 3, 6) * s,
		cf = CFrame.new(0, y, 0) * CFrame.Angles(0, rnd(rng, 0, 3), 0),
		color = C(45, 30, 65),
		material = Enum.Material.Slate,
	})
	crossSpike(m, base, CFrame.new(0, y - 2.5 * s, 0) * CFrame.Angles(math.pi, 0, 0), 4 * s, 4 * s, {
		color = C(40, 25, 60),
		material = Enum.Material.Slate,
		name = "Underside",
	})
	add(m, base, { name = "Moss", shape = "Sphere", size = V(5, 0.6, 4) * s, cf = V(0, y + 1.3 * s, 0), color = C(190, 90, 255), material = Enum.Material.Neon })
	return m
end

----------------------------------------------------------------------
-- Shared
----------------------------------------------------------------------
function Props.LampPost(base: CFrame, color: Color3?)
	local m = newModel("LampPost")
	local col = color or C(255, 220, 140)
	add(m, base, { name = "Pole", shape = "Cylinder", size = V(8, 0.6, 0.6), cf = CFrame.new(0, 4, 0) * Rig.CYL_UP, color = C(70, 60, 60), solid = true })
	add(m, base, { name = "Cap", size = V(1.6, 0.4, 1.6), cf = V(0, 9.4, 0), color = C(70, 60, 60) })
	local lamp = add(m, base, { name = "Lamp", shape = "Ball", size = V(1.4, 1.4, 1.4), cf = V(0, 8.6, 0), color = col, material = Enum.Material.Neon })
	Rig.addLight(lamp, col, 1, 16)
	return m
end

-- Zone entrance arch spanning `width` studs, with the zone name on both faces of the sign.
function Props.Arch(base: CFrame, width: number, text: string, color: Color3, accent: Color3)
	local m = newModel("Arch")
	local h = width > 60 and 25 or 20 -- wide roads get a taller arch (also clears 21-stud guardians)
	for _, sx in ipairs({ -1, 1 }) do
		add(m, base, { name = "Pillar", size = V(3, h, 3), cf = V(sx * width / 2, h / 2, 0), color = color, solid = true })
		add(m, base, { name = "PillarCap", size = V(4, 1.5, 4), cf = V(sx * width / 2, h + 0.75, 0), color = accent, material = Enum.Material.Neon })
		add(m, base, { name = "PillarBase", size = V(4, 1.5, 4), cf = V(sx * width / 2, 0.75, 0), color = accent })
	end
	add(m, base, { name = "Beam", size = V(width + 4, 2, 2.5), cf = V(0, h + 2, 0), color = color, solid = true })
	local board = add(m, base, { name = "Sign", size = V(math.min(width * 0.7, 44), 6, 1), cf = V(0, h - 2.2, 0), color = C(40, 30, 30) })
	add(m, base, { name = "SignFrame", size = V(math.min(width * 0.7, 44) + 1, 7, 0.8), cf = V(0, h - 2.2, 0), color = accent, material = Enum.Material.Neon })
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Name = "SignGui" .. face.Name
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 25
		gui.LightInfluence = 0
		gui.Parent = board
		local label = Instance.new("TextLabel")
		label.Name = "ZoneName"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextScaled = true
		label.Font = Enum.Font.FredokaOne
		label.TextColor3 = C(255, 255, 255)
		label.TextStrokeColor3 = C(0, 0, 0)
		label.TextStrokeTransparency = 0
		label.Parent = gui
	end
	return m
end

return Props
