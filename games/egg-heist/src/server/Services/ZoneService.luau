--!nonstrict
-- ZoneService: tracks which road zone each player is in (0 = safe area, behind the red line)
-- from their HumanoidRootPart Z, fires ZoneEntered on change, and during an invasion sends
-- anyone who somehow got onto the road back home.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local notify = require(script.Parent.Parent.Util.Notify)

local TICK = 0.25

local ZoneService = {}

local Services
local current = {} -- [Player] = zoneIndex
local zoneGrounds = {} -- [zoneIndex] = BasePart

-- Zone index for a world position (0 = safe).
function ZoneService.zoneAt(pos: Vector3): number
	if pos.Z < Config.World.RedLineZ then
		return 0
	end
	for i, ground in zoneGrounds do
		if ground.Parent then
			local rel = ground.CFrame:PointToObjectSpace(pos)
			if math.abs(rel.Z) <= ground.Size.Z / 2 and math.abs(rel.X) <= ground.Size.X / 2 + 30 then
				return i
			end
		end
	end
	-- fallback: Config layout (zones are ZoneLength long, starting at the red line)
	local idx = math.floor((pos.Z - Config.World.RedLineZ) / Config.World.ZoneLength) + 1
	return math.clamp(idx, 1, #Config.Zones)
end

function ZoneService.getZone(player: Player): number
	return current[player] or 0
end

local function tick()
	local invasion = Services.Invasion.getPhase() == "Invasion"
	for _, player in Players:GetPlayers() do
		local root = MapUtil.getRoot(player.Character)
		if root then
			local zone = ZoneService.zoneAt(root.Position)
			if zone ~= (current[player] or -1) then
				current[player] = zone
				Remotes.get("ZoneEntered"):FireClient(player, zone)
			end
			if invasion and zone > 0 and Services.Data.isLoaded(player) then
				Services.Player.teleportHome(player)
				notify(player, "warning", "The road is closed during an invasion!")
			end
		end
	end
end

function ZoneService.init(services)
	Services = services
end

function ZoneService.start()
	for i = 1, #Config.Zones do
		local ground = MapUtil.find(MapUtil.getZone(i), "Ground")
		if ground and ground:IsA("BasePart") then
			zoneGrounds[i] = ground
		end
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			acc = 0
			tick()
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		current[player] = nil
	end)
end

return ZoneService
