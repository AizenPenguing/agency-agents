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
--   * Each zone has a guardian den cut into the road edge (odd zones left, even zones right), outside
--     the running lane and open toward it; GuardianSpawn sits in the den facing the road centre.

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
		size = V(0.2, math.max(60, W.RoadWidth * 0.85), math.max(60, W.RoadWidth * 0.85)),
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
	-- lamps flank the road opening (outside the entry runway so the whole road width stays open)
	for _, sx in ipairs({ -1, 1 }) do
		place(Props.LampPost(CFrame.new(sx * (roadHalf + 6), 0, W.RedLineZ - 6)), decor)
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

	-- HP bar anchor (contract: Plot.Tower.HpAnchor). Invisible, above the flag; the UI adorns a
	-- BillboardGui here. Non-colliding / non-queryable so it never blocks anything.
	p({
		name = "HpAnchor",
		size = V(1, 1, 1),
		cf = V(0, FLOOR_TOP + 29, -13),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
	})

	-- Optional "damaged" look (client/UI may toggle; nothing requires it). Every part starts hidden
	-- (Transparency 1) and carries attribute DamageStage: 1 = show at <= 50% HP, 2 = show at <= 25% HP /
	-- TowerDestroyed. To show a part set Transparency to its "ShownTransparency" attribute.
	local damage = folder("Damage", tower)
	local function dmg(stage, o)
		o.transparency = 1
		o.canCollide = false
		o.canQuery = false
		o.canTouch = false
		o.castShadow = false
		local d = p(o)
		d.Parent = damage
		d:SetAttribute("DamageStage", stage)
		d:SetAttribute("ShownTransparency", 0)
		return d
	end
	local crack = C(45, 38, 40)
	dmg(1, { name = "Crack", size = V(0.4, 4, 0.2), cf = CFrame.new(-6, FLOOR_TOP + 2.6, -7.92) * CFrame.Angles(0, 0, 0.5), color = crack })
	dmg(1, { name = "Crack", size = V(0.4, 3, 0.2), cf = CFrame.new(7, FLOOR_TOP + 3, -7.92) * CFrame.Angles(0, 0, -0.6), color = crack })
	dmg(1, { name = "Crack", size = V(0.4, 3.5, 0.2), cf = CFrame.new(-3, FLOOR_TOP + 8.5, -24.15) * CFrame.Angles(0, 0, 0.4), color = crack })
	dmg(2, { name = "Crack", size = V(0.4, 4, 0.2), cf = CFrame.new(4, FLOOR_TOP + 14, -7.95) * CFrame.Angles(0, 0, -0.4), color = crack })
	dmg(2, { name = "Rubble", size = V(2.2, 1.4, 1.8), cf = CFrame.new(-9, FLOOR_TOP + 0.7, -6) * CFrame.Angles(0.3, 0.6, 0.2), color = stone2 })
	dmg(2, { name = "Rubble", size = V(1.6, 1, 1.4), cf = CFrame.new(10, FLOOR_TOP + 0.5, -5.5) * CFrame.Angles(0.2, -0.5, 0.4), color = stone })
	local smokeAt = dmg(2, { name = "SmokeSource", size = V(1, 1, 1), cf = V(0, FLOOR_TOP + 17.5, -11), color = crack })
	smokeAt:SetAttribute("ShownTransparency", 1)
	local smoke = Instance.new("Smoke")
	smoke.Name = "DamageSmoke"
	smoke.Enabled = false -- toggle Enabled together with the stage-2 parts
	smoke.Color = C(70, 65, 65)
	smoke.Opacity = 0.35
	smoke.RiseVelocity = 6
	smoke.Size = 6
	smoke.Parent = smokeAt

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
-- Guardian dens: a nook OUTSIDE the running lane, cut into the road edge (alternating left/right),
-- open toward the road. Den-local frame: X runs along the road, +Z points away from the road
-- (outward), so LookVector (-Z) faces the road centre. Guardians (~16-21 tall, footprint up to
-- 26 x 31 studs) sleep with their pivot at DEN.guard studs from the lane edge.
local DEN = {
	depth = 38, -- outward from the lane edge (interior)
	len = 40, -- along the road (interior)
	wall = 2, -- wall thickness
	guard = 17, -- guardian pivot distance from the lane edge
	margin = 8, -- keep zone decor this far from the den
}

local function zoneStart(index: number): number
	return W.RedLineZ + (index - 1) * W.ZoneLength
end

-- side (-1 = left / -X, 1 = right / +X), den centre Z, and the den-local CFrame at the lane edge
local function denOf(index: number)
	local side = (index % 2 == 1) and -1 or 1
	local zc = zoneStart(index) + W.ZoneLength * 0.5
	local frame = CFrame.new(side * W.RoadWidth / 2, 0, zc) * CFrame.Angles(0, side * math.pi / 2, 0)
	return side, zc, frame
end

local ZONE_DECOR = {}

-- `spot(a, b, z)`: ground CFrame `a..b` studs outside the lane edge on this side, pushed past the
-- den when it would land in (or right next to) it. Decor never sits in the running lane.
ZONE_DECOR.Meadow = function(decor, z0, L, rng, spot)
	for k = 1, 4 do
		place(Props.Tree(spot(10, 50, z0 + (k - 0.5) * L / 4 + rng:NextNumber(-8, 8)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.Bush(spot(5, 25, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 2 do
		place(Props.Mushroom(spot(7, 40, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 6 do
		place(Props.Flower(spot(3, 30, z0 + rng:NextNumber(3, L - 3)), rng), decor)
	end
end

ZONE_DECOR.Frost = function(decor, z0, L, rng, spot)
	for k = 1, 3 do
		place(Props.SnowPine(spot(10, 50, z0 + (k - 0.5) * L / 3 + rng:NextNumber(-10, 10)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.IceSpike(spot(8, 35, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	place(Props.SnowRock(spot(6, 40, z0 + rng:NextNumber(5, L - 5)), rng), decor)
end

ZONE_DECOR.Volcano = function(decor, z0, L, rng, spot, side)
	for _ = 1, 4 do
		place(Props.LavaRock(spot(7, 45, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for k = 1, 2 do
		place(Props.LavaPool(spot(12, 40, z0 + k * L / 3), rng), decor)
	end
	if side > 0 then
		place(Props.Volcano(CFrame.new(W.RoadWidth / 2 + 72, 0, z0 + L / 2)), decor)
	end
end

ZONE_DECOR.City = function(decor, z0, L, rng, _spot, side, denSide, zc)
	local half = W.RoadWidth / 2
	for k = 1, 3 do
		local z = z0 + (k - 0.5) * L / 3
		local off = 18 + rng:NextNumber(0, 20)
		if side == denSide and math.abs(z - zc) < DEN.len / 2 + DEN.margin + 11 then
			off = DEN.depth + DEN.wall + DEN.margin + 12 + rng:NextNumber(0, 10)
		end
		place(Props.NeonBuilding(CFrame.new(side * (half + off), 0, z), rng), decor)
	end
	for k = 1, 3 do
		local z = z0 + (k - 0.5) * L / 3
		-- no street light in the den mouth (the guardian runs out there)
		if not (side == denSide and math.abs(z - zc) < DEN.len / 2 + 3) then
			local light = Props.StreetLight(
				CFrame.new(side * (half + 2.5), 0, z) * CFrame.Angles(0, side * math.pi / 2, 0),
				side > 0 and C(0, 255, 220) or C(255, 60, 200)
			)
			place(light, decor)
		end
	end
	if side < 0 and denSide > 0 then
		place(Props.Billboard(CFrame.new(-(half + 12), 0, z0 + 40) * CFrame.Angles(0, -math.pi / 2, 0), "EGG HEIST"), decor)
	end
end

ZONE_DECOR.Void = function(decor, z0, L, rng, spot)
	for _ = 1, 4 do
		place(Props.VoidCrystal(spot(8, 45, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
	for _ = 1, 3 do
		place(Props.FloatingRock(spot(15, 60, z0 + rng:NextNumber(5, L - 5)), rng), decor)
	end
end

-- flat, non-colliding accents on the road surface hugging the lane edges (never block running)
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
				place(Props.Flower(CFrame.new(x, 0, z), rng), decor) -- non-colliding
			elseif zoneId == "Frost" then
				flat("IcePatch", V(rng:NextNumber(4, 7), 0.1, rng:NextNumber(4, 8)), x, z, C(200, 235, 255), Enum.Material.Ice, rng:NextNumber(0, 3))
			elseif zoneId == "Volcano" then
				flat("LavaCrack", V(0.6, 0.1, rng:NextNumber(5, 9)), x, z, C(255, 110, 30), Enum.Material.Neon, rng:NextNumber(-0.8, 0.8))
			elseif zoneId == "City" then
				flat("LaneMark", V(1, 0.1, 6), sx * half / 3, z, theme.accent, Enum.Material.Neon)
			else
				flat("Rune", V(2.5, 0.1, 2.5), x, z, theme.accent, Enum.Material.Neon, math.pi / 4)
			end
		end
	end
end

----------------------------------------------------------------------
-- Guardian dens (themed). All coordinates are den-local (see DEN above).
----------------------------------------------------------------------
local DEN_THEMES = {}

DEN_THEMES.Meadow = function(dp, den, F, _theme, rng) -- moss bed in a hedge-ringed hollow
	local D, H, T = DEN.depth, DEN.len / 2, DEN.wall
	local hedge = C(70, 150, 60)
	for k = 0, 4 do
		dp({ name = "HedgeTop", shape = "Sphere", size = V(7, 6, 7), cf = V(-H + 2 + k * (2 * H - 4) / 4, 7, D + T / 2), color = hedge, material = Enum.Material.Grass, canCollide = false })
	end
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 2 do
			dp({ name = "HedgeTop", shape = "Sphere", size = V(6, 5.5, 7), cf = V(sx * (H + T / 2), 6.8, 6 + k * 14), color = hedge, material = Enum.Material.Grass, canCollide = false })
		end
		place(Props.Mushroom(F * CFrame.new(sx * (H - 4), 0, D - 4), rng), den)
		place(Props.Flower(F * CFrame.new(sx * (H - 2.5), 0, 2.5), rng), den)
	end
	dp({ name = "GuardianNest", shape = "Cylinder", size = V(0.4, 26, 26), cf = CFrame.new(0, 0.1, DEN.guard) * Rig.CYL_UP, color = C(85, 160, 65), material = Enum.Material.Grass, canCollide = false })
	for k = 0, 7 do
		local a = k * math.pi / 4
		dp({ name = "MossTuft", shape = "Sphere", size = V(2.6, 1.6, 2.6), cf = V(math.cos(a) * 13.5, 0.5, DEN.guard + math.sin(a) * 13.5), color = C(110, 185, 75), material = Enum.Material.Grass, canCollide = false })
	end
	return { wallH = 8, wallColor = C(95, 75, 55), wallMat = Enum.Material.Ground, floorColor = C(95, 165, 75), floorMat = Enum.Material.Grass }
end

DEN_THEMES.Frost = function(dp, den, F, _theme, rng) -- ice cave mouth
	local D, H, T = DEN.depth, DEN.len / 2, DEN.wall
	local roofY = 25
	dp({ name = "CaveRoof", size = V(2 * H + 2 * T, 2, D - 8 + T), cf = V(0, roofY + 1, (D + T + 8) / 2), color = C(185, 225, 250), material = Enum.Material.Glacier })
	dp({ name = "SnowCap", size = V(2 * H + 2 * T + 1, 1.5, D - 6 + T), cf = V(0, roofY + 2.75, (D + T + 8) / 2), color = C(245, 250, 255), material = Enum.Material.Snow })
	for k = 0, 3 do
		local lx = -H + 5 + k * (2 * H - 10) / 3
		local len = 2.5 + rng:NextNumber(0, 1.5) -- bottoms stay >= 21.5 studs (guardian clearance)
		Props.crossSpike(den, F, CFrame.new(lx, roofY - len / 2, 9) * CFrame.Angles(math.pi, 0, 0), 1.6, len, {
			name = "Icicle",
			color = C(200, 240, 255),
			material = Enum.Material.Glass,
			transparency = 0.15,
		})
	end
	for _, sx in ipairs({ -1, 1 }) do
		dp({ name = "SnowDrift", shape = "Sphere", size = V(7, 3, 8), cf = V(sx * (H - 2), 0.6, 4.5), color = C(245, 250, 255), material = Enum.Material.Snow, canCollide = false })
		dp({ name = "SnowDrift", shape = "Sphere", size = V(6, 3.5, 10), cf = V(sx * (H - 2), 0.8, D - 6), color = C(235, 245, 255), material = Enum.Material.Snow, canCollide = false })
	end
	local glow = dp({ name = "GuardianNest", shape = "Cylinder", size = V(0.4, 24, 24), cf = CFrame.new(0, 0.1, DEN.guard) * Rig.CYL_UP, color = C(150, 210, 255), material = Enum.Material.Ice, canCollide = false })
	Rig.addLight(glow, C(150, 210, 255), 1, 26)
	return { wallH = roofY, wallColor = C(170, 215, 245), wallMat = Enum.Material.Ice, floorColor = C(225, 240, 255), floorMat = Enum.Material.Snow }
end

DEN_THEMES.Volcano = function(dp, den, F, _theme, rng) -- lava rock nest
	local D, H = DEN.depth, DEN.len / 2
	for _, pos in ipairs({ V(-H + 3, 12, D + 1), V(0, 12, D + 1), V(H - 3, 12, D + 1), V(-H - 1, 12, 14), V(H + 1, 12, 26) }) do
		place(Props.LavaRock(F * CFrame.new(pos), rng), den)
	end
	for _, sx in ipairs({ -1, 1 }) do
		place(Props.LavaRock(F * CFrame.new(sx * (H - 3), 0, 5), rng), den)
	end
	dp({ name = "NestRim", shape = "Cylinder", size = V(0.6, 27, 27), cf = CFrame.new(0, 0.15, DEN.guard) * Rig.CYL_UP, color = C(40, 28, 28), material = Enum.Material.Basalt, canCollide = false })
	local lava = dp({ name = "GuardianNest", shape = "Cylinder", size = V(0.6, 21, 21), cf = CFrame.new(0, 0.2, DEN.guard) * Rig.CYL_UP, color = C(255, 95, 20), material = Enum.Material.Neon, canCollide = false })
	Rig.addLight(lava, C(255, 110, 30), 2, 30)
	for k = 0, 3 do
		local a = k * math.pi / 2 + 0.6
		dp({
			name = "LavaCrack",
			size = V(0.7, 0.1, 9),
			cf = CFrame.new(math.cos(a) * 17, 0.06, DEN.guard + math.sin(a) * 15) * CFrame.Angles(0, -a + math.pi / 2, 0),
			color = C(255, 120, 30),
			material = Enum.Material.Neon,
			canCollide = false,
			canQuery = false,
		})
	end
	return { wallH = 12, wallColor = C(55, 40, 40), wallMat = Enum.Material.Basalt, floorColor = C(45, 32, 32), floorMat = Enum.Material.Basalt }
end

DEN_THEMES.City = function(dp, _den, _F, theme, _rng) -- scrap-metal garage
	local D, H, T = DEN.depth, DEN.len / 2, DEN.wall
	local roofY = 25
	local steel = C(105, 110, 120)
	dp({ name = "GarageRoof", size = V(2 * H + 2 * T, 2, D + T), cf = V(0, roofY + 1, (D + T) / 2), color = C(80, 85, 95), material = Enum.Material.Metal })
	dp({ name = "Shutter", size = V(2 * H, 2.5, 1), cf = V(0, roofY - 1.25, 0.8), color = C(150, 155, 165), material = Enum.Material.Metal })
	for k = 0, 7 do
		dp({
			name = "HazardStripe",
			size = V(2 * H / 8, 0.1, 2.5),
			cf = V(-H + (k + 0.5) * 2 * H / 8, 0.06, 1.5),
			color = (k % 2 == 0) and C(255, 205, 40) or C(30, 30, 30),
			canCollide = false,
			canQuery = false,
		})
	end
	local sign = dp({ name = "GarageSign", size = V(18, 3, 0.5), cf = V(0, roofY + 4, 0.5), color = C(25, 25, 35) })
	textGui(sign, Enum.NormalId.Front, "SCRAP GARAGE", "Label", theme.accent)
	local lamp = dp({ name = "CeilingLamp", size = V(10, 0.5, 2), cf = V(0, roofY - 0.25, DEN.guard), color = theme.accent, material = Enum.Material.Neon, canCollide = false })
	Rig.addLight(lamp, theme.accent, 1.5, 30)
	for _, sx in ipairs({ -1, 1 }) do
		for k = 0, 1 do
			dp({ name = "Tire", shape = "Cylinder", size = V(1.6, 5, 5), cf = CFrame.new(sx * (H - 3.5), 0.8 + k * 1.6, D - 4) * Rig.CYL_UP, color = C(25, 25, 28), material = Enum.Material.Rubber })
		end
		dp({ name = "Scrap", size = V(4, 2.5, 3), cf = CFrame.new(sx * (H - 3), 1.2, D - 12) * CFrame.Angles(0.2, sx * 0.5, 0.3), color = steel, material = Enum.Material.DiamondPlate, canCollide = false })
		dp({ name = "Scrap", size = V(2.5, 1.5, 5), cf = CFrame.new(sx * (H - 2.5), 0.7, 5) * CFrame.Angles(0, sx * 0.3, 0.2), color = C(150, 90, 60), material = Enum.Material.CorrodedMetal, canCollide = false })
	end
	dp({ name = "OilStain", shape = "Cylinder", size = V(0.1, 7, 9), cf = CFrame.new(5, 0.07, DEN.guard + 9) * Rig.CYL_UP, color = C(20, 20, 25), canCollide = false, canQuery = false })
	dp({ name = "GuardianNest", shape = "Cylinder", size = V(0.3, 20, 20), cf = CFrame.new(0, 0.1, DEN.guard) * Rig.CYL_UP, color = C(40, 45, 55), material = Enum.Material.DiamondPlate, canCollide = false })
	dp({ name = "ChargeRing", shape = "Cylinder", size = V(0.2, 22, 22), cf = CFrame.new(0, 0.05, DEN.guard) * Rig.CYL_UP, color = theme.accent, material = Enum.Material.Neon, canCollide = false })
	return { wallH = roofY, wallColor = steel, wallMat = Enum.Material.Metal, floorColor = C(60, 60, 70), floorMat = Enum.Material.Concrete }
end

DEN_THEMES.Void = function(dp, den, F, theme, rng) -- void crystal alcove
	local D, H, T = DEN.depth, DEN.len / 2, DEN.wall
	local wallH = 18
	dp({ name = "Trim", size = V(2 * H + 2 * T, 0.6, T + 0.4), cf = V(0, wallH + 0.3, D + T / 2), color = theme.accent, material = Enum.Material.Neon })
	for _, sx in ipairs({ -1, 1 }) do
		dp({ name = "Trim", size = V(T + 0.4, 0.6, D + T), cf = V(sx * (H + T / 2), wallH + 0.3, (D + T) / 2), color = theme.accent, material = Enum.Material.Neon })
		for _, lz in ipairs({ 5, D - 4 }) do
			place(Props.VoidCrystal(F * CFrame.new(sx * (H - 2.5), 0, lz), rng, 3.5), den)
		end
	end
	place(Props.VoidCrystal(F * CFrame.new(0, 0, D + 1), rng, wallH + 3), den)
	local ring = dp({ name = "RuneRing", shape = "Cylinder", size = V(0.2, 26, 26), cf = CFrame.new(0, 0.06, DEN.guard) * Rig.CYL_UP, color = theme.accent, material = Enum.Material.Neon, canCollide = false })
	dp({ name = "GuardianNest", shape = "Cylinder", size = V(0.3, 23, 23), cf = CFrame.new(0, 0.1, DEN.guard) * Rig.CYL_UP, color = C(20, 8, 35), material = Enum.Material.Slate, canCollide = false })
	Rig.addLight(ring, theme.accent, 1.5, 28)
	return { wallH = wallH, wallColor = C(35, 20, 55), wallMat = Enum.Material.Slate, floorColor = C(28, 14, 45), floorMat = Enum.Material.Slate }
end

-- Builds the den model in `decor` and returns the GuardianSpawn CFrame (faces the road centre).
local function buildDen(decor: Instance, index: number, zoneId: string, theme, rng: Random): CFrame
	local _, _, F = denOf(index)
	local D, H, T = DEN.depth, DEN.len / 2, DEN.wall
	local den = model("GuardianDen", decor)
	local function dp(o)
		o.cf = F * Rig.toCF(o.cf)
		return part(den, o)
	end
	local themeFn = DEN_THEMES[zoneId] or DEN_THEMES.Meadow
	local look = themeFn(dp, den, F, theme, rng)
	local floor = dp({ name = "DenFloor", size = V(2 * H, 1, D), cf = V(0, -0.5, D / 2), color = look.floorColor, material = look.floorMat })
	dp({ name = "DenWall", size = V(2 * H + 2 * T, look.wallH, T), cf = V(0, look.wallH / 2, D + T / 2), color = look.wallColor, material = look.wallMat })
	for _, sx in ipairs({ -1, 1 }) do
		dp({ name = "DenWall", size = V(T, look.wallH, D + T), cf = V(sx * (H + T / 2), look.wallH / 2, (D + T) / 2), color = look.wallColor, material = look.wallMat })
	end
	den.PrimaryPart = floor
	return F * CFrame.new(0, 0, DEN.guard)
end

local function buildZone(road: Instance, index: number)
	local zoneCfg = Config.Zones[index]
	local theme = Config.ZoneThemes[zoneCfg.id]
	local L = W.ZoneLength
	local z0 = zoneStart(index)
	local zMid = z0 + L / 2
	local half = W.RoadWidth / 2
	local rng = Random.new(1000 + index * 77)
	local denSide, denZ = denOf(index)
	local gapA, gapB = denZ - DEN.len / 2, denZ + DEN.len / 2 -- rail opening for the den mouth

	local zone = model("Zone" .. index, road)
	zone:SetAttribute("ZoneIndex", index)
	zone:SetAttribute("ZoneId", zoneCfg.id)
	zone:SetAttribute("GuardianSide", denSide)

	local ground = part(zone, {
		name = "Ground",
		size = V(W.RoadWidth, 1, L),
		cf = V(0, -0.5, zMid),
		color = theme.ground,
		material = theme.material,
	})
	zone.PrimaryPart = ground

	local decor = folder("Decor", zone)
	-- shoulders (out of bounds scenery ground) + rails (with a gap at the den mouth)
	local shoulderW = 90
	local h, s, v = theme.ground:ToHSV()
	local shoulderCol = Color3.fromHSV(h, s, math.clamp(v * 0.85, 0, 1))
	local railMat = (zoneCfg.id == "City" or zoneCfg.id == "Void") and Enum.Material.Neon or Enum.Material.SmoothPlastic
	for _, sx in ipairs({ -1, 1 }) do
		part(decor, {
			name = "Shoulder",
			size = V(shoulderW, 1, L),
			cf = V(sx * (half + shoulderW / 2), -0.6, zMid),
			color = shoulderCol,
			material = theme.material,
		})
		local segs = (sx == denSide) and { { z0, gapA }, { gapB, z0 + L } } or { { z0, z0 + L } }
		for _, seg in ipairs(segs) do
			local len = seg[2] - seg[1]
			part(decor, {
				name = "Rail",
				size = V(1.5, 4, len),
				cf = V(sx * (half + 0.75), 2, (seg[1] + seg[2]) / 2),
				color = theme.accent,
				material = railMat,
			})
		end
		for k = 0, 3 do
			local pz = z0 + k * L / 4 + 2
			if not (sx == denSide and pz > gapA - 2 and pz < gapB + 2) then
				part(decor, {
					name = "RailPost",
					size = V(2.2, 5.5, 2.2),
					cf = V(sx * (half + 1.1), 2.75, pz), -- inner face flush with the lane edge,
					color = Color3.fromHSV(h, s * 0.6, math.clamp(v * 0.7, 0, 1)),
				})
			end
		end
		local function spot(a: number, b: number, z: number): CFrame
			local off = rng:NextNumber(a, b)
			if sx == denSide and off < DEN.depth + DEN.wall + DEN.margin and math.abs(z - denZ) < DEN.len / 2 + DEN.wall + DEN.margin then
				off = DEN.depth + DEN.wall + DEN.margin + rng:NextNumber(0, 12)
			end
			return CFrame.new(sx * (half + off), 0, z)
		end
		local fn = ZONE_DECOR[zoneCfg.id]
		if fn then
			fn(decor, z0, L, rng, spot, sx, denSide, denZ)
		end
	end
	roadAccents(decor, zoneCfg.id, z0, L, theme, rng)

	-- entrance arch with the zone's display name
	place(Props.Arch(CFrame.new(0, 0, z0 + 3), W.RoadWidth + 4, zoneCfg.displayName, theme.ground:Lerp(C(40, 40, 40), 0.35), theme.accent), decor)

	-- pedestals (middle third of the zone), spread across the road width
	local pedestals = folder("Pedestals", zone)
	local spread = half * 0.55
	local pedPos = { V(-spread, 0, z0 + L * 0.45), V(0, 0, z0 + L * 0.55), V(spread, 0, z0 + L * 0.45) }
	for n = 1, Config.EggsPerZone do
		local pos = pedPos[n] or V((n - 2) * spread, 0, z0 + L * 0.5)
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

	-- guardian home: in the side den, at ground level (Y = 0), LookVector toward the road centre
	local spawnCF = buildDen(decor, index, zoneCfg.id, theme, rng)
	part(zone, {
		name = "GuardianSpawn",
		size = V(6, 1, 6),
		cf = spawnCF,
		transparency = 1,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
	})

	if index == #Config.Zones then
		-- end of the road: a glowing portal wall
		local endZ = z0 + L
		part(decor, { name = "EndWall", size = V(W.RoadWidth + 10, 36, 3), cf = V(0, 18, endZ + 1.5), color = C(25, 12, 40) })
		local portalD = math.min(W.RoadWidth * 0.4, 32)
		local portal = part(decor, {
			name = "Portal",
			shape = "Cylinder",
			size = V(0.5, portalD, portalD),
			cf = CFrame.new(0, portalD / 2 + 3, endZ - 0.2) * CFrame.Angles(0, math.pi / 2, 0),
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
	-- road sides: one wall per side, interrupted at every den mouth; each den gets its own back and
	-- side walls so the guardian can walk straight out onto the road but players can't leave the map.
	for _, sx in ipairs({ -1, 1 }) do
		local z = W.RedLineZ
		for i = 1, #Config.Zones do
			local side, zc, F = denOf(i)
			if side == sx then
				local a = zc - DEN.len / 2 - DEN.wall
				invisibleWall(bounds, "RoadSide", V(2, 80, a - z), V(sx * (roadHalf + 1), 40, (z + a) / 2))
				z = zc + DEN.len / 2 + DEN.wall
				local H = DEN.len / 2
				local backZ = DEN.depth + DEN.wall / 2
				invisibleWall(bounds, "DenBack", V(DEN.len + 2 * DEN.wall, 80, DEN.wall), F * CFrame.new(0, 40, backZ))
				for _, k in ipairs({ -1, 1 }) do
					invisibleWall(bounds, "DenSide", V(DEN.wall, 80, DEN.depth + DEN.wall), F * CFrame.new(k * (H + DEN.wall / 2), 40, (DEN.depth + DEN.wall) / 2))
				end
			end
		end
		local zEnd = W.RedLineZ + roadLen
		invisibleWall(bounds, "RoadSide", V(2, 80, zEnd - z), V(sx * (roadHalf + 1), 40, (z + zEnd) / 2))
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
