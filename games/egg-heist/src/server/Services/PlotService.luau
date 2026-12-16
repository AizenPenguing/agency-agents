--!nonstrict
-- PlotService: assigns each player a free Plot1..Plot6, labels the sign, owns the plot's
-- floor colour and the "home" spawn CFrame. Fires PlotAssigned / PlotReleased so Hatch,
-- Tower, Cosmetic and Monster services can build / clean up per-plot state.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(script.Parent.Parent.Util.Signal)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local notify = require(script.Parent.Parent.Util.Notify)

local FREE_LABEL = "Free Nest"
local PLOT_MARGIN = 4 -- studs of slack around the floor for "inside plot" checks

local PlotService = {}
PlotService.PlotAssigned = Signal.new() -- (player, plotIndex)
PlotService.PlotReleased = Signal.new() -- (player, plotIndex)  fired BEFORE ownership is cleared

local owners = {} -- [plotIndex] = Player
local playerPlot = {} -- [Player] = plotIndex
local originalFloorColor = {} -- [plotIndex] = Color3

local function setLabel(index: number, text: string)
	local plot = MapUtil.getPlot(index)
	local sign = plot and plot:FindFirstChild("Sign")
	local label = sign and sign:FindFirstChild("OwnerLabel", true)
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
end

function PlotService.getPlotIndex(player: Player): number?
	return playerPlot[player]
end

function PlotService.getOwner(index: number): Player?
	return owners[index]
end

-- { [plotIndex] = Player } copy
function PlotService.getOwners()
	return table.clone(owners)
end

function PlotService.getPlotModel(player: Player): Model?
	local i = playerPlot[player]
	return i and MapUtil.getPlot(i) or nil
end

function PlotService.getFloor(index: number): BasePart?
	local floor = MapUtil.find(MapUtil.getPlot(index), "Floor")
	return floor and floor:IsA("BasePart") and floor or nil
end

function PlotService.setFloorColor(index: number, color: Color3?)
	local floor = PlotService.getFloor(index)
	if floor then
		floor.Color = color or originalFloorColor[index] or floor.Color
	end
end

-- CFrame a character should be pivoted to when sent home.
function PlotService.getSpawnCFrame(index: number): CFrame?
	local plot = MapUtil.getPlot(index)
	if not plot then
		return nil
	end
	local spawn = plot:FindFirstChild("SpawnLocation")
	if spawn and spawn:IsA("BasePart") then
		return CFrame.new(MapUtil.topOf(spawn) + Vector3.new(0, 3.5, 0)) * spawn.CFrame.Rotation
	end
	local floor = PlotService.getFloor(index)
	if floor then
		return CFrame.new(MapUtil.topOf(floor) + Vector3.new(0, 3.5, 0))
	end
	return plot:GetPivot() + Vector3.new(0, 5, 0)
end

-- Is `pos` over plot `index`'s floor (with a little slack)?
function PlotService.isInsidePlot(index: number, pos: Vector3): boolean
	local floor = PlotService.getFloor(index)
	if not floor then
		return false
	end
	local rel = floor.CFrame:PointToObjectSpace(pos)
	return math.abs(rel.X) <= floor.Size.X / 2 + PLOT_MARGIN
		and math.abs(rel.Z) <= floor.Size.Z / 2 + PLOT_MARGIN
		and rel.Y > -5
		and rel.Y < 60
end

function PlotService.assign(player: Player): number?
	if playerPlot[player] then
		return playerPlot[player]
	end
	for i = 1, Config.World.MaxPlayers do
		local plot = MapUtil.getPlot(i)
		if owners[i] == nil and plot then
			owners[i] = player
			playerPlot[player] = i
			plot:SetAttribute("OwnerUserId", player.UserId)
			setLabel(i, player.DisplayName .. "'s Nest")
			PlotService.PlotAssigned:Fire(player, i)
			return i
		end
	end
	notify(player, "danger", "All nests are taken! You can still explore, but can't hatch eggs.")
	return nil
end

function PlotService.release(player: Player)
	local i = playerPlot[player]
	if not i then
		return
	end
	PlotService.PlotReleased:Fire(player, i)
	owners[i] = nil
	playerPlot[player] = nil
	local plot = MapUtil.getPlot(i)
	if plot then
		plot:SetAttribute("OwnerUserId", nil)
	end
	setLabel(i, FREE_LABEL)
	PlotService.setFloorColor(i, nil)
end

function PlotService.init(_services) end

function PlotService.start()
	for i = 1, Config.World.MaxPlayers do
		local floor = PlotService.getFloor(i)
		if floor then
			originalFloorColor[i] = floor.Color
		end
		setLabel(i, FREE_LABEL)
	end
end

return PlotService
