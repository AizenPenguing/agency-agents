--!nonstrict
-- GuardianService: one guardian per road zone.
--   Sleep  (anchored at home, AnimState "Sleep")
--   Wake   (an egg of its zone is carried on the road: AnimState "Wake" one-shot)
--   Chase  (AnimState "Run", WalkSpeed = zone guardianSpeed, MoveTo carrier every MOVE_TICK)
--   Return (no carrier on the road: AnimState "Walk", GuardianReturnSpeed back to GuardianSpawn,
--           then snaps to its home CFrame and sleeps)
-- Contact (distance check every Heartbeat) flings the carrier and drops the egg.
-- Guardians never cross the red line: their target is clamped to the road side.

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
			g.humanoid.WalkSpeed = g.speed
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

-- Keep a guardian's destination on the road side of the red line.
local function clampToRoad(g, pos: Vector3): Vector3
	local minZ = Config.World.RedLineZ + g.radius + 1
	if pos.Z < minZ then
		return Vector3.new(pos.X, pos.Y, minZ)
	end
	return pos
end

-- Nearest carrier of this zone's eggs that is still on the road.
local function findTarget(g): Player?
	local best, bestDist = nil, math.huge
	for _, player in Services.Egg.getCarriersForZone(g.zoneIndex) do
		local _, root = MapUtil.getAliveCharacter(player)
		if root and root.Position.Z >= Config.World.RedLineZ then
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
		if root and hum and root.Position.Z >= Config.World.RedLineZ then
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
	local target = findTarget(g)
	if target then
		if g.state == "Sleep" or g.state == "Return" then
			wake(g)
		end
		g.target = target
		if g.state == "Chase" then
			local _, root = MapUtil.getAliveCharacter(target)
			if root then
				g.humanoid.WalkSpeed = g.speed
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
	MapUtil.placeOnSurface(model, ground, spawnPart.CFrame)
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
		speed = zoneCfg.guardianSpeed,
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

-- Invasion: every guardian goes straight home to sleep.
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
