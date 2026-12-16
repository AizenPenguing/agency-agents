--!nonstrict
-- InvasionService: the global cycle  Open -> Warning -> Invasion -> Open ...
--   Open      Config.Cycle.OpenSeconds - WarningSeconds   road open, stealing allowed
--   Warning   Config.Cycle.WarningSeconds                 countdown before the road closes
--   Invasion  Config.Cycle.InvasionSeconds                barrier up, waves attack every plot
-- CycleUpdate(phase, endsAt) is broadcast on every change and sent to each new joiner
-- (endsAt = workspace:GetServerTimeNow() time when the phase ends).
-- Durations are read from Config.Cycle when each phase starts (debug edits apply next phase).
-- forcePhase() (debug menu) ends the current phase early and jumps to the requested one.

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
local requestedPhase = nil -- debug: phase to jump to as soon as the current wait is interrupted
local SPAWN_CAP_POLL = 0.25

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

local function waveStillValid(plotIndex: number, owner: Player, id: number): boolean
	return id == invasionId and phase == "Invasion" and Services.Plot.getOwner(plotIndex) == owner
end

local function runWave(plotIndex: number, owner: Player, id: number)
	local waves = Config.Waves
	local count = math.max(0, math.floor(waves.BaseCount + waves.PerCreature * Services.Tower.countHealthyPlaced(owner)))
	for _ = 1, count do
		if not waveStillValid(plotIndex, owner, id) then
			return
		end
		-- never more than MaxAlivePerPlot monsters alive on one plot at once
		while Services.Monster.countForPlot(plotIndex) >= (Config.Waves.MaxAlivePerPlot or 8) do
			task.wait(SPAWN_CAP_POLL)
			if not waveStillValid(plotIndex, owner, id) then
				return
			end
		end
		local monsterId = Weighted.pick(Config.Waves.Weights)
		if monsterId then
			Services.Monster.spawn(monsterId, plotIndex, owner)
		end
		task.wait(math.max(0.05, Config.Waves.SpawnInterval))
	end
end

local function beginInvasion()
	invasionId += 1
	local id = invasionId
	setBarrier(true)
	Services.Tower.repairAll(true)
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
	Services.Tower.repairAll(false)
	for _, player in Services.Data.getLoadedPlayers() do
		Services.Tower.endOfWave(player)
	end
end

-- Wait `duration` seconds unless a debug phase jump is requested first.
local function waitPhase(duration: number)
	local deadline = os.clock() + math.max(0, duration)
	while os.clock() < deadline and not requestedPhase do
		task.wait(0.1)
	end
end

local function safeCall(label: string, fn: () -> ())
	local ok, err = pcall(fn)
	if not ok then
		warn("[InvasionService] " .. label .. " error: " .. tostring(err))
	end
end

-- Debug: jump to "Open" | "Warning" | "Invasion". An ongoing invasion is ended properly first.
function InvasionService.forcePhase(target: string): boolean
	if target ~= "Open" and target ~= "Warning" and target ~= "Invasion" then
		return false
	end
	if target == phase then
		return false
	end
	requestedPhase = target
	return true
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
		local nextPhase = "Open"
		while true do
			local cycle = Config.Cycle -- read live every phase
			local warning = math.clamp(cycle.WarningSeconds, 0, math.max(0, cycle.OpenSeconds))
			if nextPhase == "Open" then
				local duration = math.max(0, cycle.OpenSeconds - warning)
				setPhase("Open", duration)
				waitPhase(duration)
				nextPhase = if warning > 0 then "Warning" else "Invasion"
			elseif nextPhase == "Warning" then
				local duration = math.max(1, warning)
				setPhase("Warning", duration)
				waitPhase(duration)
				nextPhase = "Invasion"
			else
				local duration = math.max(1, cycle.InvasionSeconds)
				setPhase("Invasion", duration)
				safeCall("beginInvasion", beginInvasion)
				waitPhase(duration)
				safeCall("endInvasion", endInvasion)
				nextPhase = "Open"
			end
			if requestedPhase then
				nextPhase = requestedPhase
				requestedPhase = nil
			end
		end
	end)
end

return InvasionService
