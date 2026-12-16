-- TowerBars: world-space tower HP bars (BillboardGui on workspace.Map.Plots.Plot<n>.Tower.HpAnchor).
-- Shown during Warning/Invasion only. Your own tower: big, always on top, "YOUR TOWER".
-- Other owned towers: smaller, depth-tested, short range. Data:
--   own tower   -> PlayerState.towerHp / towerMaxHp / towerDestroyed (falls back to plot attributes)
--   other plots -> plot attributes TowerHp / TowerMaxHp / TowerDestroyed
-- Own plot = state.plotIndex, else the plot whose OwnerUserId attribute is LocalPlayer.UserId.
-- Damage: white flash + StudsOffset jitter. Discovery re-scans every 3 s (cheap; parts may stream in).

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)

local TowerBars = {}

local C = Theme.Colors
local player = Players.LocalPlayer
local OFFSET = Vector3.new(0, 3, 0)

local playerGui: Instance
local bars = {} -- plot Model -> record

local function phaseOn(): boolean
	local p = Store.cycle.phase
	return p == "Warning" or p == "Invasion"
end

local function isOwnPlot(plot: Instance): boolean
	local idx = Store.state.plotIndex
	if idx then
		return plot.Name == "Plot" .. idx or plot:GetAttribute("PlotIndex") == idx
	end
	return plot:GetAttribute("OwnerUserId") == player.UserId
end

local function build(plot: Instance, anchor: BasePart)
	local gui = Theme.create("BillboardGui", {
		Name = "EggHeist_TowerHp_" .. plot.Name,
		Adornee = anchor,
		ResetOnSpawn = false,
		Size = UDim2.fromOffset(220, 46),
		StudsOffset = OFFSET,
		LightInfluence = 0,
		MaxDistance = 250,
		Enabled = false,
		Parent = playerGui,
	})
	local frame = Theme.create("Frame", {
		Name = "Bar",
		BackgroundColor3 = C.PanelDark,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = gui,
	})
	Theme.corner(frame, 0.5)
	local stroke = Theme.stroke(frame, 3, C.Stroke)
	local fill = Theme.create("Frame", {
		Name = "Fill",
		BackgroundColor3 = C.Hp,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Parent = frame,
	})
	Theme.corner(fill, 0.5)
	local flash = Theme.create("Frame", {
		Name = "Flash",
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Parent = frame,
	})
	Theme.corner(flash, 0.5)
	local label = Theme.label({
		Name = "Text",
		Size = UDim2.fromScale(0.94, 0.8),
		Position = UDim2.fromScale(0.03, 0.1),
		MaxTextSize = 26,
		StrokeThickness = 2,
		Parent = frame,
	})
	local rec = { plot = plot, anchor = anchor, gui = gui, frame = frame, stroke = stroke, fill = fill, flash = flash, label = label, lastHp = nil, own = nil }
	bars[plot] = rec
	plot.AttributeChanged:Connect(function(attr)
		if attr == "TowerHp" or attr == "TowerMaxHp" or attr == "TowerDestroyed" or attr == "OwnerUserId" then
			TowerBars.refresh(rec)
		end
	end)
	anchor.AncestryChanged:Connect(function()
		if not anchor:IsDescendantOf(Workspace) then
			gui:Destroy()
			bars[plot] = nil
		end
	end)
	return rec
end

local function jitter(rec)
	task.spawn(function()
		for _, x in { 0.5, -0.4, 0.25, -0.1, 0 } do
			rec.gui.StudsOffset = OFFSET + Vector3.new(x, 0, 0)
			task.wait(0.04)
		end
	end)
end

function TowerBars.refresh(rec)
	if not rec.gui.Parent then
		return
	end
	local plot = rec.plot
	local own = isOwnPlot(plot)
	local s = Store.state
	local hp, max, destroyed
	if own and s.towerHp then
		hp, max, destroyed = s.towerHp, s.towerMaxHp, s.towerDestroyed
	else
		hp = tonumber(plot:GetAttribute("TowerHp"))
		max = tonumber(plot:GetAttribute("TowerMaxHp"))
		destroyed = plot:GetAttribute("TowerDestroyed") == true
	end
	local ownerless = not own and plot:GetAttribute("OwnerUserId") == 0
	if not phaseOn() or not hp or not max or max <= 0 or ownerless then
		rec.gui.Enabled = false
		rec.lastHp = hp
		return
	end
	if own ~= rec.own then
		rec.own = own
		rec.gui.AlwaysOnTop = own
		rec.gui.Size = own and UDim2.fromOffset(240, 50) or UDim2.fromOffset(170, 34)
		rec.gui.MaxDistance = own and 600 or 160
	end
	rec.gui.Enabled = true
	destroyed = destroyed or hp <= 0
	local pct = math.clamp(hp / max, 0, 1)
	rec.fill.Size = UDim2.new(pct, -8 * pct, 1, -8)
	local text
	if destroyed then
		text = Theme.Icons.Tower .. (own and " YOUR TOWER: DESTROYED" or " DESTROYED")
		rec.fill.BackgroundColor3 = C.Grey
		rec.stroke.Color = C.Red
	else
		text = string.format("%s%s %s/%s", Theme.Icons.Tower, own and " YOUR TOWER" or "", Theme.formatNumber(hp), Theme.formatNumber(max))
		rec.fill.BackgroundColor3 = pct < 0.25 and C.HpLow or C.HpLow:Lerp(C.Hp, math.clamp((pct - 0.25) / 0.5, 0, 1))
		rec.stroke.Color = own and Color3.new(1, 1, 1) or C.Stroke
	end
	if rec.label.Text ~= text then
		rec.label.Text = text
	end
	if rec.lastHp and hp < rec.lastHp then
		rec.flash.BackgroundTransparency = 0.3
		Theme.tween(rec.flash, 0.3, { BackgroundTransparency = 1 })
		jitter(rec)
	end
	rec.lastHp = hp
end

local function scan()
	local map = Workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	if not plots then
		return
	end
	for _, plot in plots:GetChildren() do
		if not bars[plot] then
			local tower = plot:FindFirstChild("Tower")
			local anchor = tower and tower:FindFirstChild("HpAnchor")
			if anchor and anchor:IsA("BasePart") then
				TowerBars.refresh(build(plot, anchor))
			end
		end
	end
end

function TowerBars.refreshAll()
	for _, rec in bars do
		TowerBars.refresh(rec)
	end
end

-- Low-HP pulse for your own bar (called by the 0.2 s ticker; no-op outside invasions).
function TowerBars.tick(now: number)
	if not phaseOn() then
		return
	end
	for _, rec in bars do
		if rec.own and rec.gui.Enabled and rec.lastHp then
			local max = Store.state.towerMaxHp or tonumber(rec.plot:GetAttribute("TowerMaxHp"))
			if max and max > 0 and rec.lastHp > 0 and rec.lastHp / max < 0.25 then
				local on = math.floor(now * 2.5) % 2 == 0
				rec.fill.BackgroundColor3 = on and C.HpLow or Color3.fromRGB(140, 25, 25)
			end
		end
	end
end

function TowerBars.init()
	playerGui = player:WaitForChild("PlayerGui")
	Store.changed:Connect(TowerBars.refreshAll)
	Store.cycleChanged:Connect(function()
		scan()
		TowerBars.refreshAll()
	end)
	task.spawn(function()
		while true do
			scan()
			task.wait(3)
		end
	end)
end

return TowerBars
