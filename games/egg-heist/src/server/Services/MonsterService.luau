--!nonstrict
-- MonsterService: invading monsters for one plot each.
--   spawn at MonsterPath.Node1, walk node to node (Humanoid:MoveTo + MoveToFinished, with a
--   polling/timeout fallback) to the last node at Wall.HitZone, then pulse AnimState "Attack"
--   every Config.Waves.WallAttackInterval and hit the tower + a random placed pet
--   (TowerService.monsterHit; debug god mode / damage multiplier are applied there).
--   Debug multipliers MonsterHpMultiplier / MonsterSpeedMultiplier apply at spawn.
--   hp is tracked on the record; Humanoid.Health mirrors it but never reaches 0 (keeps Motor6Ds
--   intact for the "Dead" animation). Death: AnimState "Dead", reward, destroy after DEATH_LINGER.
--   retreatAll(): survivors walk back to Node1 and vanish (no rewards while retreating).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local ModelFactory = require(script.Parent.Parent.Util.ModelFactory)

local ARRIVE_RADIUS = 2.5
local REISSUE_MOVE_SECONDS = 3
local DEATH_LINGER = 1.3
local ATTACK_POSE_SECONDS = 0.35
local RETREAT_TIMEOUT = 20

local MonsterService = {}

local Services
local monsters = {} -- [rec] = true
local pathCache = {} -- [plotIndex] = { BasePart }

local function getPath(plotIndex: number): { BasePart }
	local cached = pathCache[plotIndex]
	if cached and #cached > 0 and cached[1].Parent then
		return cached
	end
	local nodes = {}
	for _, n in MapUtil.numbered(MapUtil.find(MapUtil.getPlot(plotIndex), "MonsterPath"), "Node") do
		if n:IsA("BasePart") then
			table.insert(nodes, n)
		end
	end
	pathCache[plotIndex] = nodes
	return nodes
end

local function alive(rec): boolean
	return monsters[rec] == true and rec.state ~= "Dead" and rec.model.Parent ~= nil and rec.root.Parent ~= nil
end

local function moveAnim(rec): string
	return if rec.cfg.behaviour == "Runner" then "Run" else "Walk"
end

-- Walk to `target`; returns when reached, timed out (teleports there) or the monster stops
-- being in `expectedState`.
local function walkTo(rec, target: Vector3, expectedState: string)
	local hum = rec.humanoid
	local reached = false
	local conn = hum.MoveToFinished:Connect(function(ok)
		if ok then
			reached = true
		end
	end)
	hum:MoveTo(target)
	local dist = ((target - rec.root.Position) * Vector3.new(1, 0, 1)).Magnitude
	local timeout = dist / math.max(hum.WalkSpeed, 1) * 1.6 + 2
	local t0 = os.clock()
	local lastIssue = t0
	while alive(rec) and rec.state == expectedState do
		local flat = (target - rec.root.Position) * Vector3.new(1, 0, 1)
		if reached or flat.Magnitude <= ARRIVE_RADIUS then
			break
		end
		local now = os.clock()
		if now - t0 > timeout then
			-- stuck: snap to the node (keep current height) and carry on
			local p = rec.root.Position
			rec.model:PivotTo(CFrame.new(target.X, p.Y, target.Z) * rec.root.CFrame.Rotation)
			break
		end
		if now - lastIssue > REISSUE_MOVE_SECONDS then
			hum:MoveTo(target) -- MoveTo silently expires after 8 s
			lastIssue = now
		end
		task.wait(0.1)
	end
	conn:Disconnect()
end

local function destroyLater(rec, delaySeconds: number)
	task.delay(delaySeconds, function()
		monsters[rec] = nil
		if rec.model then
			rec.model:Destroy()
		end
	end)
end

local function wallLoop(rec)
	rec.state = "Wall"
	rec.humanoid:MoveTo(rec.root.Position)
	while alive(rec) and rec.state == "Wall" do
		rec.model:SetAttribute("AnimState", "Attack")
		local owner = rec.owner
		if owner and Services.Plot.getOwner(rec.plotIndex) == owner then
			Services.Tower.monsterHit(owner, rec.cfg.damage)
		end
		task.wait(ATTACK_POSE_SECONDS)
		if alive(rec) and rec.state == "Wall" then
			rec.model:SetAttribute("AnimState", "Idle")
		end
		task.wait(math.max(0.05, Config.Waves.WallAttackInterval - ATTACK_POSE_SECONDS))
	end
end

local function run(rec)
	local nodes = rec.nodes
	for i = 2, #nodes do
		if not alive(rec) or rec.state ~= "Walk" then
			return
		end
		rec.nodeIndex = i
		walkTo(rec, nodes[i].Position, "Walk")
	end
	if alive(rec) and rec.state == "Walk" then
		wallLoop(rec)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function MonsterService.spawn(monsterId: string, plotIndex: number, owner: Player)
	local cfg = Config.Monsters[monsterId]
	local nodes = getPath(plotIndex)
	if not cfg or #nodes == 0 then
		return nil
	end
	local model = ModelFactory.monster(monsterId)
	local hum = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if not hum or not root then
		model:Destroy()
		return nil
	end
	model.Name = "Monster_" .. monsterId
	local hp = math.max(1, math.floor(cfg.hp * Services.Debug.getMultiplier("MonsterHpMultiplier") + 0.5))
	local speed = math.max(1, cfg.speed * Services.Debug.getMultiplier("MonsterSpeedMultiplier"))
	hum.MaxHealth = hp
	hum.Health = hp
	hum.WalkSpeed = speed
	hum.BreakJointsOnDeath = false
	hum.RequiresNeck = false
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	hum:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
	hum:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	model:SetAttribute("PlotIndex", plotIndex)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end

	local start = nodes[1].Position
	local facing = if nodes[2] then MapUtil.flatFacing(start, nodes[2].Position) else CFrame.identity
	local ground = MapUtil.groundBelow(start, { nodes[1] }) or start
	MapUtil.placeOnSurface(model, ground, facing)
	model.Parent = MapUtil.runtimeFolder("Monsters")
	MapUtil.setNetworkOwnerServer(root)

	local rec = {
		id = monsterId,
		cfg = cfg,
		model = model,
		humanoid = hum,
		root = root,
		plotIndex = plotIndex,
		owner = owner,
		hp = hp,
		maxHp = hp,
		speed = speed,
		state = "Walk",
		nodes = nodes,
		nodeIndex = 1,
	}
	monsters[rec] = true
	model:SetAttribute("AnimState", moveAnim(rec))
	task.spawn(run, rec)
	return rec
end

-- Monsters that can be targeted / damaged on a plot (walking or at the wall).
function MonsterService.getForPlot(plotIndex: number)
	local list = {}
	for rec in monsters do
		if rec.plotIndex == plotIndex and (rec.state == "Walk" or rec.state == "Wall") and alive(rec) then
			table.insert(list, rec)
		end
	end
	return list
end

-- Monsters on a plot that are still walking / attacking (spawn cap).
function MonsterService.countForPlot(plotIndex: number): number
	return #MonsterService.getForPlot(plotIndex)
end

function MonsterService.isAlive(rec): boolean
	return alive(rec) and (rec.state == "Walk" or rec.state == "Wall")
end

local function kill(rec)
	rec.state = "Dead"
	rec.humanoid:MoveTo(rec.root.Position)
	rec.root.Anchored = true
	rec.humanoid.Health = 1 -- never 0: keeps the rig's joints for the Dead animation
	rec.model:SetAttribute("AnimState", "Dead")

	local owner = rec.owner
	if owner and owner.Parent and Services.Plot.getOwner(rec.plotIndex) == owner then
		local data = Services.Data.get(owner)
		if data then
			data.coins += rec.cfg.coins
			data.stats.monstersKilled += 1
			Remotes.get("MonsterKilled"):FireClient(owner, rec.root.Position, rec.cfg.coins, rec.cfg.rarity)
			Services.State.markDirty(owner)
		end
	end
	destroyLater(rec, DEATH_LINGER)
end

-- Apply damage; returns true if this hit killed it.
function MonsterService.damage(rec, amount: number): boolean
	if not MonsterService.isAlive(rec) or type(amount) ~= "number" or amount <= 0 then
		return false
	end
	rec.hp -= amount
	if rec.hp <= 0 then
		rec.hp = 0
		kill(rec)
		return true
	end
	rec.humanoid.Health = math.max(1, rec.hp)
	if rec.state == "Walk" then
		-- brief flinch, then back to moving (one-shots trigger on attribute change)
		local model = rec.model
		model:SetAttribute("AnimState", "Hurt")
		task.delay(0.25, function()
			if alive(rec) and rec.state == "Walk" and model:GetAttribute("AnimState") == "Hurt" then
				model:SetAttribute("AnimState", moveAnim(rec))
			end
		end)
	end
	return false
end

local function retreat(rec)
	rec.state = "Retreat"
	rec.model:SetAttribute("AnimState", moveAnim(rec))
	rec.humanoid.WalkSpeed = math.max(rec.speed or rec.cfg.speed, 10)
	local t0 = os.clock()
	for i = math.min(rec.nodeIndex, #rec.nodes) - 1, 1, -1 do
		if not alive(rec) or rec.state ~= "Retreat" or os.clock() - t0 > RETREAT_TIMEOUT then
			break
		end
		walkTo(rec, rec.nodes[i].Position, "Retreat")
	end
	if monsters[rec] and rec.state == "Retreat" then
		monsters[rec] = nil
		rec.model:Destroy()
	end
end

-- Invasion over: every remaining monster walks away.
function MonsterService.retreatAll()
	for rec in table.clone(monsters) do
		if rec.state == "Walk" or rec.state == "Wall" then
			task.spawn(retreat, rec)
		end
	end
end

-- Debug: kill every active monster on a plot at once (no coin rewards).
function MonsterService.killAllOnPlot(plotIndex: number): number
	local n = 0
	for _, rec in MonsterService.getForPlot(plotIndex) do
		rec.state = "Dead"
		rec.humanoid:MoveTo(rec.root.Position)
		rec.root.Anchored = true
		rec.humanoid.Health = 1
		rec.model:SetAttribute("AnimState", "Dead")
		destroyLater(rec, DEATH_LINGER)
		n += 1
	end
	return n
end

-- Remove every monster of a plot immediately (owner left).
function MonsterService.clearPlot(plotIndex: number)
	for rec in table.clone(monsters) do
		if rec.plotIndex == plotIndex then
			rec.state = "Dead"
			monsters[rec] = nil
			rec.model:Destroy()
		end
	end
end

function MonsterService.init(services)
	Services = services
end

function MonsterService.start()
	Services.Plot.PlotReleased:Connect(function(_player, plotIndex)
		MonsterService.clearPlot(plotIndex)
	end)
end

return MonsterService
