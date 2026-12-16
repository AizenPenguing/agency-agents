--!nonstrict
-- CombatService: tower creatures auto-attack and the player's "Egg Smacker" tool.
--   Creatures: every 1/fireRate s target the nearest monster in range on their own plot.
--     damage = creature.damage x Damage upgrade. Visual per Config.Creatures[id].attack:
--     "Bolt" neon ball tweened to the target (damage on arrival), "Breath" short neon cone
--     (instant, 50% splash nearby), "Bite" instant. AnimState "Attack" pulse.
--   Player tool: server-side Tool.Activated, Config.Player.AttackCooldown, hits monsters of the
--     player's own plot within AttackRange in a forward cone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local Stats = require(script.Parent.Parent.Util.Stats)

local TICK = 0.1
local RETRY_NO_TARGET = 0.25
local ATTACK_POSE_SECONDS = 0.3
local BOLT_SPEED = 120
local BREATH_SPLASH_RADIUS = 7
local BREATH_SPLASH_FACTOR = 0.5
local TOOL_NAME = "Egg Smacker"
local MELEE_CONE_DOT = 0.35 -- ~70 degrees either side
local MONSTER_HIT_PADDING = 2.5

local CombatService = {}

local Services
local nextFire = {} -- [uid] = os.clock()
local lastSwing = {} -- [Player] = os.clock()

local function effectsFolder()
	return MapUtil.runtimeFolder("Effects")
end

local function fxPart(name: string, size: Vector3, color: Color3, shape: Enum.PartType?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if shape then
		p.Shape = shape
	end
	return p
end

local function sourcePosition(model: Model): Vector3
	local head = model:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	local cf, size = model:GetBoundingBox()
	return cf.Position + Vector3.new(0, size.Y * 0.25, 0)
end

local function pulseAttack(model: Model)
	model:SetAttribute("AnimState", "Attack")
	task.delay(ATTACK_POSE_SECONDS, function()
		if model.Parent and model:GetAttribute("AnimState") == "Attack" then
			model:SetAttribute("AnimState", "Idle")
		end
	end)
end

local function boltEffect(from: Vector3, monster, color: Color3, onHit: () -> ())
	local target = monster.root.Position
	local ball = fxPart("Bolt", Vector3.new(0.9, 0.9, 0.9), color, Enum.PartType.Ball)
	ball.Position = from
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 6
	light.Brightness = 2
	light.Parent = ball
	ball.Parent = effectsFolder()
	local t = math.clamp((target - from).Magnitude / BOLT_SPEED, 0.06, 0.5)
	local tween = TweenService:Create(ball, TweenInfo.new(t, Enum.EasingStyle.Linear), { Position = target })
	tween.Completed:Connect(function()
		ball:Destroy()
		onHit()
	end)
	tween:Play()
end

local function breathEffect(from: Vector3, to: Vector3, color: Color3)
	local delta = to - from
	local len = delta.Magnitude
	if len < 0.1 then
		return
	end
	-- cylinders run along local X: orient X toward the target
	local cf = CFrame.lookAt(from + delta / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	local cone = fxPart("Breath", Vector3.new(len, 1.2, 1.2), color, Enum.PartType.Cylinder)
	cone.CFrame = cf
	cone.Transparency = 0.2
	cone.Parent = effectsFolder()
	local tween = TweenService:Create(cone, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(len, 4, 4),
		Transparency = 1,
	})
	tween.Completed:Connect(function()
		cone:Destroy()
	end)
	tween:Play()
end

local function nearestMonster(plotIndex: number, from: Vector3, range: number)
	local best, bestDist = nil, range
	for _, rec in Services.Monster.getForPlot(plotIndex) do
		local d = (rec.root.Position - from).Magnitude
		if d <= bestDist then
			best, bestDist = rec, d
		end
	end
	return best
end

local function creatureAttack(plotIndex: number, entry, creature, cfg, damageMult: number, now: number)
	local model = entry.model
	if not model or not model.Parent then
		return
	end
	local origin = model:GetPivot().Position
	local target = nearestMonster(plotIndex, origin, cfg.range)
	if not target then
		nextFire[creature.uid] = now + RETRY_NO_TARGET
		return
	end
	nextFire[creature.uid] = now + 1 / math.max(cfg.fireRate, 0.05)

	-- turn to face the target (anchored display model)
	local pivot = model:GetPivot()
	model:PivotTo(CFrame.new(pivot.Position) * MapUtil.flatFacing(pivot.Position, target.root.Position))
	pulseAttack(model)

	local damage = creature.damage * damageMult
	local color = Config.RarityColors[creature.rarity] or Color3.new(1, 1, 1)
	local from = sourcePosition(model)
	if cfg.attack == "Bolt" then
		boltEffect(from, target, color, function()
			Services.Monster.damage(target, damage)
		end)
	elseif cfg.attack == "Breath" then
		breathEffect(from, target.root.Position, color)
		local center = target.root.Position
		Services.Monster.damage(target, damage)
		for _, other in Services.Monster.getForPlot(plotIndex) do
			if other ~= target and (other.root.Position - center).Magnitude <= BREATH_SPLASH_RADIUS then
				Services.Monster.damage(other, damage * BREATH_SPLASH_FACTOR)
			end
		end
	else
		Services.Monster.damage(target, damage)
	end
end

local function towerTick()
	local now = os.clock()
	for plotIndex, owner in Services.Plot.getOwners() do
		local data = Services.Data.get(owner)
		if data then
			local damageMult = Stats.upgradeValue(data, "Damage")
			for _, entry in Services.Tower.getPlaced(owner) do
				local creature = data.creatures[entry.uid]
				local cfg = creature and Config.Creatures[creature.id]
				if cfg and creature.hp > 0 and creature.injuredWaves == 0 and now >= (nextFire[creature.uid] or 0) then
					creatureAttack(plotIndex, entry, creature, cfg, damageMult, now)
				end
			end
		end
	end
end

----------------------------------------------------------------------
-- Player melee tool
----------------------------------------------------------------------
local function buildTool(): Tool
	local tool = Instance.new("Tool")
	tool.Name = TOOL_NAME
	tool.ToolTip = "Smack invading monsters!"
	tool.RequiresHandle = true
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0, -1.2, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.4, 3, 0.4)
	handle.Color = Color3.fromRGB(140, 95, 55)
	handle.Material = Enum.Material.Wood
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local head = Instance.new("Part")
	head.Name = "SmackerHead"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(1.6, 1.6, 1.6)
	head.Color = Color3.fromRGB(255, 235, 180)
	head.Material = Enum.Material.SmoothPlastic
	head.CanCollide = false
	head.Massless = true
	head.CFrame = handle.CFrame * CFrame.new(0, 1.9, 0)
	head.Parent = tool

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = head
	weld.Parent = head
	return tool
end

local function onSwing(player: Player, tool: Tool)
	local now = os.clock()
	if now - (lastSwing[player] or 0) < Config.Player.AttackCooldown then
		return
	end
	lastSwing[player] = now
	local _, root = MapUtil.getAliveCharacter(player)
	if not root or tool.Parent ~= player.Character then
		return
	end

	-- swing visual: tilt the grip briefly (replicates to everyone)
	local baseGrip = CFrame.new(0, -1.2, 0)
	tool.Grip = baseGrip * CFrame.Angles(math.rad(-80), 0, 0)
	task.delay(0.18, function()
		if tool.Parent then
			tool.Grip = baseGrip
		end
	end)

	local plotIndex = Services.Plot.getPlotIndex(player)
	local data = Services.Data.get(player)
	if not plotIndex or not data then
		return
	end
	local damage = Config.Player.BaseAttackDamage * Stats.upgradeValue(data, "Damage")
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0 then look.Unit else Vector3.zAxis
	for _, rec in Services.Monster.getForPlot(plotIndex) do
		local offset = (rec.root.Position - root.Position) * Vector3.new(1, 0, 1)
		local dist = offset.Magnitude
		if dist <= Config.Player.AttackRange + MONSTER_HIT_PADDING and (dist < 1 or look:Dot(offset.Unit) >= MELEE_CONE_DOT) then
			Services.Monster.damage(rec, damage)
		end
	end
end

function CombatService.giveTool(player: Player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	local char = player.Character
	if not backpack or not char then
		return
	end
	if backpack:FindFirstChild(TOOL_NAME) or char:FindFirstChild(TOOL_NAME) then
		return
	end
	local tool = buildTool()
	tool.Activated:Connect(function()
		onSwing(player, tool)
	end)
	tool.Parent = backpack
end

function CombatService.init(services)
	Services = services
end

function CombatService.start()
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			acc = 0
			towerTick()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSwing[player] = nil
		local data = Services.Data.get(player)
		if data then
			for uid in data.creatures do
				nextFire[uid] = nil
			end
		end
	end)
end

return CombatService
