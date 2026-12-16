--!nonstrict
-- WorldBuilder: builds workspace.Map (hub, plots, red line, themed road zones) from Config.World.
-- Hierarchy & names follow docs/ARCHITECTURE.md exactly. Everything is anchored.
--
-- Layout (studs, Y = 0 is ground level):
--   * Hub floor covers X [-HubSize.X/2, HubSize.X/2], Z [-HubSize.Z, 0]  (safe area, Z < RedLineZ)
--   * Plots in a row at Z = PlotRowZ, spaced PlotSpacing along X, centered on X = 0.
--     Each plot's FRONT (sign, spawn, hatch pads) faces the road (+Z); its tower + Wall face the
--     BACK of the hub (-Z), where monsters spawn and walk straight in their own lane.
--   * Road runs +Z from RedLineZ, Zone1..Zone5 back to back (ZoneLength each), RoadWidth wide.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Models = require(Shared:WaitForChild("Models"))

local Props = Models.Props
local Rig = Models.Rig

local V = Vector3.new
local C = Color3.fromRGB

local WorldBuilder = {}

local W = Config.World
local FLOOR_TOP = 1 -- plot floor top surface (plots are 1 stud above the hub)

local PLOT_ACCENTS = {
	C(255, 90, 90),
	C(255, 170, 50),
	C(250, 220, 60),
	C(90, 210, 110),
	C(80, 160, 255),
	C(190, 110, 255),
}

----------------------------------------------------------------------
-- helpers
----------------------------------------------------------------------
local function part(parent: Instance, o)
	local p = Rig.makePart({
		name = o.name,
		shape = o.shape,
		size = o.size,
		cf = o.cf,
		color = o.color,
		material = o.material,
		transparency = o.transparency,
		reflectance = o.reflectance,
		anchored = true,
		canCollide = o.canCollide ~= false,
		castShadow = o.castShadow,
	})
	if o.canQuery == false then
		p.CanQuery = false
	end
	if o.canTouch == false then
		p.CanTouch = false
	end
	p.Parent = parent
	return p
end

local function folder(name: string, parent: Instance)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local function model(name: string, parent: Instance)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local function place(prop: Model, parent: Instance)
	prop.Parent = parent
	return prop
end

local function invisibleWall(parent, name, size, pos)
	return part(parent, {
		name = name,
		size = size,
		cf = pos,
		transparency = 1,
		canQuery = false,
		canTouch = false,
		castShadow = false,
	})
end

local function textGui(board: BasePart, face: Enum.NormalId, text: string, labelName: string, color: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.LightInfluence = 0
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Name = labelName
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = color or C(255, 255, 255)
	label.TextStrokeColor3 = C(0, 0, 0)
	label.TextStrokeTransparency = 0
	label.Parent = gui
	return gui, label
end

----------------------------------------------------------------------
-- Hub
----------------------------------------------------------------------
local function buildShopStall(parent: Instance, cf: CFrame)
	local m = model("ShopStall", parent)
	local function p(o)
		o.cf = cf * Rig.toCF(o.cf)
		return part(m, o)
	end
	local wood = C(160, 110, 70)
	local counter = p({ name = "Counter", size = V(14, 3.5, 3), cf = V(0, 1.75, -2), color = wood })
	p({ name = "CounterTop", size = V(14.6, 0.5, 3.6), cf = V(0, 3.75, -2), color = C(240, 230, 210) })
	p({ name = "BackWall", size = V(14, 9, 1), cf = V(0, 4.5, 3), color = C(250, 245, 230) })
	for _, sx in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -3.5, 3 }) do
			p({ name = "Post", size = V(0.8, 10, 0.8), cf = V(sx * 6.8, 5, z), color = wood })
		end
	end
	-- striped awning (wedges slope down toward the front / customers)
	for k = 0, 6 do
		p({
			name = "Awning",
			shape = "Wedge",
			size = V(2, 2, 8.5),
			cf = V(-6 + k * 2, 11, -0.3),
			color = (k % 2 == 0) and C(255, 90, 110) or C(255, 255, 255),
			canCollide = false,
		})
	end
	local sign = p({ name = "ShopSign", size = V(10, 3, 0.6), cf = V(0, 13.6, 3), color = C(255, 200, 60) })
	textGui(sign, Enum.NormalId.Front, "SHOP", "Title", C(255, 255, 255))
	-- display eggs on the counter
	local eggCols = { C(255, 125, 50), C(160, 225, 110), C(180, 228, 255), C(255, 225, 60) }
	for k, col in ipairs(eggCols) do
		p({ name = "DisplayEgg", shape = "Sphere", size = V(1.4, 1.9, 1.4), cf = V(-4.5 + (k - 1) * 3, 4.95, -2), color = col, canCollide = false })
	end
	p({
		name = "PromptPart",
		size = V(6, 5, 2),
		cf = V(0, 2.5, -4.6),
		transparency = 1,
		canCollide = false,
		castShadow = false,
	})
	m.PrimaryPart = counter
	return m
end

local function buildHub(map: Instance)
	local hub = folder("Hub", map)
	local hubZ0 = W.RedLineZ - W.HubSize.Z -- back edge
	local floor = part(hub, {
		name = "Floor",
		size = W.HubSize,
		cf = V(0, -W.HubSize.Y / 2, W.RedLineZ - W.HubSize.Z / 2),
		color = C(125, 200, 100),
		material = Enum.Material.SmoothPlastic,
	})
	floor:SetAttribute("SafeArea", true)

	local decor = folder("Decor", hub)
	local rng = Random.new(1337)
	local halfX = W.HubSize.X / 2
	local roadHalf = W.RoadWidth / 2

	-- plaza in front of the road entrance + paths from each plot
	part(decor, {
		name = "Plaza",
		shape = "Cylinder",
		size = V(0.2, 60, 60),
		cf = CFrame.new(0, 0.05, W.RedLineZ - 18) * Rig.CYL_UP,
		color = C(230, 215, 170),
		canCollide = false,
	})
	local plotFrontZ = W.PlotRowZ + W.PlotSize.Z / 2
	for i = 1, W.MaxPlayers do
		local px = (i - (W.MaxPlayers + 1) / 2) * W.PlotSpacing
		local a = V(px, 0.06, plotFrontZ)
		local b = V(px * 0.25, 0.06, W.RedLineZ - 18)
		local mid = (a + b) / 2
		local dir = b - a
		part(decor, {
			name = "Path",
			size = V(8, 0.2, dir.Magnitude),
			cf = CFrame.lookAt(mid, mid + dir),
			color = C(230, 215, 170),
			canCollide = false,
		})
	end
	-- road entrance runway up to the red line
	part(decor, {
		name = "EntryPath",
		size = V(W.RoadWidth, 0.2, 18),
		cf = V(0, 0.07, W.RedLineZ - 9),
		color = C(230, 215, 170),
		canCollide = false,
	})

	-- red line warning posts
	for _, sx in ipairs({ -1, 1 }) do
		local postPos = V(sx * (roadHalf + 2), 0, W.RedLineZ)
		part(decor, { name = "RedPost", size = V(2, 9, 2), cf = postPos + V(0, 4.5, 0), color = C(250, 250, 250) })
		local cap = part(decor, {
			name = "RedPostLight",
			shape = "Ball",
			size = V(2.6, 2.6, 2.6),
			cf = postPos + V(0, 10, 0),
			color = C(255, 40, 40),
			material = Enum.Material.Neon,
		})
		Rig.addLight(cap, C(255, 50, 50), 2, 18)
	end
	local safeSign = part(decor, {
		name = "SafeSign",
		size = V(W.RoadWidth + 6, 3.5, 1),
		cf = V(0, 14, W.RedLineZ),
		color = C(40, 30, 30),
	})
	textGui(safeSign, Enum.NormalId.Front, "SAFE ZONE", "Label", C(120, 255, 140))
	textGui(safeSign, Enum.NormalId.Back, "DANGER! GUARDIANS AHEAD", "Label", C(255, 90, 90))

	-- shop stall (faces the plaza)
	local stallPos = V(-62, 0, W.RedLineZ - 20)
	buildShopStall(hub, CFrame.lookAt(stallPos, V(0, 0, W.RedLineZ - 14)))

	-- trees, flowers & lamps around the edges of the hub (kept off the paths)
	for k = 1, 10 do
		local sx = (k % 2 == 0) and 1 or -1
		local x = sx * rng:NextNumber(halfX - 30, halfX - 8)
		local z = rng:NextNumber(hubZ0 + 10, W.RedLineZ - 10)
		place(Props.Tree(CFrame.new(x, 0, z), rng), decor)
	end
	for _ = 1, 14 do
		local x = rng:NextNumber(-halfX + 10, halfX - 10)
		local z = rng:NextNumber(W.RedLineZ - 12, W.RedLineZ - 4)
		if math.abs(x) > roadHalf + 30 then
			place(Props.Flower(CFrame.new(x, 0, z), rng), decor)
		end
	end
	for _, x in ipairs({ -30, 30 }) do
		place(Props.LampPost(CFrame.new(x, 0, W.RedLineZ - 6)), decor)
	end

	-- visible boundary: hedge along the safe line (except the road gap) + low stone walls
	local hedgeLen = halfX - roadHalf - 2
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, {
			name = "Hedge",
			size = V(hedgeLen, 4, 3),
			cf = V(sx * (roadHalf + 2 + hedgeLen / 2), 2, W.RedLineZ + 1.5),
			color = C(70, 160, 70),
			material = Enum.Material.Grass,
		})
		part(decor, {
			name = "SideWall",
			size = V(2, 4, W.HubSize.Z),
			cf = V(sx * (halfX - 1), 2, W.RedLineZ - W.HubSize.Z / 2),
			color = C(190, 180, 165),
		})
	end
	part(decor, {
		name = "BackWall",
		size = V(W.HubSize.X, 4, 2),
		cf = V(0, 2, hubZ0 + 1),
		color = C(190, 180, 165),
	})
	return hub
end

----------------------------------------------------------------------
-- Plots
----------------------------------------------------------------------
local SLOT_LAYOUT = {
	-- tier 1 (y = 6), tier 2 (y = 12), tier 3 (y = 18); local to plot center
	V(-8, 6.3, -21),
	V(0, 6.3, -21),
	V(8, 6.3, -21),
	V(-6.5, 12.3, -16),
	V(0, 12.3, -16),
	V(6.5, 12.3, -16),
	V(-3, 18.3, -11),
	V(3, 18.3, -11),
}

local function buildTower(plot: Model, O: CFrame, accent: Color3)
	local tower = model("Tower", plot)
	local stone = C(215, 205, 185)
	local stone2 = C(185, 175, 160)
	local function p(o)
		o.cf = O * Rig.toCF(o.cf)
		return part(tower, o)
	end
	local t1 = p({ name = "Tier1", size = V(26, 5, 16), cf = V(0, FLOOR_TOP + 2.5, -16), color = stone })
	p({ name = "Tier2", size = V(20, 6, 10), cf = V(0, FLOOR_TOP + 8, -13), color = stone2 })
	p({ name = "Tier3", size = V(12, 6, 6), cf = V(0, FLOOR_TOP + 14, -11), color = stone })
	-- trims
	p({ name = "Trim", size = V(26.6, 0.6, 16.6), cf = V(0, FLOOR_TOP + 4.8, -16), color = accent })
	p({ name = "Trim", size = V(20.6, 0.6, 10.6), cf = V(0, FLOOR_TOP + 10.8, -13), color = accent })
	p({ name = "Trim", size = V(12.6, 0.6, 6.6), cf = V(0, FLOOR_TOP + 16.8, -11), color = accent })
	-- merlons along tier-1 sides
	for _, sx in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -22, -18, -14, -10 }) do
			p({ name = "Merlon", size = V(1.6, 1.6, 1.6), cf = V(sx * 12.2, FLOOR_TOP + 5.8, z), color = stone2 })
		end
		-- corner turrets with pointy roofs
		local tx, tz = sx * 14, -7
		p({
			name = "Turret",
			shape = "Cylinder",
			size = V(16, 5, 5),
			cf = CFrame.new(tx, FLOOR_TOP + 8, tz) * Rig.CYL_UP,
			color = stone,
		})
		p({ name = "TurretWindow", size = V(1.2, 2, 0.4), cf = V(tx, FLOOR_TOP + 11, tz - 2.45), color = C(60, 50, 70) })
		for _, sh in ipairs(Rig.spikeShapes(CFrame.new(tx, FLOOR_TOP + 19, tz), 6, 6, 6)) do
			p({ name = "TurretRoof", shape = "Wedge", size = sh.size, cf = sh.cf, color = accent })
		end
		for _, sh in ipairs(Rig.spikeShapes(CFrame.new(tx, FLOOR_TOP + 19, tz) * CFrame.Angles(0, math.pi / 2, 0), 6, 6, 6)) do
			p({ name = "TurretRoof", shape = "Wedge", size = sh.size, cf = sh.cf, color = accent })
		end
	end
	-- windows / door on the monster-facing side and a banner
	for _, x in ipairs({ -5, 5 }) do
		p({ name = "Window", size = V(2, 2.6, 0.3), cf = V(x, FLOOR_TOP + 14.5, -14.05), color = C(60, 50, 70) })
	end
	p({ name = "Door", size = V(4, 4, 0.3), cf = V(0, FLOOR_TOP + 2, -7.9), color = C(120, 80, 50) })
	p({ name = "Banner", size = V(3, 5, 0.2), cf = V(0, FLOOR_TOP + 8.5, -18.1), color = accent })
	-- flag on top
	p({ name = "FlagPole", size = V(0.4, 8, 0.4), cf = V(5.2, FLOOR_TOP + 21, -8.6), color = C(90, 80, 70) })
	p({ name = "Flag", size = V(4, 2.4, 0.2), cf = V(3.2, FLOOR_TOP + 23.5, -8.6), color = accent })

	local slots = folder("Slots", tower)
	for i, pos in ipairs(SLOT_LAYOUT) do
		local slot = part(slots, {
			name = "Slot" .. i,
			size = V(4.5, 0.6, 4.5),
			cf = O * CFrame.new(pos), -- identity rotation: LookVector = -Z = toward the monster path
			color = accent,
			material = Enum.Material.Neon,
			transparency = (i > Config.TowerSlots.Start) and 1 or 0,
		})
		slot:SetAttribute("SlotIndex", i)
	end
	tower.PrimaryPart = t1
	return tower
end

local function buildPlot(plots: Instance, index: number)
	local px = (index - (W.MaxPlayers + 1) / 2) * W.PlotSpacing
	local O = CFrame.new(px, 0, W.PlotRowZ)
	local half = W.PlotSize.Z / 2
	local halfX = W.PlotSize.X / 2
	local accent = PLOT_ACCENTS[(index - 1) % #PLOT_ACCENTS + 1]

	local plot = model("Plot" .. index, plots)
	plot:SetAttribute("PlotIndex", index)
	local function at(x, y, z)
		return O * CFrame.new(x, y, z)
	end

	local floor = part(plot, {
		name = "Floor",
		size = W.PlotSize,
		cf = at(0, FLOOR_TOP - W.PlotSize.Y / 2, 0),
		color = C(205, 195, 165),
	})
	plot.PrimaryPart = floor

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnLocation"
	spawn.Size = V(8, 1, 8)
	spawn.CFrame = at(0, FLOOR_TOP + 0.5, half - 9)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Color = accent
	spawn.Material = Enum.Material.SmoothPlastic
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.BottomSurface = Enum.SurfaceType.Smooth
	spawn.Parent = plot

	-- owner sign (faces the hub / road, +Z)
	local sign = part(plot, {
		name = "Sign",
		size = V(18, 5, 1),
		cf = at(0, FLOOR_TOP + 7, half - 1.5),
		color = C(50, 40, 40),
	})
	textGui(sign, Enum.NormalId.Back, "Unclaimed", "OwnerLabel", C(255, 255, 255))

	-- hatch pads
	local pads = folder("HatchPads", plot)
	local padX = { -18, -6, 6, 18 }
	for i = 1, Config.HatchPads do
		local x = padX[i] or (i - 2.5) * 12
		local pad = part(pads, {
			name = "Pad" .. i,
			size = V(5, 0.8, 5),
			cf = at(x, FLOOR_TOP + 0.4, 14),
			color = C(255, 235, 170),
		})
		pad:SetAttribute("PadIndex", i)
	end

	buildTower(plot, O, accent)

	-- wall at the back (monster side) with the HitZone just outside it
	local wall = model("Wall", plot)
	local wallZ = -half + 2.5
	local wallMain = part(wall, {
		name = "WallBody",
		size = V(W.PlotSize.X - 6, 4, 2),
		cf = at(0, FLOOR_TOP + 2, wallZ),
		color = C(185, 175, 160),
	})
	for k = -6, 6 do
		part(wall, {
			name = "Crenel",
			size = V(2, 1.4, 2.2),
			cf = at(k * 5, FLOOR_TOP + 4.7, wallZ),
			color = C(205, 195, 180),
		})
	end
	local hitZone = part(wall, {
		name = "HitZone",
		size = V(44, 8, 5),
		cf = at(0, 4, -half - 1.5),
		transparency = 1,
		canCollide = false,
		castShadow = false,
	})
	wall.PrimaryPart = wallMain

	-- monster path: from the hub's back edge straight to the HitZone (own lane, never crosses plots)
	local path = folder("MonsterPath", plot)
	local hubBackZ = W.RedLineZ - W.HubSize.Z
	local startZ = hubBackZ + 6
	local endZ = hitZone.Position.Z
	local nodes = { startZ, (startZ + endZ) / 2, endZ }
	for i, z in ipairs(nodes) do
		part(path, {
			name = "Node" .. i,
			size = V(1, 1, 1),
			cf = CFrame.new(px, 3, z),
			transparency = 1,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
		})
	end

	-- decor: nests around pads, hedges, monster gate
	local decor = folder("Decor", plot)
	for _, x in ipairs(padX) do
		for _, d in ipairs({ { 0, -3 }, { 0, 3 }, { -3, 0 }, { 3, 0 } }) do
			local horizontal = d[1] == 0
			part(decor, {
				name = "Nest",
				size = horizontal and V(6.5, 1.2, 1) or V(1, 1.2, 6.5),
				cf = at(x + d[1], FLOOR_TOP + 0.6, 14 + d[2]),
				color = C(200, 160, 90),
				material = Enum.Material.Wood,
			})
		end
	end
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, {
			name = "Hedge",
			size = V(2.5, 3, W.PlotSize.Z - 14),
			cf = at(sx * (halfX - 1.5), FLOOR_TOP + 1.5, 0),
			color = C(80, 170, 75),
			material = Enum.Material.Grass,
		})
		part(decor, {
			name = "SignPost",
			size = V(1, 9, 1),
			cf = at(sx * 8.5, FLOOR_TOP + 4.5, half - 1.5),
			color = C(120, 85, 60),
		})
	end
	-- monster gate at the back edge of the hub, in this plot's lane
	local gx, gz = px, hubBackZ + 2
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, { name = "GatePillar", size = V(3, 12, 3), cf = CFrame.new(gx + sx * 8, 6, gz), color = C(60, 50, 60) })
	end
	part(decor, { name = "GateTop", size = V(19, 3, 3), cf = CFrame.new(gx, 13.5, gz), color = C(60, 50, 60) })
	part(decor, {
		name = "GateDark",
		size = V(13, 11, 0.5),
		cf = CFrame.new(gx, 5.5, gz - 0.8),
		color = C(20, 10, 25),
		canCollide = false,
	})
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, {
			name = "GateEye",
			shape = "Ball",
			size = V(1, 1, 1),
			cf = CFrame.new(gx + sx * 1.5, 8, gz - 1.2),
			color = C(255, 40, 40),
			material = Enum.Material.Neon,
			canCollide = false,
		})
	end
	return plot
end

----------------------------------------------------------------------
-- Road zones
----------------------------------------------------------------------
local ZONE_DECOR = {}

ZONE_DECOR.Meadow = function(decor, z0, L, rng, side)
	for k = 1, 4 do
		place(Props.Tree(CFrame.new(side * rng:NextNumber(30, 70), 0, z0 + (k - 0.5) * L / 4 + rng:NextNumber(-8, 8)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.Bush(CFrame.new(side * rng:NextNumber(25, 45), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 2 do
		place(Props.Mushroom(CFrame.new(side * rng:NextNumber(24, 60), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 6 do
		place(Props.Flower(CFrame.new(side * rng:NextNumber(23, 50), 0, z0 + rng:NextNumber(3, L - 3)), rng), decor)
	end
end

ZONE_DECOR.Frost = function(decor, z0, L, rng, side)
	for k = 1, 3 do
		place(Props.SnowPine(CFrame.new(side * rng:NextNumber(30, 70), 0, z0 + (k - 0.5) * L / 3 + rng:NextNumber(-10, 10)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.IceSpike(CFrame.new(side * rng:NextNumber(25, 55), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	place(Props.SnowRock(CFrame.new(side * rng:NextNumber(25, 60), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
end

ZONE_DECOR.Volcano = function(decor, z0, L, rng, side)
	for _ = 1, 4 do
		place(Props.LavaRock(CFrame.new(side * rng:NextNumber(25, 65), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for k = 1, 2 do
		place(Props.LavaPool(CFrame.new(side * rng:NextNumber(32, 60), 0, z0 + k * L / 3), rng), decor)
	end
	if side > 0 then
		place(Props.Volcano(CFrame.new(95, 0, z0 + L / 2)), decor)
	end
end

ZONE_DECOR.City = function(decor, z0, L, rng, side)
	for k = 1, 3 do
		local x = side * (W.RoadWidth / 2 + 18 + rng:NextNumber(0, 20))
		place(Props.NeonBuilding(CFrame.new(x, 0, z0 + (k - 0.5) * L / 3), rng), decor)
	end
	for k = 1, 3 do
		local light = Props.StreetLight(
			CFrame.new(side * (W.RoadWidth / 2 + 2.5), 0, z0 + (k - 0.5) * L / 3) * CFrame.Angles(0, side * math.pi / 2, 0),
			side > 0 and C(0, 255, 220) or C(255, 60, 200)
		)
		place(light, decor)
	end
	if side < 0 then
		place(Props.Billboard(CFrame.new(-(W.RoadWidth / 2 + 12), 0, z0 + 40) * CFrame.Angles(0, -math.pi / 2, 0), "EGG HEIST"), decor)
	end
end

ZONE_DECOR.Void = function(decor, z0, L, rng, side)
	for _ = 1, 4 do
		place(Props.VoidCrystal(CFrame.new(side * rng:NextNumber(26, 65), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.FloatingRock(CFrame.new(side * rng:NextNumber(35, 80), 0, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
end

-- flat, non-colliding accents on the road surface (outside the pedestal / guardian middle area)
local function roadAccents(decor, zoneId, z0, L, theme, rng)
	local half = W.RoadWidth / 2
	local function flat(name, size, x, z, color, material, rot)
		part(decor, {
			name = name,
			size = size,
			cf = CFrame.new(x, 0.06, z) * CFrame.Angles(0, rot or 0, 0),
			color = color,
			material = material,
			canCollide = false,
			canQuery = false,
		})
	end
	local zs = { z0 + 14, z0 + 26, z0 + L - 12 }
	for _, z in ipairs(zs) do
		for _, sx in ipairs({ -1, 1 }) do
			local x = sx * rng:NextNumber(half - 8, half - 3)
			if zoneId == "Meadow" then
				place(Props.Flower(CFrame.new(x, 0, z), rng), decor)
			elseif zoneId == "Frost" then
				flat("IcePatch", V(rng:NextNumber(4, 7), 0.1, rng:NextNumber(4, 8)), x, z, C(200, 235, 255), Enum.Material.Ice, rng:NextNumber(0, 3))
			elseif zoneId == "Volcano" then
				flat("LavaCrack", V(0.6, 0.1, rng:NextNumber(5, 9)), x, z, C(255, 110, 30), Enum.Material.Neon, rng:NextNumber(-0.8, 0.8))
			elseif zoneId == "City" then
				flat("LaneMark", V(1, 0.1, 6), sx * 6, z, theme.accent, Enum.Material.Neon)
			else
				flat("Rune", V(2.5, 0.1, 2.5), x, z, theme.accent, Enum.Material.Neon, math.pi / 4)
			end
		end
	end
end

local function buildZone(road: Instance, index: number)
	local zoneCfg = Config.Zones[index]
	local theme = Config.ZoneThemes[zoneCfg.id]
	local L = W.ZoneLength
	local z0 = W.RedLineZ + (index - 1) * L
	local zMid = z0 + L / 2
	local half = W.RoadWidth / 2
	local rng = Random.new(1000 + index * 77)

	local zone = model("Zone" .. index, road)
	zone:SetAttribute("ZoneIndex", index)
	zone:SetAttribute("ZoneId", zoneCfg.id)

	local ground = part(zone, {
		name = "Ground",
		size = V(W.RoadWidth, 1, L),
		cf = V(0, -0.5, zMid),
		color = theme.ground,
		material = theme.material,
	})
	zone.PrimaryPart = ground

	local decor = folder("Decor", zone)
	-- shoulders (out of bounds scenery ground) + rails
	local shoulderW = 90
	local h, s, v = theme.ground:ToHSV()
	local shoulderCol = Color3.fromHSV(h, s, math.clamp(v * 0.85, 0, 1))
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, {
			name = "Shoulder",
			size = V(shoulderW, 1, L),
			cf = V(sx * (half + shoulderW / 2), -0.6, zMid),
			color = shoulderCol,
			material = theme.material,
		})
		part(decor, {
			name = "Rail",
			size = V(1.5, 4, L),
			cf = V(sx * (half + 0.75), 2, zMid),
			color = theme.accent,
			material = (zoneCfg.id == "City" or zoneCfg.id == "Void") and Enum.Material.Neon or Enum.Material.SmoothPlastic,
		})
		for k = 0, 3 do
			part(decor, {
				name = "RailPost",
				size = V(2.2, 5.5, 2.2),
				cf = V(sx * (half + 0.75), 2.75, z0 + k * L / 4 + 2),
				color = Color3.fromHSV(h, s * 0.6, math.clamp(v * 0.7, 0, 1)),
			})
		end
		local fn = ZONE_DECOR[zoneCfg.id]
		if fn then
			fn(decor, z0, L, rng, sx)
		end
	end
	roadAccents(decor, zoneCfg.id, z0, L, theme, rng)

	-- entrance arch with the zone's display name
	place(Props.Arch(CFrame.new(0, 0, z0 + 3), W.RoadWidth + 4, zoneCfg.displayName, theme.ground:Lerp(C(40, 40, 40), 0.35), theme.accent), decor)

	-- pedestals (middle third), triangle facing the player
	local pedestals = folder("Pedestals", zone)
	local pedPos = { V(-11, 0, z0 + L * 0.45), V(0, 0, z0 + L * 0.53), V(11, 0, z0 + L * 0.45) }
	for n = 1, Config.EggsPerZone do
		local pos = pedPos[n] or V((n - 2) * 11, 0, z0 + L * 0.5)
		local ped = part(pedestals, {
			name = "Pedestal" .. n,
			size = V(5, 3, 5),
			cf = pos + V(0, 1.5, 0),
			color = C(240, 235, 225),
			material = Enum.Material.Marble,
		})
		ped:SetAttribute("PedestalId", ("Z%dP%d"):format(index, n))
		part(decor, {
			name = "PedestalBase",
			shape = "Cylinder",
			size = V(0.4, 8, 8),
			cf = CFrame.new(pos + V(0, 0.2, 0)) * Rig.CYL_UP,
			color = theme.accent,
			canCollide = false,
		})
		part(decor, {
			name = "PedestalRim",
			size = V(5.6, 0.5, 5.6),
			cf = pos + V(0, 2.8, 0),
			color = theme.accent,
			material = Enum.Material.Neon,
			canCollide = false,
		})
	end

	-- guardian home: behind the pedestals, facing them (-Z). Position is at ground level (Y = 0).
	local spawnZ = z0 + L * 0.76
	part(zone, {
		name = "GuardianSpawn",
		size = V(6, 1, 6),
		cf = CFrame.lookAt(V(0, 0, spawnZ), V(0, 0, spawnZ - 1)),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
	})
	part(decor, {
		name = "GuardianNest",
		shape = "Cylinder",
		size = V(0.3, 26, 26),
		cf = CFrame.new(0, 0.1, spawnZ) * Rig.CYL_UP,
		color = theme.ground:Lerp(C(0, 0, 0), 0.3),
		material = theme.material,
		canCollide = false,
	})

	if index == #Config.Zones then
		-- end of the road: a glowing portal wall
		local endZ = z0 + L
		part(decor, { name = "EndWall", size = V(W.RoadWidth + 10, 30, 3), cf = V(0, 15, endZ + 1.5), color = C(25, 12, 40) })
		local portal = part(decor, {
			name = "Portal",
			shape = "Cylinder",
			size = V(0.5, 22, 22),
			cf = CFrame.new(0, 14, endZ - 0.2) * CFrame.Angles(0, math.pi / 2, 0),
			color = theme.accent,
			material = Enum.Material.Neon,
			canCollide = false,
		})
		Rig.addLight(portal, theme.accent, 3, 40)
	end
	return zone
end

----------------------------------------------------------------------
-- Build
----------------------------------------------------------------------
-- Remove Studio's default Baseplate template parts: their top face sits at Y = 0,
-- exactly where our hub floor and road ground are, which causes z-fighting (flicker).
local function removeDefaultBaseplate()
	for _, name in { "Baseplate", "Base" } do
		local inst = workspace:FindFirstChild(name)
		if inst and inst:IsA("BasePart") then
			inst:Destroy()
		end
	end
end

function WorldBuilder.build(): Model
	removeDefaultBaseplate()
	local existing = workspace:FindFirstChild("Map")
	if existing then
		existing:Destroy()
	end
	local map = Instance.new("Model")
	map.Name = "Map"

	buildHub(map)

	local roadHalf = W.RoadWidth / 2
	local redLine = part(map, {
		name = "RedLine",
		size = V(W.RoadWidth, 0.3, 2),
		cf = V(0, 0.15, W.RedLineZ),
		color = C(255, 30, 30),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
	})
	Rig.addLight(redLine, C(255, 40, 40), 1.5, 14)

	local barrier = part(map, {
		name = "RoadBarrier",
		size = V(W.RoadWidth, 20, 1),
		cf = V(0, 10, W.RedLineZ + 0.5),
		color = C(255, 50, 50),
		material = Enum.Material.ForceField,
		transparency = 1,
		canCollide = false,
		castShadow = false,
	})
	barrier.CanQuery = false

	local plots = folder("Plots", map)
	for i = 1, W.MaxPlayers do
		buildPlot(plots, i)
	end

	local road = folder("Road", map)
	for i = 1, #Config.Zones do
		buildZone(road, i)
	end

	-- invisible collision bounds (players can jump ~7 studs; these are tall)
	local bounds = folder("Bounds", map)
	local roadLen = #Config.Zones * W.ZoneLength
	local halfX = W.HubSize.X / 2
	for _, sx in ipairs({ -1, 1 }) do
		invisibleWall(bounds, "RoadSide", V(2, 80, roadLen), V(sx * (roadHalf + 1), 40, W.RedLineZ + roadLen / 2))
		local segLen = halfX - roadHalf
		invisibleWall(bounds, "SafeLine", V(segLen, 80, 2), V(sx * (roadHalf + segLen / 2), 40, W.RedLineZ + 1.5))
		invisibleWall(bounds, "HubSide", V(2, 80, W.HubSize.Z), V(sx * (halfX + 1), 40, W.RedLineZ - W.HubSize.Z / 2))
	end
	invisibleWall(bounds, "RoadEnd", V(W.RoadWidth, 80, 2), V(0, 40, W.RedLineZ + roadLen + 1))
	invisibleWall(bounds, "HubBack", V(W.HubSize.X, 80, 2), V(0, 40, W.RedLineZ - W.HubSize.Z - 1))

	map.Parent = workspace
	return map
end

return WorldBuilder
