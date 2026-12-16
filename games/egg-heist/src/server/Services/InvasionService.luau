--!nonstrict
-- InvasionService: the global cycle  Open -> Warning -> Invasion -> Open ...
--   Open      Config.Cycle.OpenSeconds - WarningSeconds   road open, stealing allowed
--   Warning   Config.Cycle.WarningSeconds                 countdown before the road closes
--   Invasion  Config.Cycle.InvasionSeconds                barrier up, waves attack every plot
-- CycleUpdate(phase, endsAt) is broadcast on every change and sent to each new joiner
-- (endsAt = workspace:GetServerTimeNow() time when the phase ends).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(script.Parent.Parent.Util.Signal)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local Weighted = require(script.Parent.Parent.Util.Weighted)
local notify = require(script.Parent.Parent.Util.Notify)

local BARRIER_COLOR = Color3.fromRGB(255, 40, 40)

local InvasionService = {}
InvasionService.PhaseChanged = Signal.new() -- (phase, endsAt)

local Services
local phase = "Open"
local phaseEndsAt = 0
local invasionId = 0

local function setBarrier(active: boolean)
	local barrier = MapUtil.find(MapUtil.getMap(), "RoadBarrier")
	if barrier and barrier:IsA("BasePart") then
		barrier.Transparency = if active then 0.4 else 1
		barrier.CanCollide = active
		if active then
			barrier.Color = BARRIER_COLOR
			barrier.Material = Enum.Material.Neon
		end
	end
end

local function setPhase(newPhase: string, duration: number)
	phase = newPhase
	phaseEndsAt = workspace:GetServerTimeNow() + duration
	Remotes.get("CycleUpdate"):FireAllClients(phase, phaseEndsAt)
	InvasionService.PhaseChanged:Fire(phase, phaseEndsAt)
end

local function runWave(plotIndex: number, owner: Player, id: number)
	local count = Config.Waves.BaseCount + Config.Waves.PerCreature * Services.Tower.countHealthyPlaced(owner)
	for _ = 1, count do
		if id ~= invasionId or phase ~= "Invasion" or Services.Plot.getOwner(plotIndex) ~= owner then
			return
		end
		local monsterId = Weighted.pick(Config.Waves.Weights)
		if monsterId then
			Services.Monster.spawn(monsterId, plotIndex, owner)
		end
		task.wait(Config.Waves.SpawnInterval)
	end
end

local function beginInvasion()
	invasionId += 1
	local id = invasionId
	setBarrier(true)
	Services.Egg.returnAll("invasion")
	Services.Guardian.sendAllHome()
	for _, player in Players:GetPlayers() do
		local root = MapUtil.getRoot(player.Character)
		if root and root.Position.Z > Config.World.RedLineZ then
			Services.Player.teleportHome(player)
			notify(player, "danger", "Invasion! You were sent home to defend your nest.")
		end
	end
	for plotIndex, owner in Services.Plot.getOwners() do
		task.spawn(runWave, plotIndex, owner, id)
	end
end

local function endInvasion()
	setBarrier(false)
	Services.Monster.retreatAll()
	for _, player in Services.Data.getLoadedPlayers() do
		Services.Tower.endOfWave(player)
	end
end

function InvasionService.getPhase(): string
	return phase
end

function InvasionService.getPhaseEndsAt(): number
	return phaseEndsAt
end

function InvasionService.init(services)
	Services = services
end

function InvasionService.start()
	setBarrier(false)
	Players.PlayerAdded:Connect(function(player)
		Remotes.get("CycleUpdate"):FireClient(player, phase, phaseEndsAt)
	end)
	task.spawn(function()
		while true do
			local cycle = Config.Cycle
			local warning = math.clamp(cycle.WarningSeconds, 0, cycle.OpenSeconds)
			setPhase("Open", cycle.OpenSeconds - warning)
			task.wait(cycle.OpenSeconds - warning)
			if warning > 0 then
				setPhase("Warning", warning)
				task.wait(warning)
			end
			setPhase("Invasion", cycle.InvasionSeconds)
			local ok, err = pcall(beginInvasion)
			if not ok then
				warn("[InvasionService] beginInvasion error: " .. tostring(err))
			end
			task.wait(cycle.InvasionSeconds)
			ok, err = pcall(endInvasion)
			if not ok then
				warn("[InvasionService] endInvasion error: " .. tostring(err))
			end
		end
	end)
end

return InvasionService
