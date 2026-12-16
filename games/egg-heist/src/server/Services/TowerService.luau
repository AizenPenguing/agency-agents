--!nonstrict
-- TowerService: creatures placed on the owner's tower slots.
--   PlaceCreature(uid, slot) / RemoveCreature(slot) remotes (validated + rate-limited)
--   models are anchored on top of Tower.Slots.Slot<i>, facing the monster path, AnimState "Idle"
--   unlocked slots (Stats.towerSlots) are shown with Transparency 0, locked ones hidden
--   damageRandom() is used by MonsterService when monsters hit the wall; 0 HP -> injured.
--   Tower HP (per plot): Config.Tower.MaxHp, full at the start of every invasion. Monsters at the
--   wall hit the tower (x Defense) AND a pet. 0 HP -> "Destroyed" for the rest of the invasion,
--   the owner loses coins once per invasion. Plot attributes TowerHp / TowerMaxHp /
--   TowerDestroyed are flushed at most every ATTR_FLUSH seconds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local ModelFactory = require(script.Parent.Parent.Util.ModelFactory)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Stats = require(script.Parent.Parent.Util.Stats)
local notify = require(script.Parent.Parent.Util.Notify)

local HURT_POSE_SECONDS = 0.35
local ATTR_FLUSH = 0.2 -- tower HP attributes / state at most 5x per second

local TowerService = {}

local Services
local placed = {} -- [Player] = { [slotIndex] = { uid, model } }
local limiter = RateLimiter.new(6, 1)
local injuredThisWave = {} -- [uid] = true (cleared by InvasionService at wave end)
local towers = {} -- [plotIndex] = { hp, destroyed, lossTaken, dirty }

local function getSlotPart(plotIndex: number, slot: number): BasePart?
	local part = MapUtil.find(MapUtil.getPlot(plotIndex), "Tower", "Slots", "Slot" .. slot)
	return part and part:IsA("BasePart") and part or nil
end

-- Where creatures should look: the middle of the monster path (fallback: wall hit zone).
local function facingPoint(plotIndex: number): Vector3?
	local plot = MapUtil.getPlot(plotIndex)
	local nodes = MapUtil.numbered(MapUtil.find(plot, "MonsterPath"), "Node")
	if #nodes > 0 then
		local sum = Vector3.zero
		for _, n in nodes do
			sum += n.Position
		end
		return sum / #nodes
	end
	local hit = MapUtil.find(plot, "Wall", "HitZone")
	return hit and hit:IsA("BasePart") and hit.Position or nil
end

local function despawnSlot(player: Player, slot: number)
	local slots = placed[player]
	local entry = slots and slots[slot]
	if entry then
		if entry.model then
			entry.model:Destroy()
		end
		slots[slot] = nil
	end
end

local function spawnInSlot(player: Player, creature, slot: number): boolean
	local plotIndex = Services.Plot.getPlotIndex(player)
	local slotPart = plotIndex and getSlotPart(plotIndex, slot)
	if not slotPart then
		return false
	end
	despawnSlot(player, slot)
	local model = ModelFactory.creature(creature.id, creature.rarity)
	MapUtil.prepareStatic(model)
	model.Name = "Creature_" .. creature.id
	local top = MapUtil.topOf(slotPart)
	local look = facingPoint(plotIndex)
	MapUtil.placeOnSurface(model, top, if look then MapUtil.flatFacing(top, look) else slotPart.CFrame)
	model:SetAttribute("AnimState", "Idle")
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("CreatureUid", creature.uid)
	local hum = model:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.BreakJointsOnDeath = false
	end
	model.Parent = MapUtil.runtimeFolder("Tower")
	placed[player] = placed[player] or {}
	placed[player][slot] = { uid = creature.uid, model = model }
	return true
end

local function creatureInSlot(data, slot: number)
	for _, c in data.creatures do
		if c.slot == slot then
			return c
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------
-- Show unlocked slots for the owner's plot.
function TowerService.refreshSlots(player: Player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	local data = Services.Data.get(player)
	if not plotIndex or not data then
		return
	end
	local unlocked = Stats.towerSlots(data)
	for i = 1, Config.TowerSlots.Max do
		local part = getSlotPart(plotIndex, i)
		if part then
			part.Transparency = if i <= unlocked then 0 else 1
		end
	end
end

function TowerService.place(player: Player, uid: string, slot: number): (boolean, string?)
	local data = Services.Data.get(player)
	if not data or not Services.Plot.getPlotIndex(player) then
		return false, "You need a nest first."
	end
	local creature = data.creatures[uid]
	if not creature then
		return false, "Unknown pet."
	end
	if creature.injuredWaves > 0 then
		return false, "That pet is injured and must rest (or heal it)."
	end
	if slot > Stats.towerSlots(data) then
		return false, "That tower slot is locked."
	end
	if creature.slot == slot then
		return true
	end
	local occupant = creatureInSlot(data, slot)
	if occupant and occupant.uid ~= uid then
		return false, "That slot is taken - remove its pet first."
	end
	if creature.slot then
		despawnSlot(player, creature.slot)
		creature.slot = nil
	end
	if not spawnInSlot(player, creature, slot) then
		return false, "Tower slot not found."
	end
	creature.slot = slot
	Services.State.markDirty(player)
	return true
end

function TowerService.remove(player: Player, slot: number): boolean
	local data = Services.Data.get(player)
	if not data then
		return false
	end
	local creature = creatureInSlot(data, slot)
	despawnSlot(player, slot)
	if creature then
		creature.slot = nil
		Services.State.markDirty(player)
		return true
	end
	return false
end

-- { [slot] = { uid, model } } of the player's currently placed creatures (do not mutate).
function TowerService.getPlaced(player: Player)
	return placed[player] or {}
end

function TowerService.countHealthyPlaced(player: Player): number
	local data = Services.Data.get(player)
	local n = 0
	if data then
		for _, entry in TowerService.getPlaced(player) do
			local c = data.creatures[entry.uid]
			if c and c.hp > 0 and c.injuredWaves == 0 then
				n += 1
			end
		end
	end
	return n
end

local function injure(player: Player, creature)
	creature.hp = 0
	creature.injuredWaves = Config.InjuryWaves[creature.rarity] or 1
	creature.healEndsAt = nil
	-- an injury taken during an invasion doesn't count down at the end of that same invasion
	if Services.Invasion.getPhase() == "Invasion" then
		injuredThisWave[creature.uid] = true
	end
	if creature.slot then
		despawnSlot(player, creature.slot)
		creature.slot = nil
	end
	local name = Config.Creatures[creature.id] and Config.Creatures[creature.id].displayName or creature.id
	notify(player, "danger", string.format("%s was injured! It must rest for %d invasion(s) - or heal it.", name, creature.injuredWaves))
end

-- Injure a specific healthy pet (debug menu). Returns false if it can't be injured.
function TowerService.injure(player: Player, uid: string): boolean
	local data = Services.Data.get(player)
	local creature = data and data.creatures[uid]
	if not creature or creature.injuredWaves > 0 then
		return false
	end
	injure(player, creature)
	Services.State.markDirty(player)
	return true
end

-- Despawn every placed model of the player (data is untouched). Used by the debug data reset.
function TowerService.clearPlaced(player: Player)
	local slots = placed[player]
	if slots then
		for slot in table.clone(slots) do
			despawnSlot(player, slot)
		end
	end
end

-- Monster wall hit: `amount` damage (before Defense) to a random healthy placed creature.
function TowerService.damageRandom(player: Player, amount: number)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	local candidates = {}
	for _, entry in TowerService.getPlaced(player) do
		local c = data.creatures[entry.uid]
		if c and c.hp > 0 and c.injuredWaves == 0 then
			table.insert(candidates, entry)
		end
	end
	if #candidates == 0 then
		return
	end
	local entry = candidates[math.random(1, #candidates)]
	local creature = data.creatures[entry.uid]
	local dmg = amount * Stats.upgradeValue(data, "Defense")
	creature.hp = math.max(0, creature.hp - dmg)
	if creature.hp <= 0 then
		injure(player, creature)
	elseif entry.model and entry.model.Parent then
		local model = entry.model
		model:SetAttribute("AnimState", "Hurt")
		task.delay(HURT_POSE_SECONDS, function()
			if model.Parent and model:GetAttribute("AnimState") == "Hurt" then
				model:SetAttribute("AnimState", "Idle")
			end
		end)
	end
	Services.State.markDirty(player)
end

-- Called at the end of each invasion for every online player.
function TowerService.endOfWave(player: Player)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	for uid, c in data.creatures do
		if c.injuredWaves > 0 then
			if not injuredThisWave[uid] then
				c.injuredWaves -= 1
			end
			if c.injuredWaves <= 0 then
				c.injuredWaves = 0
				c.hp = c.maxHp
				c.healEndsAt = nil -- recovered naturally; a running coin heal is no longer needed
			end
		else
			c.hp = c.maxHp
		end
		injuredThisWave[uid] = nil
	end
	Services.State.markDirty(player)
end

----------------------------------------------------------------------
-- Tower HP
----------------------------------------------------------------------
local function maxTowerHp(): number
	return math.max(1, Config.Tower.MaxHp)
end

local function towerFor(plotIndex: number)
	local t = towers[plotIndex]
	if not t then
		t = { hp = maxTowerHp(), destroyed = false, lossTaken = false, dirty = true, visualStage = -1 }
		towers[plotIndex] = t
	end
	return t
end

-- Plot.Tower.Damage parts carry DamageStage (1: <= 50% HP, 2: <= 25% HP or destroyed) and
-- ShownTransparency; SmokeSource.DamageSmoke is enabled for stage 2. stage 0 hides everything.
local function setDamageVisual(plotIndex: number, stage: number)
	local folder = MapUtil.find(MapUtil.getPlot(plotIndex), "Tower", "Damage")
	if not folder then
		return
	end
	for _, d in folder:GetDescendants() do
		if d:IsA("BasePart") then
			local partStage = tonumber(d:GetAttribute("DamageStage")) or 2
			local shown = stage >= partStage
			local shownT = tonumber(d:GetAttribute("ShownTransparency")) or 0
			d.Transparency = if shown then shownT else 1
		elseif d:IsA("Smoke") or d:IsA("ParticleEmitter") or d:IsA("Fire") then
			local holder = d.Parent
			local partStage = holder and tonumber(holder:GetAttribute("DamageStage")) or 2
			d.Enabled = stage >= partStage
		end
	end
end

local function damageStage(t): number
	local frac = t.hp / maxTowerHp()
	if t.destroyed or frac <= 0.25 then
		return 2
	elseif frac <= 0.5 then
		return 1
	end
	return 0
end

local function flushTowerAttributes()
	for plotIndex, t in towers do
		if t.dirty then
			t.dirty = false
			local plot = MapUtil.getPlot(plotIndex)
			if plot then
				plot:SetAttribute("TowerHp", math.ceil(t.hp))
				plot:SetAttribute("TowerMaxHp", maxTowerHp())
				plot:SetAttribute("TowerDestroyed", t.destroyed)
			end
			local stage = damageStage(t)
			if stage ~= t.visualStage then
				t.visualStage = stage
				setDamageVisual(plotIndex, stage)
			end
			local owner = Services.Plot.getOwner(plotIndex)
			if owner then
				Services.State.markDirty(owner)
			end
		end
	end
end

-- { hp, maxHp, destroyed } of the player's tower (full when they have no plot).
function TowerService.getTowerState(player: Player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	local t = plotIndex and towers[plotIndex]
	local max = maxTowerHp()
	if not t then
		return { hp = max, maxHp = max, destroyed = false }
	end
	return { hp = math.ceil(math.min(t.hp, max)), maxHp = max, destroyed = t.destroyed }
end

local function applyDestroyLoss(player: Player, t)
	if t.lossTaken then
		notify(player, "danger", "Your tower fell again!")
		return
	end
	t.lossTaken = true
	local data = Services.Data.get(player)
	if not data then
		return
	end
	local cfg = Config.Tower
	local loss = math.floor(data.coins * cfg.DestroyedCoinLossPercent)
	loss = math.clamp(loss, cfg.DestroyedCoinLossMin, math.max(cfg.DestroyedCoinLossMin, cfg.DestroyedCoinLossMax))
	loss = math.max(0, math.min(loss, data.coins))
	data.coins -= loss
	if loss > 0 then
		notify(player, "danger", string.format("Your tower fell! You lost %d coins.", loss))
	else
		notify(player, "danger", "Your tower fell!")
	end
	Services.State.markDirty(player)
end

-- Damage the player's tower. `raw` skips the Defense multiplier (debug). Returns true if this
-- hit destroyed it.
function TowerService.damageTower(player: Player, amount: number, raw: boolean?): boolean
	local plotIndex = Services.Plot.getPlotIndex(player)
	local data = Services.Data.get(player)
	if not plotIndex or not data or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return false
	end
	local t = towerFor(plotIndex)
	if t.destroyed then
		return false
	end
	local dmg = if raw then amount else amount * Stats.upgradeValue(data, "Defense")
	t.hp = math.max(0, math.min(t.hp, maxTowerHp()) - dmg)
	t.dirty = true
	if t.hp <= 0 then
		t.destroyed = true
		applyDestroyLoss(player, t)
		return true
	end
	return false
end

-- Full HP, not destroyed. `newInvasion` also re-arms the once-per-invasion coin loss.
function TowerService.repairTower(plotIndex: number, newInvasion: boolean?)
	local t = towerFor(plotIndex)
	t.hp = maxTowerHp()
	t.destroyed = false
	if newInvasion then
		t.lossTaken = false
	end
	t.dirty = true
end

function TowerService.repairAll(newInvasion: boolean?)
	for plotIndex in Services.Plot.getOwners() do
		TowerService.repairTower(plotIndex, newInvasion)
	end
end

-- Config.Tower.MaxHp changed at runtime (debug): outside invasions towers are refilled,
-- during one the current HP is only clamped.
function TowerService.onMaxHpChanged()
	local invasion = Services.Invasion.getPhase() == "Invasion"
	for _, t in towers do
		if not invasion and not t.destroyed then
			t.hp = maxTowerHp()
		else
			t.hp = math.min(t.hp, maxTowerHp())
		end
		t.dirty = true
	end
end

-- One monster hit at the wall: damages the tower (unless destroyed) and a random pet.
function TowerService.monsterHit(player: Player, amount: number)
	if Services.Debug.isGodMode(player) then
		return
	end
	amount *= Services.Debug.getMultiplier("MonsterDamageMultiplier")
	if amount <= 0 then
		return
	end
	TowerService.damageTower(player, amount)
	TowerService.damageRandom(player, amount)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------
local function setupPlot(player: Player, plotIndex: number)
	local data = Services.Data.get(player)
	if not data then
		return
	end
	TowerService.repairTower(plotIndex, true)
	TowerService.refreshSlots(player)
	local unlocked = Stats.towerSlots(data)
	local used = {}
	for _, c in data.creatures do
		if c.slot then
			if c.slot <= unlocked and not used[c.slot] and c.injuredWaves == 0 and spawnInSlot(player, c, c.slot) then
				used[c.slot] = true
			else
				c.slot = nil
			end
		end
	end
	Services.State.markDirty(player)
end

local function teardownPlot(player: Player, plotIndex: number)
	local slots = placed[player]
	if slots then
		for slot in table.clone(slots) do
			despawnSlot(player, slot)
		end
	end
	placed[player] = nil
	towers[plotIndex] = nil
	setDamageVisual(plotIndex, 0)
	local plot = MapUtil.getPlot(plotIndex)
	if plot then
		plot:SetAttribute("TowerHp", nil)
		plot:SetAttribute("TowerMaxHp", nil)
		plot:SetAttribute("TowerDestroyed", nil)
	end
	for i = 1, Config.TowerSlots.Max do
		local part = getSlotPart(plotIndex, i)
		if part then
			part.Transparency = if i <= Config.TowerSlots.Start then 0 else 1
		end
	end
end

local function validSlot(slot): boolean
	return type(slot) == "number" and slot == slot and slot == math.floor(slot) and slot >= 1 and slot <= Config.TowerSlots.Max
end

function TowerService.init(services)
	Services = services
end

function TowerService.start()
	Services.Plot.PlotAssigned:Connect(setupPlot)
	Services.Plot.PlotReleased:Connect(teardownPlot)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= ATTR_FLUSH then
			acc = 0
			flushTowerAttributes()
		end
	end)

	Remotes.get("PlaceCreature").OnServerEvent:Connect(function(player, uid, slot)
		if not limiter:check(player) then
			return
		end
		if type(uid) ~= "string" or #uid > 64 or not validSlot(slot) then
			return
		end
		local ok, msg = TowerService.place(player, uid, slot)
		if not ok and msg then
			notify(player, "warning", msg)
		end
	end)

	Remotes.get("RemoveCreature").OnServerEvent:Connect(function(player, slot)
		if not limiter:check(player) or not validSlot(slot) then
			return
		end
		TowerService.remove(player, slot)
	end)
end

return TowerService
