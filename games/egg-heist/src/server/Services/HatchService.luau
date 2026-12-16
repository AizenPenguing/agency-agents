--!nonstrict
-- HatchService: the four hatch pads on each owned plot.
--   free pad   -> prompt "Place Egg" (owner only, needs a carried egg)
--   hatching   -> egg model on the pad, attribute HatchProgress 0..1 updated every TICK
--   ready      -> creature model on the pad + prompt "Collect" (owner only)
-- Collect adds the creature to PlayerData and fires EggEvent "Hatched".
-- Hatching survives rejoin: PlayerData.hatching["<pad>"] = { eggId, rarity, endsAtUnix, duration }.
-- Owner-only prompts carry attribute OwnerUserId (and RequiresCarry for "Place Egg") so the
-- client PromptController can hide them for everyone else; the server validates regardless.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MapUtil = require(script.Parent.Parent.Util.MapUtil)
local ModelFactory = require(script.Parent.Parent.Util.ModelFactory)
local Stats = require(script.Parent.Parent.Util.Stats)
local notify = require(script.Parent.Parent.Util.Notify)

local TICK = 0.3
local HATCH_REVEAL_DELAY = 1.0 -- time between HatchProgress = 1 (burst) and the creature appearing
local PROMPT_DISTANCE = 10
local ACTION_MAX_DISTANCE = 18

local HatchService = {}

local Services
local pads = {} -- [plotIndex] = { [padIndex] = padRec }

local function clearPad(padRec)
	padRec.token = {}
	if padRec.prompt then
		padRec.prompt:Destroy()
		padRec.prompt = nil
	end
	if padRec.model then
		padRec.model:Destroy()
		padRec.model = nil
	end
end

local function ownerPrompt(padRec, action: string, objectText: string, requiresCarry: boolean)
	local prompt = MapUtil.makePrompt(padRec.part, action, objectText, 0.3, PROMPT_DISTANCE)
	prompt:SetAttribute("OwnerUserId", padRec.owner.UserId)
	prompt:SetAttribute("RequiresCarry", requiresCarry)
	padRec.prompt = prompt
	return prompt
end

local function closeEnough(player: Player, padRec): boolean
	local _, root = MapUtil.getAliveCharacter(player)
	return root ~= nil and (root.Position - padRec.part.Position).Magnitude <= ACTION_MAX_DISTANCE
end

local onPlace, onCollect

-- (Re)builds the visuals + prompt of one pad from PlayerData.
local function render(padRec)
	clearPad(padRec)
	local owner = padRec.owner
	local data = Services.Data.get(owner)
	if not data or not padRec.part.Parent then
		return
	end
	local h = data.hatching[tostring(padRec.padIndex)]
	if not h then
		padRec.serverEndsAt = nil
		padRec.duration = nil
		padRec.ready = false
		local prompt = ownerPrompt(padRec, "Place Egg", "Hatch Pad " .. padRec.padIndex, true)
		prompt.Triggered:Connect(function(player)
			onPlace(player, padRec)
		end)
		return
	end

	if not padRec.serverEndsAt then
		padRec.serverEndsAt = workspace:GetServerTimeNow() + math.max(0, h.endsAtUnix - os.time())
	end
	padRec.duration = h.duration
	local top = MapUtil.topOf(padRec.part)

	if padRec.ready or workspace:GetServerTimeNow() >= padRec.serverEndsAt then
		padRec.ready = true
		local creatureId = Config.Eggs[h.eggId] and Config.Eggs[h.eggId].hatches or "Sproutosaur"
		local model = ModelFactory.creature(creatureId, h.rarity)
		MapUtil.prepareStatic(model)
		MapUtil.placeOnSurface(model, top, padRec.part.CFrame)
		model:SetAttribute("AnimState", "Idle")
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
		model.Parent = MapUtil.runtimeFolder("Hatching")
		padRec.model = model
		local name = Config.Creatures[creatureId] and Config.Creatures[creatureId].displayName or creatureId
		local prompt = ownerPrompt(padRec, "Collect", h.rarity .. " " .. name, false)
		prompt.Triggered:Connect(function(player)
			onCollect(player, padRec)
		end)
	else
		local model = ModelFactory.egg(h.eggId, h.rarity)
		MapUtil.prepareStatic(model)
		MapUtil.placeOnSurface(model, top, padRec.part.CFrame)
		model:SetAttribute("Carried", false)
		model:SetAttribute("HatchProgress", 0)
		model.Parent = MapUtil.runtimeFolder("Hatching")
		padRec.model = model
	end
end

onPlace = function(player: Player, padRec)
	if player ~= padRec.owner then
		notify(player, "warning", "Not your base!")
		return
	end
	local data = Services.Data.get(player)
	if not data or not closeEnough(player, padRec) then
		return
	end
	local key = tostring(padRec.padIndex)
	if data.hatching[key] then
		notify(player, "warning", "This pad is busy.")
		return
	end
	if not Services.Egg.isCarrying(player) then
		notify(player, "info", "Steal an egg from the road first!")
		return
	end
	local eggId, rarity = Services.Egg.takeForDelivery(player)
	if not eggId or not rarity then
		return
	end
	local duration = (Config.HatchSeconds[rarity] or 30)
		* Stats.upgradeValue(data, "HatchSpeed")
		* Services.Debug.getMultiplier("HatchTimeMultiplier")
	duration = math.max(1, duration)
	data.hatching[key] = {
		eggId = eggId,
		rarity = rarity,
		endsAtUnix = os.time() + math.ceil(duration),
		duration = duration,
	}
	padRec.serverEndsAt = workspace:GetServerTimeNow() + duration
	padRec.ready = false
	render(padRec)
	Remotes.get("EggEvent"):FireClient(player, "Delivered", {
		eggId = eggId,
		rarity = rarity,
		padIndex = padRec.padIndex,
		endsAt = padRec.serverEndsAt,
	})
	notify(player, "success", "Egg placed! It will hatch in " .. math.ceil(duration) .. "s.")
	Services.State.markDirty(player)
end

onCollect = function(player: Player, padRec)
	if player ~= padRec.owner then
		notify(player, "warning", "Not your base!")
		return
	end
	local data = Services.Data.get(player)
	if not data or not padRec.ready or not closeEnough(player, padRec) then
		return
	end
	local key = tostring(padRec.padIndex)
	local h = data.hatching[key]
	if not h then
		return
	end
	local creatureId = Config.Eggs[h.eggId] and Config.Eggs[h.eggId].hatches
	if not creatureId or not Config.Creatures[creatureId] then
		return
	end
	local uid = HatchService.addCreature(player, creatureId, h.rarity)
	if not uid then
		notify(player, "warning", "Your pet collection is full!")
		return
	end
	data.hatching[key] = nil
	padRec.ready = false
	padRec.serverEndsAt = nil
	render(padRec)
	Remotes.get("EggEvent"):FireClient(player, "Hatched", { creatureId = creatureId, rarity = h.rarity, uid = uid, padIndex = padRec.padIndex })
	-- Hatch reveal UI announces this; no toast to avoid duplicates.
	-- notify(player, "success", "You hatched a " .. h.rarity .. " " .. (Config.Creatures[creatureId].displayName or creatureId) .. "!")
	Services.State.markDirty(player)
end

-- Adds a new healthy pet to the player's data. Returns its uid, or nil if the collection is full
-- or the id/rarity is unknown.
function HatchService.addCreature(player: Player, creatureId: string, rarity: string): string?
	local data = Services.Data.get(player)
	if not data or not Config.Creatures[creatureId] or not Config.RarityStatMultiplier[rarity] then
		return nil
	end
	local count = 0
	for _ in data.creatures do
		count += 1
	end
	if count >= (Config.MaxCreatures or 60) then
		return nil
	end
	local maxHp, damage = Stats.creatureStats(creatureId, rarity)
	local uid = HttpService:GenerateGUID(false)
	data.creatures[uid] = {
		uid = uid,
		id = creatureId,
		rarity = rarity,
		hp = maxHp,
		maxHp = maxHp,
		damage = damage,
		slot = nil,
		injuredWaves = 0,
	}
	return uid
end

local function tick()
	local now = workspace:GetServerTimeNow()
	for _, plotPads in pads do
		for _, padRec in plotPads do
			if padRec.serverEndsAt and not padRec.ready and padRec.model and padRec.duration then
				local progress = math.clamp(1 - (padRec.serverEndsAt - now) / padRec.duration, 0, 1)
				if now >= padRec.serverEndsAt then
					padRec.ready = true
					padRec.model:SetAttribute("HatchProgress", 1)
					local token = padRec.token
					task.delay(HATCH_REVEAL_DELAY, function()
						if padRec.token == token and padRec.owner.Parent == Players then
							render(padRec)
							notify(padRec.owner, "success", "An egg is ready to collect!")
							Services.State.markDirty(padRec.owner)
						end
					end)
				else
					-- keep it strictly below 1 until done so the animator sees the <1 -> >=1 edge
					padRec.model:SetAttribute("HatchProgress", math.min(progress, 0.99))
				end
			end
		end
	end
end

-- Debug: every egg hatching on the player's pads finishes now. Returns how many.
function HatchService.finishAll(player: Player): number
	local plotIndex = Services.Plot.getPlotIndex(player)
	local plotPads = plotIndex and pads[plotIndex]
	local data = Services.Data.get(player)
	if not plotPads or not data then
		return 0
	end
	local n = 0
	local now = workspace:GetServerTimeNow()
	for padIndex, padRec in plotPads do
		local h = data.hatching[tostring(padIndex)]
		if h and padRec.owner == player and not padRec.ready and padRec.serverEndsAt then
			h.endsAtUnix = os.time()
			padRec.serverEndsAt = math.min(padRec.serverEndsAt, now)
			n += 1
		end
	end
	Services.State.markDirty(player)
	return n
end

-- Rebuild every pad of the player's plot from PlayerData (after a debug data reset).
function HatchService.rerender(player: Player)
	local plotIndex = Services.Plot.getPlotIndex(player)
	local plotPads = plotIndex and pads[plotIndex]
	if not plotPads then
		return
	end
	for _, padRec in plotPads do
		padRec.serverEndsAt = nil
		padRec.ready = false
		render(padRec)
	end
	Services.State.markDirty(player)
end

function HatchService.getServerEndsAt(player: Player, padIndex: number): number?
	local plotIndex = Services.Plot.getPlotIndex(player)
	local plotPads = plotIndex and pads[plotIndex]
	local padRec = plotPads and plotPads[padIndex]
	if padRec and padRec.owner == player then
		return padRec.serverEndsAt
	end
	return nil
end

local function setupPlot(player: Player, plotIndex: number)
	local plot = MapUtil.getPlot(plotIndex)
	local folder = plot and plot:FindFirstChild("HatchPads")
	if not folder then
		warn("[HatchService] Plot" .. plotIndex .. ".HatchPads missing")
		return
	end
	pads[plotIndex] = {}
	for padIndex = 1, Config.HatchPads do
		local part = folder:FindFirstChild("Pad" .. padIndex)
		if part and part:IsA("BasePart") then
			local padRec = {
				plotIndex = plotIndex,
				padIndex = padIndex,
				part = part,
				owner = player,
				model = nil,
				prompt = nil,
				serverEndsAt = nil,
				duration = nil,
				ready = false,
				token = {},
			}
			pads[plotIndex][padIndex] = padRec
			render(padRec)
		end
	end
	Services.State.markDirty(player)
end

local function teardownPlot(_player: Player, plotIndex: number)
	local plotPads = pads[plotIndex]
	if plotPads then
		for _, padRec in plotPads do
			clearPad(padRec)
		end
	end
	pads[plotIndex] = nil
end

function HatchService.init(services)
	Services = services
end

function HatchService.start()
	Services.Plot.PlotAssigned:Connect(setupPlot)
	Services.Plot.PlotReleased:Connect(teardownPlot)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= TICK then
			acc = 0
			tick()
		end
	end)
end

return HatchService
