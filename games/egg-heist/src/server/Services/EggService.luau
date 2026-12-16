--!nonstrict
-- EggService: pedestal eggs on the road, stealing, carrying, dropping and returning.
--
-- Egg record states:
--   "Pedestal"  sitting on its pedestal (prompt "Steal Egg")
--   "Carried"   welded above a player's head (attribute Carried = true)
--   "Dropped"   anchored on the ground where the carrier was flung / died (prompt "Steal Egg");
--               returns to its pedestal after Config.DroppedEggReturnSeconds untouched
--   "Delivered" handed to HatchService; the pedestal refills after Config.EggRespawnSeconds
--
-- Fires CarrierChanged(zoneIndex) whenever who-carries-what changes for a zone (GuardianService).
--
-- Debug eggs (giveDebugEgg) have no pedestal: guardians ignore them, and if dropped / returned
-- they simply vanish.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(script.Parent.Parent.Util.Signal)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local ModelFactory = require(script.Parent.Parent.Util.ModelFactory)
local Weighted = require(script.Parent.Parent.Util.Weighted)
local notify = require(script.Parent.Parent.Util.Notify)

local PICKUP_MAX_DISTANCE = 16
local WATCHDOG_TICK = 0.2

local EggService = {}
EggService.CarrierChanged = Signal.new() -- (zoneIndex)

local Services
local eggs = {} -- [rec] = true (every live egg record)
local carriedBy = {} -- [Player] = rec
local lastPos = {} -- [Player] = Vector3 (last valid carrier position)

local function fireEggEvent(player: Player?, event: string, payload)
	if player and player.Parent == Players then
		Remotes.get("EggEvent"):FireClient(player, event, payload)
	end
end

local function payloadFor(rec, extra)
	local p = { eggId = rec.eggId, rarity = rec.rarity, zoneIndex = rec.zoneIndex }
	if extra then
		for k, v in extra do
			p[k] = v
		end
	end
	return p
end

local function setPrompt(rec, enabled: boolean)
	if rec.prompt then
		rec.prompt.Enabled = enabled
	end
end

local function pedestalTop(ped): Vector3
	return MapUtil.topOf(ped.part)
end

local function anchorAt(rec, surface: Vector3)
	local model = rec.model
	if rec.weld then
		rec.weld:Destroy()
		rec.weld = nil
	end
	if model.PrimaryPart then
		model.PrimaryPart.Anchored = true
	end
	MapUtil.placeOnSurface(model, surface, rec.pedestal.part.CFrame)
	model:SetAttribute("Carried", false)
end

local function spawnEgg(ped)
	if ped.egg then
		return
	end
	local zoneCfg = Config.Zones[ped.zoneIndex]
	local eggId = Weighted.choice(Config.ZoneEggs[zoneCfg.id] or {}) or "SproutDinoEgg"
	local rarity = Weighted.pick(zoneCfg.eggPool, Config.Rarities) or "Common"
	local model = ModelFactory.egg(eggId, rarity)
	model.Name = "Egg_" .. ped.key
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.Massless = true
			d.Anchored = false
		end
	end
	model:SetAttribute("Carried", false)
	model:SetAttribute("PedestalId", ped.key)
	model:SetAttribute("HatchProgress", 0)

	local rec = {
		model = model,
		eggId = eggId,
		rarity = rarity,
		zoneIndex = ped.zoneIndex,
		pedestal = ped,
		state = "Pedestal",
		carrier = nil,
		lastCarrier = nil,
		weld = nil,
		prompt = nil,
		returnToken = nil,
	}
	ped.egg = rec
	eggs[rec] = true

	model.PrimaryPart.Anchored = true
	MapUtil.placeOnSurface(model, pedestalTop(ped), ped.part.CFrame)
	model.Parent = MapUtil.runtimeFolder("Eggs")

	local eggName = Config.Eggs[eggId] and Config.Eggs[eggId].displayName or eggId
	local prompt = MapUtil.makePrompt(model.PrimaryPart, "Steal Egg", rarity .. " " .. eggName, 0.4, 10)
	rec.prompt = prompt
	prompt.Triggered:Connect(function(player)
		EggService.tryPickup(player, rec)
	end)
end

local function scheduleRespawn(ped)
	task.delay(Config.EggRespawnSeconds, function()
		if not ped.egg then
			spawnEgg(ped)
		end
	end)
end

-- Detach from the current carrier (if any) without placing the model anywhere.
local function detachFromCarrier(rec)
	local carrier = rec.carrier
	if rec.weld then
		rec.weld:Destroy()
		rec.weld = nil
	end
	if rec.model.PrimaryPart then
		rec.model.PrimaryPart.Anchored = true
	end
	rec.model:SetAttribute("Carried", false)
	if carrier then
		if carriedBy[carrier] == rec then
			carriedBy[carrier] = nil
		end
		rec.lastCarrier = carrier
		rec.carrier = nil
		Services.Player.refreshSpeed(carrier)
		Services.State.markDirty(carrier)
	end
	return carrier
end

local function destroyDebugEgg(rec, reason: string)
	local carrier = detachFromCarrier(rec)
	rec.state = "Delivered"
	rec.returnToken = nil
	eggs[rec] = nil
	rec.model:Destroy()
	fireEggEvent(carrier or rec.lastCarrier, "Returned", payloadFor(rec, { reason = reason }))
end

local function returnToPedestal(rec, reason: string)
	if not eggs[rec] or rec.state == "Pedestal" or rec.state == "Delivered" then
		return
	end
	if rec.debug then
		destroyDebugEgg(rec, reason)
		return
	end
	local zoneIndex = rec.zoneIndex
	local carrier = detachFromCarrier(rec)
	rec.state = "Pedestal"
	rec.returnToken = nil
	anchorAt(rec, pedestalTop(rec.pedestal))
	setPrompt(rec, true)
	fireEggEvent(carrier or rec.lastCarrier, "Returned", payloadFor(rec, { reason = reason }))
	EggService.CarrierChanged:Fire(zoneIndex)
end

local attachToPlayer

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
function EggService.tryPickup(player: Player, rec)
	if not eggs[rec] or (rec.state ~= "Pedestal" and rec.state ~= "Dropped") then
		return
	end
	if not Services.Data.isLoaded(player) then
		return
	end
	if Services.Invasion.getPhase() == "Invasion" then
		notify(player, "warning", "The road is closed during an invasion!")
		return
	end
	if carriedBy[player] then
		notify(player, "warning", "You can only carry one egg at a time!")
		return
	end
	local char, root = MapUtil.getAliveCharacter(player)
	local shell = rec.model.PrimaryPart
	if not char or not root or not shell then
		return
	end
	if (root.Position - shell.Position).Magnitude > PICKUP_MAX_DISTANCE then
		return
	end
	attachToPlayer(player, rec, char, root, shell)
end

-- Weld `rec` above the player's head and mark it carried.
attachToPlayer = function(player: Player, rec, char: Model, root: BasePart, shell: BasePart)
	-- weld the egg above the head
	local head = char:FindFirstChild("Head")
	local headTop = if head and head:IsA("BasePart") then (head.Position.Y + head.Size.Y / 2 - root.Position.Y) else 2.5
	local size = rec.model:GetExtentsSize()
	rec.returnToken = nil
	-- a classic Weld (not WeldConstraint) so the client animator can bob the egg via C0/C1
	local offset = CFrame.new(0, headTop + size.Y / 2 + 0.4, 0)
	shell.Anchored = true
	rec.model:PivotTo(root.CFrame * offset)
	local weld = Instance.new("Weld")
	weld.Name = "CarryWeld"
	weld.Part0 = root
	weld.Part1 = shell
	weld.C0 = offset
	weld.C1 = CFrame.identity
	weld.Parent = shell
	shell.Anchored = false
	rec.weld = weld

	local fromPedestal = rec.state == "Pedestal"
	rec.state = "Carried"
	rec.carrier = player
	rec.lastCarrier = player
	carriedBy[player] = rec
	lastPos[player] = root.Position
	rec.model:SetAttribute("Carried", true)
	setPrompt(rec, false)

	Services.Player.refreshSpeed(player)
	Services.State.markDirty(player)
	fireEggEvent(player, "Picked", payloadFor(rec, { fromPedestal = fromPedestal }))
	EggService.CarrierChanged:Fire(rec.zoneIndex)
end

-- Drop the player's carried egg at `position` (defaults to their last known position).
function EggService.drop(player: Player, position: Vector3?, reason: string?)
	local rec = carriedBy[player]
	if not rec then
		return
	end
	local pos = position or lastPos[player]
	detachFromCarrier(rec)
	lastPos[player] = nil

	local ground = pos and MapUtil.groundBelow(pos, { rec.model })
	if rec.debug then
		destroyDebugEgg(rec, reason or "dropped")
		return
	end
	if not ground or ground.Z < Config.World.RedLineZ then
		-- fell into the void or was dropped in the safe area: straight back home
		rec.state = "Dropped" -- so returnToPedestal accepts it
		returnToPedestal(rec, reason or "dropped")
		return
	end

	rec.state = "Dropped"
	anchorAt(rec, ground)
	setPrompt(rec, true)
	local token = {}
	rec.returnToken = token
	task.delay(Config.DroppedEggReturnSeconds, function()
		if rec.returnToken == token and rec.state == "Dropped" then
			returnToPedestal(rec, "timeout")
		end
	end)
	fireEggEvent(player, "Dropped", payloadFor(rec, { position = ground, reason = reason or "dropped" }))
	EggService.CarrierChanged:Fire(rec.zoneIndex)
end

-- Removes the carried egg for hatching. Returns eggId, rarity, zoneIndex (or nil).
function EggService.takeForDelivery(player: Player): (string?, string?, number?)
	local rec = carriedBy[player]
	if not rec then
		return nil
	end
	detachFromCarrier(rec)
	lastPos[player] = nil
	rec.state = "Delivered"
	rec.returnToken = nil
	eggs[rec] = nil
	rec.model:Destroy()
	local ped = rec.pedestal
	if ped and not rec.debug then
		if ped.egg == rec then
			ped.egg = nil
		end
		scheduleRespawn(ped)
	end
	local data = Services.Data.get(player)
	if data then
		data.stats.eggsStolen += 1
	end
	EggService.CarrierChanged:Fire(rec.zoneIndex)
	return rec.eggId, rec.rarity, rec.zoneIndex
end

-- Every carried or dropped egg goes back to its pedestal (invasion start).
function EggService.returnAll(reason: string)
	for rec in table.clone(eggs) do
		if rec.state == "Carried" or rec.state == "Dropped" then
			returnToPedestal(rec, reason)
		end
	end
end

function EggService.isCarrying(player: Player): boolean
	return carriedBy[player] ~= nil
end

-- PlayerState.carrying shape
function EggService.getCarrying(player: Player)
	local rec = carriedBy[player]
	if not rec then
		return nil
	end
	return { eggId = rec.eggId, rarity = rec.rarity }
end

function EggService.getCarriersForZone(zoneIndex: number): { Player }
	local list = {}
	for player, rec in carriedBy do
		if rec.zoneIndex == zoneIndex and not rec.debug and player.Parent == Players then
			table.insert(list, player)
		end
	end
	return list
end

-- Debug: put a fresh egg of `rarity` in the player's hands as if stolen (no pedestal; guardians
-- ignore it). Returns false + reason on failure.
function EggService.giveDebugEgg(player: Player, rarity: string): (boolean, string?)
	if not Config.HatchSeconds[rarity] then
		return false, "Unknown rarity."
	end
	if carriedBy[player] then
		return false, "You are already carrying an egg."
	end
	local char, root = MapUtil.getAliveCharacter(player)
	if not char or not root then
		return false, "No character."
	end
	-- deepest zone whose pool contains this rarity decides which egg ids are possible
	local zoneIndex = 1
	for i, zoneCfg in Config.Zones do
		if zoneCfg.eggPool and (zoneCfg.eggPool[rarity] or 0) > 0 then
			zoneIndex = i
		end
	end
	local zoneCfg = Config.Zones[zoneIndex]
	local eggId = Weighted.choice(Config.ZoneEggs[zoneCfg.id] or {}) or "SproutDinoEgg"
	local model = ModelFactory.egg(eggId, rarity)
	local shell = model.PrimaryPart
	if not shell then
		model:Destroy()
		return false, "Egg model has no PrimaryPart."
	end
	model.Name = "Egg_Debug"
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanTouch = false
			d.Massless = true
			d.Anchored = false
		end
	end
	model:SetAttribute("Carried", false)
	model:SetAttribute("HatchProgress", 0)
	shell.Anchored = true
	model:PivotTo(root.CFrame)
	model.Parent = MapUtil.runtimeFolder("Eggs")
	local rec = {
		model = model,
		eggId = eggId,
		rarity = rarity,
		zoneIndex = zoneIndex,
		pedestal = nil,
		debug = true,
		state = "Dropped",
		carrier = nil,
		lastCarrier = nil,
		weld = nil,
		prompt = nil,
		returnToken = nil,
	}
	eggs[rec] = true
	attachToPlayer(player, rec, char, root, shell)
	return true
end

-- Is any egg of this zone currently carried (used by guardians)?
function EggService.zoneHasCarrier(zoneIndex: number): boolean
	return #EggService.getCarriersForZone(zoneIndex) > 0
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function watchdog()
	for player, rec in table.clone(carriedBy) do
		local _, root = MapUtil.getAliveCharacter(player)
		local weldOk = rec.weld and rec.weld.Parent and rec.weld.Part0 == root
		if root and weldOk and root.Position.Y > workspace.FallenPartsDestroyHeight + 30 then
			lastPos[player] = root.Position
		elseif root and root.Position.Y <= workspace.FallenPartsDestroyHeight + 30 then
			EggService.drop(player, nil, "fell") -- lastPos is the last safe spot
		elseif not root or not weldOk then
			EggService.drop(player, nil, "lost")
		end
	end
end

function EggService.init(services)
	Services = services
end

function EggService.start()
	for zoneIndex, zoneCfg in Config.Zones do
		local zone = MapUtil.getZone(zoneIndex)
		if not zone then
			warn("[EggService] Map.Road.Zone" .. zoneIndex .. " missing")
			continue
		end
		local parts = MapUtil.numbered(zone:FindFirstChild("Pedestals"), "Pedestal")
		for n, part in parts do
			if part:IsA("BasePart") then
				local ped = {
					key = part:GetAttribute("PedestalId") or string.format("Z%dP%d", zoneIndex, n),
					zoneIndex = zoneIndex,
					zoneId = zoneCfg.id,
					index = n,
					part = part,
					egg = nil,
				}
				spawnEgg(ped)
			end
		end
	end

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= WATCHDOG_TICK then
			acc = 0
			watchdog()
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastPos[player] = nil
	end)
end

return EggService
