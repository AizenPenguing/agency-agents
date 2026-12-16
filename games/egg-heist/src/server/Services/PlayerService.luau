--!nonstrict
-- PlayerService: join/leave orchestration and per-character setup.
--   join (data loaded) -> Plot.assign -> every spawn: teleport home, walk speed, cosmetics, tool
--   death  -> carried egg drops
--   leave  -> carried egg drops, plot released (Hatch/Tower/Monsters clean up via PlotReleased)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local Stats = require(script.Parent.Parent.Util.Stats)

local PlayerService = {}

local Services
local charConns = {} -- [Player] = { RBXScriptConnection }

local function disconnectAll(list)
	if list then
		for _, c in list do
			c:Disconnect()
		end
	end
end

-- Sends the player's character to their plot (or the safe hub if they have none).
function PlayerService.teleportHome(player: Player)
	local char = player.Character
	if not char or not MapUtil.getRoot(char) then
		return
	end
	local index = Services.Plot.getPlotIndex(player)
	local cf = index and Services.Plot.getSpawnCFrame(index)
	if not cf then
		cf = CFrame.new(0, 6, Config.World.RedLineZ - 30)
	end
	char:PivotTo(cf)
	local root = MapUtil.getRoot(char)
	if root then
		root.AssemblyLinearVelocity = Vector3.zero
	end
end

-- Base speed from the WalkSpeed upgrade, slowed while carrying an egg.
function PlayerService.refreshSpeed(player: Player)
	local data = Services.Data.get(player)
	local hum = MapUtil.getHumanoid(player.Character)
	if not data or not hum then
		return
	end
	local speed = Stats.upgradeValue(data, "WalkSpeed")
	if Services.Egg.isCarrying(player) then
		speed *= Config.CarrySpeedMultiplier
	end
	hum.WalkSpeed = speed
end

local function onCharacter(player: Player, char: Model)
	local hum = char:WaitForChild("Humanoid", 10)
	local root = char:WaitForChild("HumanoidRootPart", 10)
	if not hum or not root or player.Character ~= char then
		return
	end
	-- wait until the engine finished placing the character at a SpawnLocation
	local t0 = os.clock()
	while not char:IsDescendantOf(workspace) and os.clock() - t0 < 5 do
		task.wait()
	end
	task.wait()
	if player.Character ~= char or player.Parent ~= Players then
		return
	end

	PlayerService.teleportHome(player)
	PlayerService.refreshSpeed(player)
	Services.Cosmetic.applyCharacter(player)
	Services.Combat.giveTool(player)

	local conns = charConns[player]
	if conns then
		table.insert(
			conns,
			hum.Died:Connect(function()
				local r = MapUtil.getRoot(char)
				Services.Egg.drop(player, r and r.Position or nil, "died")
			end)
		)
	end
end

local function onPlayerLoaded(player: Player)
	if player.Parent ~= Players then
		return
	end
	Services.Plot.assign(player)
	disconnectAll(charConns[player])
	charConns[player] = {}
	table.insert(
		charConns[player],
		player.CharacterAdded:Connect(function(char)
			onCharacter(player, char)
		end)
	)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
	Services.State.markDirty(player)
end

local function onPlayerRemoving(player: Player)
	Services.Egg.drop(player, nil, "left")
	Services.Plot.release(player)
	disconnectAll(charConns[player])
	charConns[player] = nil
end

function PlayerService.init(services)
	Services = services
end

function PlayerService.start()
	Services.Data.PlayerLoaded:Connect(onPlayerLoaded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- players whose data finished loading before this service started
	for _, player in Services.Data.getLoadedPlayers() do
		task.spawn(onPlayerLoaded, player)
	end
end

return PlayerService
