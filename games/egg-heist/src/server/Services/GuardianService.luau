--!nonstrict
-- GuardianService: one guardian per road zone.
--   Sleep  (anchored at home, AnimState "Sleep")
--   Wake   (an egg of its zone is carried on the road: AnimState "Wake" one-shot)
--   Chase  (AnimState "Run", WalkSpeed = zone guardianSpeed, MoveTo carrier every MOVE_TICK)
--   Return (no carrier on the road: AnimState "Walk", GuardianReturnSpeed back to GuardianSpawn,
--           then snaps to its home CFrame and sleeps)
-- Contact (distance check every Heartbeat) flings the carrier and drops the egg.
-- Guardians never cross the red line: their target is clamped to the road side, and one that
-- ends up behind it anyway is sent straight home. Home = GuardianSpawn's position + facing
-- (the spawn sits at the SIDE of the road); chase targets are clamped to the zone's road width
-- (widened to include the home spot), never to the road centreline.
-- Speeds / fling forces are read from Config every tick (debug menu can tune them live).
-- Debug god mode: guardians ignore that player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local ModelFactory = require(script.Parent.Parent.Util.ModelFactory)

local MOVE_TICK = 0.15
local WAKE_SECONDS = 0.8
local HOME_RADIUS = 3
local RETURN_TIMEOUT = 40
local ATTACK_POSE_SECONDS = 0.5

local GuardianService = {}

local Services
local guardians = {} -- [zoneIndex] = rec

local function setAnim(g, state: string)
	if g.model.Parent then
		g.model:SetAttribute("AnimState", state)
	end
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function chaseSpeed(g): number
	local zoneCfg = Config.Zones[g.zoneIndex]
	return zoneCfg and zoneCfg.guardianSpeed or g.speed
end

local function ignored(player: Player): boolean
	return Services.Debug.isGodMode(player)
end

-- Movement anim that waits for an in-progress Attack pose to finish first.
local function setMoveAnim(g, anim: string)
	local remaining = (g.attackUntil or 0) - os.clock()
	if remaining > 0 then
		local token = g.stateToken
		task.delay(remaining, function()
			if g.stateToken == token then
				setAnim(g, anim)
			end
		end)
	else
		setAnim(g, anim)
	end
end

local function sleepAtHome(g)
	g.state = "Sleep"
	g.target = nil
	g.humanoid:MoveTo(g.root.Position)
	g.root.Anchored = true
	g.model:PivotTo(g.home)
	g.root.AssemblyLinearVelocity = Vector3.zero
	setAnim(g, "Sleep")
end

local function wake(g)
	g.state = "Wake"
	g.stateToken = {}
	local token = g.stateToken
	g.root.Anchored = false
	MapUtil.setNetworkOwnerServer(g.root)
	setAnim(g, "Wake")
	task.delay(WAKE_SECONDS, function()
		if g.stateToken == token and g.state == "Wake" then
			g.state = "Chase"
			g.humanoid.WalkSpeed = chaseSpeed(g)
			setAnim(g, "Run")
		end
	end)
end

local function startReturn(g)
	g.state = "Return"
	g.stateToken = {}
	g.target = nil
	g.returnStarted = os.clock()
	g.root.Anchored = false
	MapUtil.setNetworkOwnerServer(g.root)
	g.humanoid.WalkSpeed = Config.GuardianReturnSpeed
	g.humanoid:MoveTo(g.homePos)
	setMoveAnim(g, "Walk")
end

-- Keep a guardian's destination on the road side of the red line and within the road's width
-- (measured from the zone ground, widened so the side-of-road home spot is always reachable).
local function clampToRoad(g, pos: Vector3): Vector3
	local x, z = pos.X, pos.Z
	local ground = g.ground
	if ground and ground.Parent then
		local rel = ground.CFrame:PointToObjectSpace(Vector3.new(x, ground.Position.Y, z))
		local homeRel = ground.CFrame:PointToObjectSpace(g.homePos)
		local half = math.max(ground.Size.X / 2 - g.radius * 0.5, math.abs(homeRel.X))
		if math.abs(rel.X) > half then
			local clamped = ground.CFrame:PointToWorldSpace(Vector3.new(math.clamp(rel.X, -half, half), rel.Y, rel.Z))
			x, z = clamped.X, clamped.Z
		end
	end
	local minZ = Config.World.RedLineZ + g.radius + 1
	if z < minZ then
		z = minZ
	end
	return Vector3.new(x, pos.Y, z)
end

-- Nearest carrier of this zone's eggs that is still on the road.
local function findTarget(g): Player?
	local best, bestDist = nil, math.huge
	for _, player in Services.Egg.getCarriersForZone(g.zoneIndex) do
		local _, root = MapUtil.getAliveCharacter(player)
		if root and root.Position.Z >= Config.World.RedLineZ and not ignored(player) then
			local d = (root.Position - g.root.Position).Magnitude
			if d < bestDist then
				best, bestDist = player, d
			end
		end
	end
	return best
end

local function fling(g, player: Player, root: BasePart, hum: Humanoid)
	local now = os.clock()
	g.cooldowns[player] = now
	local dir = flat(root.Position - g.root.Position)
	if dir.Magnitude < 0.1 then
		dir = flat(g.root.CFrame.LookVector)
	end
	if dir.Magnitude < 0.1 then
		dir = Vector3.zAxis
	end
	local velocity = dir.Unit * Config.GuardianFling.HorizontalForce + Vector3.yAxis * Config.GuardianFling.VerticalForce

	-- attack pose first; dropping the egg may immediately send the guardian home (Return),
	-- whose Walk anim waits for attackUntil
	setAnim(g, "Attack")
	g.attackUntil = now + ATTACK_POSE_SECONDS
	local token = g.stateToken
	task.delay(ATTACK_POSE_SECONDS, function()
		if g.stateToken == token and g.state == "Chase" then
			setAnim(g, "Run")
		end
	end)

	Services.Egg.drop(player, root.Position, "flung")

	-- server-side impulse (fallback); the owning client applies the authoritative ragdoll
	root.AssemblyLinearVelocity = velocity
	pcall(function()
		hum:ChangeState(Enum.HumanoidStateType.FallingDown)
	end)
	Remotes.get("Flung"):FireClient(player, g.guardianId, velocity, Config.GuardianFling.RagdollSeconds)
end

local function contactCheck(g)
	if g.state ~= "Chase" then
		return
	end
	local now = os.clock()
	for _, player in Services.Egg.getCarriersForZone(g.zoneIndex) do
		local _, root, hum = MapUtil.getAliveCharacter(player)
		if root and hum and root.Position.Z >= Config.World.RedLineZ and not ignored(player) then
			local horiz = flat(root.Position - g.root.Position).Magnitude
			local vert = math.abs(root.Position.Y - g.root.Position.Y)
			local last = g.cooldowns[player]
			if horiz <= g.radius and vert <= g.height and (not last or now - last >= Config.GuardianFling.TouchCooldown) then
				fling(g, player, root, hum)
			end
		end
	end
end

local function moveTick(g)
	if not g.model.Parent or not g.root.Parent then
		return
	end
	-- hard safety: a guardian is never allowed into the safe area
	if g.state ~= "Sleep" and g.root.Position.Z < Config.World.RedLineZ then
		g.stateToken = {}
		sleepAtHome(g)
		return
	end
	local target = findTarget(g)
	if target then
		if g.state == "Sleep" or g.state == "Return" then
			wake(g)
		end
		g.target = target
		if g.state == "Chase" then
			local _, root = MapUtil.getAliveCharacter(target)
			if root then
				g.humanoid.WalkSpeed = chaseSpeed(g)
				g.humanoid:MoveTo(clampToRoad(g, root.Position))
			end
		end
		return
	end

	g.target = nil
	if g.state == "Chase" or g.state == "Wake" then
		startReturn(g)
	end
	if g.state == "Return" then
		local dist = flat(g.homePos - g.root.Position).Magnitude
		if dist <= HOME_RADIUS or os.clock() - g.returnStarted > RETURN_TIMEOUT then
			sleepAtHome(g)
		else
			g.humanoid.WalkSpeed = Config.GuardianReturnSpeed
			g.humanoid:MoveTo(g.homePos)
		end
	end
end

local function spawnGuardian(zoneIndex: number)
	local zoneCfg = Config.Zones[zoneIndex]
	local zone = MapUtil.getZone(zoneIndex)
	local spawnPart = MapUtil.find(zone, "GuardianSpawn")
	if not spawnPart or not spawnPart:IsA("BasePart") then
		warn("[GuardianService] Zone" .. zoneIndex .. ".GuardianSpawn missing")
		return
	end
	local model = ModelFactory.guardian(zoneCfg.guardian)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if not hum or not root then
		model:Destroy()
		return
	end
	model.Name = "Guardian_" .. zoneCfg.guardian
	hum.MaxHealth = 1e9
	hum.Health = 1e9
	hum.BreakJointsOnDeath = false
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)

	local ground = MapUtil.groundBelow(spawnPart.Position, { spawnPart }) or (spawnPart.Position - Vector3.new(0, spawnPart.Size.Y / 2, 0))
	-- face where GuardianSpawn faces (flattened, so a tilted marker can't tip the guardian over)
	local look = flat(spawnPart.CFrame.LookVector)
	local facing = if look.Magnitude > 1e-3 then CFrame.lookAt(Vector3.zero, look.Unit) else CFrame.identity
	MapUtil.placeOnSurface(model, ground, facing)
	root.Anchored = true
	model.Parent = MapUtil.runtimeFolder("Guardians")

	local size = model:GetExtentsSize()
	local g = {
		zoneIndex = zoneIndex,
		guardianId = zoneCfg.guardian,
		model = model,
		humanoid = hum,
		root = root,
		home = model:GetPivot(),
		homePos = root.Position,
		speed = zoneCfg.guardianSpeed, -- fallback only; chaseSpeed() reads Config live
		ground = (function()
			local gp = MapUtil.find(zone, "Ground")
			return if gp and gp:IsA("BasePart") then gp else nil
		end)(),
		radius = math.max(size.X, size.Z) / 2 + 2,
		height = size.Y,
		state = "Sleep",
		stateToken = {},
		target = nil,
		cooldowns = {},
		returnStarted = 0,
		attackUntil = 0,
	}
	guardians[zoneIndex] = g
	setAnim(g, "Sleep")
end

-- Invasion / debug reset: every guardian goes straight home to sleep.
function GuardianService.sendAllHome()
	for _, g in guardians do
		g.stateToken = {}
		sleepAtHome(g)
	end
end

function GuardianService.init(services)
	Services = services
end

function GuardianService.start()
	for i = 1, #Config.Zones do
		spawnGuardian(i)
	end

	local moveAcc = 0
	RunService.Heartbeat:Connect(function(dt)
		for _, g in guardians do
			contactCheck(g)
		end
		moveAcc += dt
		if moveAcc >= MOVE_TICK then
			moveAcc = 0
			for _, g in guardians do
				moveTick(g)
			end
		end
	end)

	-- react instantly when an egg is taken instead of waiting for the next tick
	Services.Egg.CarrierChanged:Connect(function(zoneIndex)
		local g = guardians[zoneIndex]
		if g then
			moveTick(g)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		for _, g in guardians do
			g.cooldowns[player] = nil
		end
	end)
end

return GuardianService
