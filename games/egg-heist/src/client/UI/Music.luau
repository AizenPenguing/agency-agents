-- Music: client background music. Plays Config.Music.Playlist shuffled and looped, crossfading
-- (~1.5 s) between two Sounds in SoundService. During the Invasion phase it switches to
-- Config.Music.InvasionTrack when one is set. Does nothing at all when no music is configured.
-- Mute preference: LocalPlayer attribute "MusicMuted" (lives for the session, survives respawns).

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)
local Store = require(script.Parent.Store)
local Signal = require(script.Parent.Signal)

local Music = {}
Music.mutedChanged = Signal.new() -- (muted)

local FADE = 1.5
local LOAD_TIMEOUT = 8
local MUTE_ATTR = "MusicMuted"

local player = Players.LocalPlayer
local started = false
local sounds = {} -- two Sound objects; `active` indexes the audible one
local active = 1
local order = {} -- shuffled playlist indices
local orderPos = 0
local lastIndex = nil
local mode = "playlist" -- "playlist" | "invasion"
local token = 0 -- bumps on every track change; stale watchers exit
local failures = 0

local function cfg()
	return Config.Music or {}
end

local function playlist(): { any }
	local p = cfg().Playlist
	return type(p) == "table" and p or {}
end

local function invasionTrack(): any
	local t = cfg().InvasionTrack
	if type(t) == "table" and tonumber(t.id) and tonumber(t.id) ~= 0 then
		return t
	end
	return nil
end

function Music.hasMusic(): boolean
	return #playlist() > 0 or invasionTrack() ~= nil
end

function Music.isMuted(): boolean
	return player:GetAttribute(MUTE_ATTR) == true
end

local function targetVolume(): number
	if Music.isMuted() then
		return 0
	end
	return tonumber(cfg().Volume) or 0.3
end

local function shuffle()
	local n = #playlist()
	order = {}
	for i = 1, n do
		order[i] = i
	end
	for i = n, 2, -1 do
		local j = math.random(1, i)
		order[i], order[j] = order[j], order[i]
	end
	-- don't repeat the track that just played across a reshuffle
	if n > 1 and order[1] == lastIndex then
		order[1], order[n] = order[n], order[1]
	end
	orderPos = 0
end

local function nextTrack(): any
	local list = playlist()
	if #list == 0 then
		return nil
	end
	orderPos += 1
	if orderPos > #order then
		shuffle()
		orderPos = 1
	end
	lastIndex = order[orderPos]
	return list[lastIndex]
end

local playNext -- forward

-- Crossfade from the active Sound to `track` on the other Sound.
local function crossfadeTo(track: any, looped: boolean)
	token += 1
	local my = token
	local old = sounds[active]
	active = 3 - active
	local new = sounds[active]

	Theme.tween(old, FADE, { Volume = 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	task.delay(FADE + 0.05, function()
		if sounds[active] ~= old then -- not re-activated by a quick back-and-forth
			old:Stop()
		end
	end)

	new:Stop()
	new.SoundId = "rbxassetid://" .. tostring(math.floor(tonumber(track.id) or 0))
	new.Looped = looped
	new.Volume = 0
	new.TimePosition = 0
	new:Play()
	Theme.tween(new, FADE, { Volume = targetVolume() }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

	task.spawn(function()
		-- wait for load (TimeLength stays 0 until it does)
		local t0 = os.clock()
		while token == my and not new.IsLoaded and os.clock() - t0 < LOAD_TIMEOUT do
			task.wait(0.25)
		end
		if token ~= my then
			return
		end
		if not new.IsLoaded or new.TimeLength <= 0 then
			failures += 1
			warn(string.format("[Music] could not load '%s' (%s)", tostring(track.name), new.SoundId))
			if mode == "playlist" and failures < math.max(1, #playlist()) then
				playNext()
			end
			return
		end
		failures = 0
		if looped then
			return -- invasion track loops until the phase ends
		end
		-- start the next crossfade FADE seconds before the end
		while token == my do
			local len = new.TimeLength
			if len > 0 and new.TimePosition >= len - FADE then
				break
			end
			if not new.IsPlaying and new.TimePosition <= 0 then
				break -- ended early / stopped by the engine
			end
			task.wait(0.25)
		end
		if token == my and mode == "playlist" then
			playNext()
		end
	end)
end

playNext = function()
	local track = nextTrack()
	if track and tonumber(track.id) then
		crossfadeTo(track, false)
	end
end

local function onPhase(phase: string?)
	local inv = invasionTrack()
	if phase == "Invasion" and inv then
		if mode ~= "invasion" then
			mode = "invasion"
			crossfadeTo(inv, true)
		end
	elseif mode == "invasion" then
		mode = "playlist"
		if #playlist() > 0 then
			playNext()
		else
			token += 1
			Theme.tween(sounds[active], FADE, { Volume = 0 })
		end
	end
end

function Music.setMuted(muted: boolean)
	player:SetAttribute(MUTE_ATTR, muted)
end

function Music.toggleMuted()
	Music.setMuted(not Music.isMuted())
end

function Music.init()
	if started then
		return
	end
	started = true
	player:GetAttributeChangedSignal(MUTE_ATTR):Connect(function()
		local muted = Music.isMuted()
		if sounds[active] then
			Theme.tween(sounds[active], 0.4, { Volume = targetVolume() })
		end
		Music.mutedChanged:Fire(muted)
	end)
	if not Music.hasMusic() then
		return -- nothing configured: no Sounds, no loops
	end
	for i = 1, 2 do
		local existing = SoundService:FindFirstChild("EggHeist_Music" .. i)
		if existing then
			existing:Destroy()
		end
		sounds[i] = Theme.create("Sound", {
			Name = "EggHeist_Music" .. i,
			Volume = 0,
			Looped = false,
			Parent = SoundService,
		})
	end
	Store.cycleChanged:Connect(function(phase)
		onPhase(phase)
	end)
	if Store.cycle.phase == "Invasion" and invasionTrack() then
		onPhase("Invasion")
	elseif #playlist() > 0 then
		shuffle()
		playNext()
	end
end

return Music
