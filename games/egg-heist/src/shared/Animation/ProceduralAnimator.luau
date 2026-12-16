-- ProceduralAnimator
-- Client-side, attribute-driven procedural animation for every model tagged "Animated".
-- No animation assets: we write Motor6D.Transform every frame, plus local-only offsets for eggs.
--
-- WHERE WE WRITE: RunService.PreSimulation (the modern Stepped). The Animator (if a Humanoid has one)
-- writes Motor6D.Transform *before* PreSimulation, and physics/joint solving reads Transform *after*
-- it, so values written here win and are what gets rendered. RenderStepped would be overwritten by
-- the next Animator step and would lag one physics step behind the HumanoidRootPart.
--
-- EGGS (no Motor6Ds): see `updateEgg` – anchored eggs are moved locally with Model:PivotTo from a
-- captured base pivot; we detect server moves by comparing the current pivot with the pivot we
-- last wrote, and re-capture. Carried (welded, unanchored) eggs animate through the external
-- Motor6D.Transform / Weld.C0 that holds them, never by moving the assembly.
--
-- Public API: ProceduralAnimator.start() (idempotent).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ProceduralAnimator = {}

----------------------------------------------------------------------
-- Tuning
----------------------------------------------------------------------
local TAG = "Animated"
local CULL_DISTANCE = 250 -- beyond this from the camera: not updated at all
local LOD_DISTANCE = 120 -- beyond this: updated every LOD_EVERY frames (staggered)
local LOD_EVERY = 3
local BLEND_TIME = 0.2 -- default cross-fade between states (seconds)
local BLEND_IN = { Attack = 0.06, Hurt = 0.04, Wake = 0.08, Dead = 0.12 } -- snappier for one-shots
local DURATION = { Attack = 0.6, Hurt = 0.35, Wake = 1.0 } -- one-shot lengths
local DRAGON_ATTACK_DURATION = 0.9 -- breath lasts a bit longer
local MOVE_EPSILON = 0.8 -- studs/s below which a model counts as standing still
local RUN_SPEED = 15 -- horizontal speed above which Walk visuals become Run
local NOMINAL_SPEED = { Walk = 8, Run = 18 } -- cycle speed when attribute says move but velocity is 0
local STRIDE = { Walk = 2.3, Run = 3.2 } -- stride length per gait cycle, in "leg lengths"
local MAX_CYCLES_PER_SECOND = 4
local LOOK_DISTANCE = 45 -- idle creatures turn their head toward a nearby camera
local DEAD_FADE_DELAY, DEAD_FADE_TIME = 0.55, 0.7

local STATES = { "Sleep", "Idle", "Walk", "Run", "Attack", "Hurt", "Dead", "Wake" }
local ONE_SHOT = { Attack = true, Hurt = true, Wake = true }

local IDENTITY = CFrame.identity
local SQUASH_ONE = CFrame.new(1, 1, 1) -- "_Squash" channel: scale stored in the position
local A = CFrame.Angles
local V = CFrame.new
local sin, cos, abs, max, min, pi = math.sin, math.cos, math.abs, math.max, math.min, math.pi

local Config = require(script.Parent.Parent:WaitForChild("Config")) -- ReplicatedStorage.Shared.Config

----------------------------------------------------------------------
-- Math helpers
----------------------------------------------------------------------
local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

local function smooth(x: number): number
	x = clamp01(x)
	return x * x * (3 - 2 * x)
end

local function bell(x: number): number
	return sin(pi * clamp01(x))
end

local function cfNear(a: CFrame, b: CFrame): boolean
	if (a.Position - b.Position).Magnitude > 1e-3 then
		return false
	end
	return a.LookVector:Dot(b.LookVector) > 0.99999 and a.UpVector:Dot(b.UpVector) > 0.99999
end

local function mul(a: CFrame?, b: CFrame?): CFrame
	return (a or IDENTITY) * (b or IDENTITY)
end

local function defaultFor(key: string): CFrame
	return if key == "_Squash" then SQUASH_ONE else IDENTITY
end

----------------------------------------------------------------------
-- Rig pose functions
-- Signature: (state, pose, rec, stateTime). Write CFrames into `pose` keyed by joint name.
--   Rotations are about the joint pivot (Motor6D C0 position) in the PARENT's axes
--   (+X right, +Y up, -Z forward). Conventions used below:
--   A(+x) swings hanging limbs forward / tilts heads & jaws up; A(0,0,+z) moves right-side limbs
--   outward/up (left side: negative). "_Root" = whole-body offset in HumanoidRootPart space.
--   "_Squash" = CFrame.new(sx, sy, sz) for Blob SpecialMesh scaling.
-- Missing joints are simply ignored when applying, so every rig tolerates missing parts.
----------------------------------------------------------------------
local Rigs = {}

function Rigs.Biped(st, p, r, stT)
	local t, s = r.t, r.s
	if st == "Walk" or st == "Run" then
		local run = st == "Run"
		local a = r.phase
		local sw = sin(a) * (if run then 0.95 else 0.6)
		local bounce = abs(cos(a))
		p._Root = V(0, bounce * (if run then 0.35 else 0.18) * s, 0)
			* A(if run then -0.18 else -0.04, sin(a) * 0.08, sin(a) * (if run then 0.04 else 0.08))
		p.Body = A(0, -sin(a) * 0.12, 0)
		p.LegL = A(sw, 0, 0)
		p.LegR = A(-sw, 0, 0)
		p.ArmL = A(-sw * 0.9, 0, -0.12)
		p.ArmR = A(sw * 0.9, 0, 0.12)
		p.Head = A((if run then 0.14 else 0.04) - bounce * 0.06, -sin(a) * 0.1, 0)
		p.Jaw = if run then A(-0.15, 0, 0) else nil
		p.Tail = A(0.2, sin(a) * 0.4, 0)
	elseif st == "Attack" then
		-- Overhead smash: wind up (arms overhead, lean back) -> SLAM -> recover
		local u = clamp01(stT / DURATION.Attack)
		local raise, slam
		if u < 0.4 then
			raise, slam = smooth(u / 0.4), 0
		elseif u < 0.55 then
			raise, slam = 1, smooth((u - 0.4) / 0.15)
		else
			local k = 1 - smooth((u - 0.55) / 0.45)
			raise, slam = k, k
		end
		local arm = raise * 2.9 - slam * 2.2
		local lean = raise * 0.25 - slam * 0.6
		p._Root = V(0, -slam * 0.3 * s, -slam * 0.3 * s) * A(lean, 0, 0)
		p.ArmL = A(arm, 0, 0.25 * raise)
		p.ArmR = A(arm, 0, -0.25 * raise)
		p.LegL = A(-slam * 0.35, 0, -0.12 * raise)
		p.LegR = A(slam * 0.35, 0, 0.12 * raise)
		p.Head = A(raise * 0.25 - slam * 0.35, 0, 0)
		p.Jaw = A(-0.5 * slam, 0, 0)
	elseif st == "Sleep" then
		-- Slumped sit: hips on the ground, legs out, chin on chest, slow breathing
		local br = sin(t * 1.3)
		p._Root = V(0, -r.hip * 0.9 + br * 0.05 * s, 0) * A(-0.28 + br * 0.03, 0, 0.05)
		p.LegL = A(1.45, 0, -0.12)
		p.LegR = A(1.4, 0, 0.12)
		p.ArmL = A(0.45, 0, -0.3)
		p.ArmR = A(0.4, 0, 0.25)
		p.Head = A(-0.55 + br * 0.05, 0.15, 0.2)
		p.Tail = A(0, 0.8, 0)
	else -- Idle
		local br = sin(t * 2.2)
		p._Root = V(0, br * 0.04 * s, 0)
		p.Body = A(br * 0.02, 0, 0)
		p.Head = A(-br * 0.03 + sin(t * 0.7) * 0.05, r.lookYaw, sin(t * 0.9) * 0.06)
		p.ArmL = A(sin(t * 1.1) * 0.05, 0, -0.08 - br * 0.03)
		p.ArmR = A(-sin(t * 1.1) * 0.05, 0, 0.08 + br * 0.03)
		p.Tail = A(0.1, sin(t * 1.5) * 0.3, 0)
	end
end

function Rigs.Quadruped(st, p, r, stT)
	local t, s = r.t, r.s
	if st == "Walk" or st == "Run" then
		-- Trot: diagonal pairs (FL+BR, FR+BL) move together
		local run = st == "Run"
		local a = r.phase
		local d = sin(a) * (if run then 0.75 else 0.45)
		local bounce = abs(cos(a))
		p._Root = V(0, bounce * (if run then 0.3 else 0.12) * s, 0)
			* A(if run then sin(a * 2) * 0.08 else 0, 0, sin(a) * 0.04)
		p.LegFL = A(d, 0, 0)
		p.LegBR = A(d, 0, 0)
		p.LegFR = A(-d, 0, 0)
		p.LegBL = A(-d, 0, 0)
		p.Head = A(sin(a * 2) * (if run then 0.12 else 0.06) - (if run then 0.1 else 0), 0, 0)
		p.Jaw = if run then A(-0.25 - 0.1 * sin(a * 2), 0, 0) else nil -- panting
		p.Tail = A(if run then 0.35 else 0.1, sin(a) * 0.35, 0)
		p.Tail2 = A(if run then 0.1 else 0, sin(a - 0.9) * 0.5, 0)
		p.Shell = V(0, bounce * 0.05 * s, 0) * A(0, 0, sin(a) * 0.04)
	elseif st == "Attack" then
		-- Lunge bite: crouch back with jaw opening, lunge forward, SNAP shut
		local u = clamp01(stT / DURATION.Attack)
		local wind = if u < 0.35 then smooth(u / 0.35) else 1 - smooth((u - 0.35) / 0.15)
		local lunge = if u < 0.35 then 0 elseif u < 0.5 then smooth((u - 0.35) / 0.15) else 1 - smooth((u - 0.5) / 0.5)
		local jaw = if u < 0.45 then smooth(u / 0.35) else 1 - smooth((u - 0.45) / 0.08)
		p._Root = V(0, -wind * 0.1 * s, wind * 0.5 * s - lunge * 1.2 * s) * A(wind * 0.12 - lunge * 0.15, 0, 0)
		p.Head = A(wind * 0.35 - lunge * 0.3, 0, 0)
		p.Jaw = A(-jaw * 0.8, 0, 0)
		p.LegFL = A(-wind * 0.3 + lunge * 0.6, 0, 0)
		p.LegFR = A(-wind * 0.3 + lunge * 0.6, 0, 0)
		p.LegBL = A(wind * 0.2 - lunge * 0.5, 0, 0)
		p.LegBR = A(wind * 0.2 - lunge * 0.5, 0, 0)
		p.Tail = A(wind * 0.4, sin(u * 20) * 0.3 * lunge, 0)
		p.Tail2 = A(lunge * 0.3, 0, 0)
	elseif st == "Sleep" then
		-- Lying down, legs tucked, head on paws, tail curled, slow breathing
		local br = sin(t * 1.2)
		p._Root = V(0, -r.hip * 0.75 + br * 0.04 * s, 0) * A(br * 0.015, 0, 0)
		p.LegFL = A(1.4, 0, -0.1)
		p.LegFR = A(1.4, 0, 0.1)
		p.LegBL = A(-1.4, 0, -0.1)
		p.LegBR = A(-1.4, 0, 0.1)
		if r.joints.Shell then
			-- turtle: pull the head into the shell
			p.Head = V(0, -0.1 * s, 0.45 * s) * A(-0.2, 0, 0)
			p.Shell = V(0, br * 0.05 * s, 0)
		else
			p.Head = A(-0.4 + br * 0.03, 0.45, 0.25)
		end
		p.Tail = A(0, 0.9, 0)
		p.Tail2 = A(0, 1.1, 0)
	else -- Idle
		local br = sin(t * 2)
		p._Root = V(0, br * 0.04 * s, 0)
		p.Head = A(sin(t * 0.8) * 0.06 + br * 0.02, r.lookYaw, sin(t * 0.6) * 0.05)
		p.Jaw = A(-max(0, sin(t * 0.45)) ^ 12 * 0.5, 0, 0) -- occasional yawn
		p.Tail = A(0.1, sin(t * 2.5) * 0.35, 0)
		p.Tail2 = A(0, sin(t * 2.5 - 0.9) * 0.45, 0)
		p.Shell = V(0, br * 0.03 * s, 0)
	end
end

function Rigs.Dragon(st, p, r, stT)
	local t, s = r.t, r.s
	if st == "Attack" then
		-- Fire breath: rear up with wings high, then thrust head forward with jaw wide and shaking
		local u = clamp01(stT / DRAGON_ATTACK_DURATION)
		local wind = if u < 0.3 then smooth(u / 0.3) else 1 - smooth((u - 0.3) / 0.15)
		local breath = if u < 0.3 then 0 elseif u < 0.8 then smooth((u - 0.3) / 0.1) else 1 - smooth((u - 0.8) / 0.2)
		p._Root = V(0, wind * 0.2 * s, wind * 0.4 * s - breath * 0.3 * s) * A(wind * 0.2 - breath * 0.1, 0, 0)
		p.Head = A(wind * 0.5 - breath * 0.25 + sin(t * 40) * 0.03 * breath, sin(t * 3) * 0.15 * breath, 0)
		p.Jaw = A(-(wind * 0.3 + breath * 0.9), 0, 0)
		local f = wind * 1.0 + breath * (0.3 + sin(t * 12) * 0.4)
		p.WingR = A(0, 0, f)
		p.WingL = A(0, 0, -f)
		p.LegFL = A(wind * 0.5, 0, 0)
		p.LegFR = A(wind * 0.5, 0, 0)
		p.Tail = A(-wind * 0.3, sin(t * 6) * 0.2 * breath, 0)
		p.Tail2 = A(0, -sin(t * 6 - 0.8) * 0.3 * breath, 0)
		return
	end
	Rigs.Quadruped(st, p, r, stT)
	if st == "Sleep" then
		-- wings folded down & back, head tucked
		local br = sin(t * 1.2)
		p.WingR = A(0, -0.6, -0.45 + br * 0.03)
		p.WingL = A(0, 0.6, 0.45 - br * 0.03)
		p.Head = A(-0.5 + br * 0.03, 0.5, 0.2)
	elseif st == "Run" then
		local f = 0.2 + sin(t * 16) * 0.9
		p.WingR = A(0, 0, f)
		p.WingL = A(0, 0, -f)
		p._Root = mul(p._Root, V(0, (0.2 + sin(t * 16 + 1) * 0.12) * s, 0))
	elseif st == "Walk" then
		local f = 0.25 + sin(r.phase) * 0.2
		p.WingR = A(0, -0.2, f)
		p.WingL = A(0, 0.2, -f)
		p.Head = mul(p.Head, A(0, sin(r.phase * 0.5) * 0.15, 0))
		p.Tail = A(0.05, -sin(r.phase) * 0.3, 0)
		p.Tail2 = A(0, sin(r.phase - 0.8) * 0.45, 0) -- opposite bend: S-curve
	else -- Idle: slow "glide" wing breathing + neck/tail S-curves
		local f = 0.35 + sin(t * 1.6) * 0.3
		p.WingR = A(0, -0.1, f)
		p.WingL = A(0, 0.1, -f)
		p.Head = mul(p.Head, A(0, sin(t * 0.9) * 0.15, 0))
		p.Tail = A(0.05, sin(t * 1.1) * 0.3, 0)
		p.Tail2 = A(0, -sin(t * 1.1 - 0.6) * 0.4, 0)
	end
end

function Rigs.Flyer(st, p, r, stT)
	local t, s = r.t, r.s
	if st == "Attack" then
		-- Swoop dive with wings tucked back and mouth open
		local u = clamp01(stT / DURATION.Attack)
		local dive = bell(u)
		local f = 0.9 - dive * 1.4
		p._Root = V(0, -dive * 1.0 * s, -dive * 1.2 * s) * A(-dive * 0.6, 0, 0)
		p.WingR = A(0, -dive * 0.6, f)
		p.WingL = A(0, dive * 0.6, -f)
		p.Jaw = A(-dive * 0.7, 0, 0)
		p.Head = A(dive * 0.3, 0, 0)
		p.LegL = A(-dive * 0.8, 0, 0)
		p.LegR = A(-dive * 0.8, 0, 0)
	elseif st == "Sleep" then
		local br = sin(t * 1.4)
		p._Root = V(0, -r.hip * 0.5 + br * 0.05 * s, 0)
		p.WingR = A(0, -0.5, -0.9)
		p.WingL = A(0, 0.5, 0.9)
		p.Head = A(-0.45 + br * 0.04, 0, 0.15)
	else
		local moving = st ~= "Idle"
		local hz = if st == "Run" then 18 elseif moving then 14 else 11
		local f = sin(t * hz) * 0.9 + 0.1
		p._Root = V(0, (sin(t * 3) * 0.35 + sin(t * hz) * 0.06) * s, 0)
			* A(if moving then -0.25 else 0, 0, sin(t * 1.7) * 0.06)
		p.WingR = A(0, 0, f)
		p.WingL = A(0, 0, -f)
		p.Head = A(sin(t * 2) * 0.08, r.lookYaw, 0)
		p.LegL = A(sin(t * 3 + 1) * 0.15 + (if moving then -0.4 else 0), 0, 0)
		p.LegR = A(sin(t * 3 + 1.4) * 0.15 + (if moving then -0.4 else 0), 0, 0)
		p.Tail = A(0, sin(t * 4) * 0.3, 0)
	end
end

function Rigs.Blob(st, p, r, stT)
	local t, s = r.t, r.s
	local sy, sxz = 1, 1
	local tilt = IDENTITY
	if st == "Walk" or st == "Run" then
		-- Hop per gait cycle: stretch in the air, squash on landing
		local run = st == "Run"
		local h = abs(sin(r.phase))
		sy = 1 + 0.28 * (h - 0.3)
		p._Root = V(0, h * (if run then 1.2 else 0.7) * s, 0) * A(-0.12 * h, 0, 0)
		tilt = A((h - 0.5) * 0.15, 0, 0)
	elseif st == "Attack" then
		local u = clamp01(stT / DURATION.Attack)
		local up = if u < 0.35 then smooth(u / 0.35) else 1 - smooth((u - 0.35) / 0.12)
		local slam = if u < 0.45 then 0 else bell((u - 0.45) / 0.55)
		sy = 1 + 0.4 * up - 0.4 * slam
		p._Root = V(0, up * 0.8 * s, -slam * 0.8 * s)
		tilt = A(-slam * 0.25, 0, 0)
	elseif st == "Sleep" then
		sy = 0.78 + sin(t * 1.2) * 0.04
		sxz = 1.15
		p._Root = V(0, -0.1 * s, 0)
	else -- Idle jiggle
		local k = sin(t * 3)
		sy = 1 + k * 0.06
		tilt = A(sin(t * 1.3) * 0.05, 0, sin(t * 1.7) * 0.06)
	end
	if st ~= "Sleep" then
		sxz = 1 / math.sqrt(max(sy, 0.2)) -- preserve volume
	end
	p._Squash = V(sxz, sy, sxz)
	-- keep the bottom planted while the mesh scales around its center (and fake it without a mesh)
	local lift = (sy - 1) * r.bodyH * 0.5
	p.Body = V(0, lift, 0) * tilt * (if r.mesh then IDENTITY else A((1 - sy) * 0.4, 0, 0))
	p.Head = V(0, lift * 2, 0) * A(0, r.lookYaw, 0)
end

function Rigs.Serpent(st, p, r, stT)
	local t, s = r.t, r.s
	if st == "Attack" then
		-- Strike: rear back, lunge with jaw open
		local u = clamp01(stT / DURATION.Attack)
		local wind = if u < 0.35 then smooth(u / 0.35) else 1 - smooth((u - 0.35) / 0.12)
		local lunge = if u < 0.35 then 0 else bell((u - 0.35) / 0.65)
		p._Root = V(0, wind * 0.3 * s, wind * 0.4 * s - lunge * 1.4 * s)
		p.Body = A(wind * 0.25 - lunge * 0.2, 0, 0)
		p.Head = A(wind * 0.6 - lunge * 0.4, 0, 0)
		p.Jaw = A(-(wind * 0.4 + lunge * 0.6), 0, 0)
		p.Tail = A(0, sin(u * 18) * 0.3, 0)
		p.Tail2 = A(0, sin(u * 18 - 1) * 0.4, 0)
	elseif st == "Sleep" then
		-- coiled up
		local br = sin(t * 1.1)
		p._Root = V(0, -r.hip * 0.5 + br * 0.03 * s, 0)
		p.Body = A(0, 0.5, 0)
		p.Tail = A(0, 1.2 + br * 0.03, 0)
		p.Tail2 = A(0, 1.5, 0)
		p.Head = A(-0.35 + br * 0.03, -0.6, 0.15)
	else
		local moving = st ~= "Idle"
		local a = if moving then r.phase else t * 1.6
		local amp = if st == "Run" then 0.45 elseif moving then 0.35 else 0.18
		p._Root = A(0, 0, sin(a) * 0.04)
		p.Body = A(0, sin(a) * amp * 0.6, 0)
		p.Tail = A(0, sin(a - 1.1) * amp, 0)
		p.Tail2 = A(0, sin(a - 2.2) * amp * 1.3, 0)
		p.Head = A(sin(t * 1.3) * 0.08 + (if moving then 0 else 0.1), -sin(a + 0.6) * amp * 0.6 + r.lookYaw, 0)
		p.Jaw = A(-max(0, sin(t * 0.9)) ^ 16 * 0.3, 0, 0)
	end
end

-- Generic layers shared by all rigs (built on top of the rig's own Idle / Sleep poses).
local function evalState(r, st: string, p, stT: number)
	local rig = Rigs[r.rig] or Rigs.Biped
	local s = r.s
	if st == "Hurt" then
		rig("Idle", p, r, stT)
		local u = clamp01(stT / DURATION.Hurt)
		local e = (1 - u) ^ 2
		p._Root = V(0, 0.1 * e * s, 0.7 * e * s) * A(0.3 * e, 0, sin(u * 45) * 0.12 * e) * (p._Root or IDENTITY)
		p.Head = A(0.45 * e, sin(u * 60) * 0.2 * e, 0) * (p.Head or IDENTITY)
		p.Jaw = A(-0.45 * e, 0, 0)
		p.ArmL = A(0.5 * e, 0, -1.0 * e) * (p.ArmL or IDENTITY)
		p.ArmR = A(0.5 * e, 0, 1.0 * e) * (p.ArmR or IDENTITY)
		p.WingL = A(0, 0, -0.8 * e) * (p.WingL or IDENTITY)
		p.WingR = A(0, 0, 0.8 * e) * (p.WingR or IDENTITY)
		p._Squash = V(1 + 0.15 * e, 1 - 0.2 * e, 1 + 0.15 * e)
	elseif st == "Wake" then
		rig("Idle", p, r, stT)
		local u = clamp01(stT / DURATION.Wake)
		local hop = sin(pi * clamp01(u / 0.4))
		local shake = if u > 0.35 then sin(u * 55) * (1 - u) * 0.25 else 0
		local k = bell(u)
		p._Root = V(0, hop * 1.2 * s, 0) * A(0, shake, 0) * (p._Root or IDENTITY)
		p.Head = A(0.35 * k, 0, shake * 0.6) * (p.Head or IDENTITY)
		p.ArmL = A(0.3 * k, 0, -2.3 * k)
		p.ArmR = A(0.3 * k, 0, 2.3 * k)
		p.WingL = A(0, 0, -1.1 * k)
		p.WingR = A(0, 0, 1.1 * k)
		p.Jaw = A(-0.6 * k, 0, 0)
		p.Tail = A(0.6 * k, 0, 0) * (p.Tail or IDENTITY)
		p._Squash = V(1 - 0.1 * hop, 1 + 0.2 * hop, 1 - 0.1 * hop)
	elseif st == "Dead" then
		rig("Sleep", p, r, stT)
		-- tip over sideways around the ground edge, with a little settle bounce
		local u = clamp01(stT / 0.5)
		local angle = u * u * (pi / 2) - bell((stT - 0.5) / 0.25) * 0.12
		local pivot = V(r.halfW, -r.g, 0)
		p._Root = pivot * A(0, 0, -angle) * pivot:Inverse()
	else
		rig(st, p, r, stT)
	end
end

----------------------------------------------------------------------
-- Model records
----------------------------------------------------------------------
type Rec = { [string]: any }

local records: { [Model]: Rec } = {}
local started = false
local frameCount = 0
local slotCounter = 0
local meshBaseScale: { [Instance]: Vector3 } = setmetatable({}, { __mode = "k" }) :: any
local fxFolder: Folder? = nil

local function getFxFolder(): Folder
	if fxFolder == nil or fxFolder.Parent == nil then
		local f = Instance.new("Folder")
		f.Name = "AnimFX_Local"
		f.Parent = workspace
		fxFolder = f
	end
	return fxFolder :: Folder
end

local function rebuild(rec: Rec)
	rec.dirty = false
	local model: Model = rec.model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
		or model:FindFirstChild("HumanoidRootPart")
		or (if rec.isEgg then model:FindFirstChild("Shell", true) else nil)
	rec.root = if root and root:IsA("BasePart") then root else nil

	local joints, list, parts = {}, {}, {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			local c0 = d.C0
			local c0rot = c0.Rotation
			local j = {
				motor = d,
				name = d.Name,
				c0 = c0,
				c0Inv = c0:Inverse(),
				c0rot = c0rot,
				c0rotInv = c0rot:Inverse(),
				isRoot = d.Part0 ~= nil and d.Part0 == rec.root,
				part = d.Part1,
			}
			joints[d.Name] = j
			table.insert(list, j)
		elseif d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	rec.joints, rec.jointList, rec.parts = joints, list, parts
	rec.fade = nil -- force the next setFade to reach newly streamed-in parts

	rec.hip = if humanoid then humanoid.HipHeight else 0
	local rootH = if rec.root then rec.root.Size.Y else 2
	rec.g = rootH * 0.5 + rec.hip -- root center height above the ground
	rec.halfW = if rec.root then rec.root.Size.X * 0.5 else 1
	rec.s = max(0.4, rec.g / 3) -- 1.0 for a player-sized model

	local head = model:FindFirstChild("Head", true)
	rec.head = if head and head:IsA("BasePart") then head else nil
	local body = model:FindFirstChild("Body", true)
	rec.bodyH = if body and body:IsA("BasePart") then body.Size.Y else 2
	rec.mesh = nil
	if rec.rig == "Blob" and body then
		local mesh = body:FindFirstChildOfClass("SpecialMesh")
		if mesh then
			if meshBaseScale[mesh] == nil then
				meshBaseScale[mesh] = mesh.Scale
			end
			rec.mesh = mesh
		end
	end
	if rec.zzz then
		rec.zzz.Adornee = rec.head or rec.root
	end
end

----------------------------------------------------------------------
-- Juice: Zzz, "!", hurt flash, sparkle bursts, fade
----------------------------------------------------------------------
local function makeLabel(text: string, color: Color3, stroke: Color3): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextScaled = true
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextColor3 = color
	lbl.TextStrokeColor3 = stroke
	lbl.TextStrokeTransparency = 0
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	return lbl
end

local function showZzz(rec: Rec)
	if rec.zzz then
		return
	end
	local adornee = rec.head or rec.root
	if not adornee then
		return
	end
	local s = rec.s or 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "AnimZzz"
	gui.Adornee = adornee
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(3 * s, 4 * s) -- scale = studs for BillboardGuis
	gui.StudsOffsetWorldSpace = Vector3.new(0, adornee.Size.Y * 0.5 + 1.5 * s, 0)
	local labels = {}
	for i, text in { "Z", "z", "z" } do
		local lbl = makeLabel(text, Color3.fromRGB(200, 230, 255), Color3.fromRGB(40, 60, 120))
		lbl.Size = UDim2.fromScale(0.3, 0.3)
		lbl.TextTransparency = 1
		lbl.TextStrokeTransparency = 1
		lbl.Parent = gui
		labels[i] = lbl
	end
	gui.Parent = rec.model
	rec.zzz, rec.zzzLabels = gui, labels
end

local function hideZzz(rec: Rec)
	if rec.zzz then
		rec.zzz:Destroy()
		rec.zzz, rec.zzzLabels = nil, nil
	end
end

local function updateZzz(rec: Rec)
	local t = rec.t
	for i, lbl in rec.zzzLabels do
		local u = (t * 0.45 + (i - 1) / 3) % 1
		local sz = 0.22 + u * 0.22
		lbl.Size = UDim2.fromScale(sz, sz)
		lbl.Position = UDim2.fromScale(0.3 + u * 0.35 + sin(u * 6.28 + i) * 0.08, 0.85 - u * 0.75)
		local tr = if u < 0.15 then 1 - u / 0.15 else ((u - 0.15) / 0.85) ^ 2
		lbl.TextTransparency = tr
		lbl.TextStrokeTransparency = tr
		lbl.Rotation = sin(t * 2 + i) * 15
	end
end

local function popAlert(rec: Rec)
	local adornee = rec.head or rec.root
	if not adornee then
		return
	end
	local s = rec.s or 1
	local gui = Instance.new("BillboardGui")
	gui.Name = "AnimAlert"
	gui.Adornee = adornee
	gui.AlwaysOnTop = false
	gui.MaxDistance = 160
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(2.5 * s, 2.5 * s)
	gui.StudsOffsetWorldSpace = Vector3.new(0, adornee.Size.Y * 0.5 + 1.6 * s, 0)
	local lbl = makeLabel("!", Color3.fromRGB(255, 220, 40), Color3.fromRGB(140, 30, 0))
	lbl.AnchorPoint = Vector2.new(0.5, 1)
	lbl.Position = UDim2.fromScale(0.5, 1)
	lbl.Size = UDim2.fromScale(0, 0)
	lbl.Rotation = -25
	lbl.Parent = gui
	gui.Parent = rec.model
	TweenService:Create(lbl, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromScale(1, 1),
	}):Play()
	TweenService:Create(lbl, TweenInfo.new(0.6, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out), {
		Rotation = 0,
	}):Play()
	task.delay(0.9, function()
		if lbl.Parent then
			TweenService:Create(lbl, TweenInfo.new(0.3), {
				TextTransparency = 1,
				TextStrokeTransparency = 1,
				Position = UDim2.fromScale(0.5, 0.6),
			}):Play()
		end
	end)
	Debris:AddItem(gui, 1.3)
end

local function flashHurt(rec: Rec)
	local hl = Instance.new("Highlight")
	hl.Name = "AnimHurtFlash"
	hl.Adornee = rec.model
	hl.FillColor = Color3.fromRGB(255, 40, 40)
	hl.FillTransparency = 0.25
	hl.OutlineColor = Color3.new(1, 1, 1)
	hl.OutlineTransparency = 0.6
	hl.DepthMode = Enum.HighlightDepthMode.Occluded
	hl.Parent = rec.model
	Debris:AddItem(hl, 0.15)
end

local function burst(position: Vector3, color: Color3, size: number, count: number)
	local part = Instance.new("Part")
	part.Name = "AnimBurst"
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = Vector3.one * size * 0.4
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position)
	local pe = Instance.new("ParticleEmitter")
	pe.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	pe.Rate = 0
	pe.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	pe.LightEmission = 1
	pe.Lifetime = NumberRange.new(0.5, 1)
	pe.Speed = NumberRange.new(6 * size / 3, 14 * size / 3)
	pe.SpreadAngle = Vector2.new(180, 180)
	pe.Drag = 3
	pe.Acceleration = Vector3.new(0, -10, 0)
	pe.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5 * size / 3),
		NumberSequenceKeypoint.new(1, 0),
	})
	pe.Parent = part
	part.Parent = getFxFolder()
	pe:Emit(count)
	TweenService:Create(part, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.one * size * 2.5,
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, 1.5)
end

local function setFade(rec: Rec, m: number)
	if rec.fade == m then
		return
	end
	rec.fade = m
	for _, part in rec.parts do
		part.LocalTransparencyModifier = m
	end
end

----------------------------------------------------------------------
-- Eggs
----------------------------------------------------------------------
local function rarityColor(model: Model): Color3
	local rarity = model:GetAttribute("Rarity")
	return (if type(rarity) == "string" then Config.RarityColors[rarity] else nil) or Color3.new(1, 1, 1)
end

local function findExternalJoint(rec: Rec): Instance?
	local shell = rec.root
	for _, j in shell:GetJoints() do
		if j:IsA("Motor6D") or j:IsA("Weld") then
			local other = if j.Part0 == shell then j.Part1 else j.Part0
			if other and not other:IsDescendantOf(rec.model) then
				return j
			end
		end
	end
	return nil
end

local function releaseExternalJoint(rec: Rec)
	local j = rec.extJoint
	if j and j.Parent then
		if j:IsA("Motor6D") then
			j.Transform = IDENTITY
		elseif rec.extBaseC0 then
			j.C0 = rec.extBaseC0
		end
	end
	rec.extJoint, rec.extBaseC0, rec.extLastC0 = nil, nil, nil
end

local function updateEgg(rec: Rec, now: number)
	local model: Model = rec.model
	local shell: BasePart = rec.root
	local t = rec.t
	local h = shell.Size.Y
	local hp = model:GetAttribute("HatchProgress")
	hp = if type(hp) == "number" then hp else 0
	local carried = model:GetAttribute("Carried") == true

	-- hatch moment: hop + sparkle burst (once per crossing)
	if hp >= 1 and rec.prevHatch < 1 then
		rec.hopStart = now
		burst(shell.Position, rarityColor(model), h, 45)
	end
	rec.prevHatch = hp

	local rot, y = IDENTITY, 0
	if carried then
		y = sin(t * 7) * 0.08 * h
		rot = A(sin(t * 3.5) * 0.15, 0, cos(t * 3.5) * 0.1)
	else
		-- gentle idle rock that grows into a frantic wobble as hatching nears
		local p2 = hp * hp
		local amp = 0.05 + 0.3 * p2
		local freq = 0.6 + 4.5 * hp
		local env = 0.55 + 0.45 * sin(t * (1.2 + hp * 3)) ^ 2 -- wobbles come in fits
		rot = A(sin(t * freq * 1.3 * 2 * pi) * amp * 0.4 * env, 0, sin(t * freq * 2 * pi) * amp * env)
		if hp > 0.85 then
			-- crack-shake: high-frequency jitter
			local k = clamp01((hp - 0.85) / 0.15) * 0.08
			rot = rot * A(math.noise(t * 30, 1.3) * k, math.noise(t * 30, 4.1) * k, math.noise(t * 30, 7.7) * k)
		end
	end
	if rec.hopStart then
		local hu = (now - rec.hopStart) / 0.55
		if hu < 1 then
			y += bell(hu) * h * 0.6
			rot = rot * A(0, hu * 2 * pi, 0) -- a little spin in the air
		else
			rec.hopStart = nil
		end
	end
	local offset = V(0, y, 0) * V(0, -h * 0.5, 0) * rot * V(0, h * 0.5, 0) -- rock around the egg's bottom

	if shell.Anchored then
		releaseExternalJoint(rec)
		-- Client-local PivotTo. If the server moved the egg, the replicated pivot no longer matches
		-- what we last wrote: adopt it as the new base.
		local cur = model:GetPivot()
		if rec.lastWritten == nil or not cfNear(cur, rec.lastWritten) then
			rec.basePivot = cur
			rec.pivotToShell = cur:ToObjectSpace(shell.CFrame)
		end
		local pts = rec.pivotToShell
		local target = rec.basePivot * pts * offset * pts:Inverse()
		model:PivotTo(target)
		rec.lastWritten = target
	else
		rec.lastWritten = nil
		-- Unanchored: only animate through a joint that attaches us to something else (carrier).
		if rec.extJoint == nil or rec.extJoint.Parent == nil then
			if now >= (rec.nextJointScan or 0) then
				rec.nextJointScan = now + 0.5
				releaseExternalJoint(rec)
				rec.extJoint = findExternalJoint(rec)
			end
		end
		local j = rec.extJoint
		if j then
			local shellIsPart1 = j.Part1 == shell
			if j:IsA("Motor6D") then
				j.Transform = if shellIsPart1 then j.C1:Inverse() * offset * j.C1 else j.C0:Inverse() * offset:Inverse() * j.C0
			else
				if rec.extLastC0 == nil or not cfNear(j.C0, rec.extLastC0) then
					rec.extBaseC0 = j.C0
				end
				local base = rec.extBaseC0
				local c0 = if shellIsPart1 then base * j.C1:Inverse() * offset * j.C1 else offset:Inverse() * base
				j.C0 = c0
				rec.extLastC0 = c0
			end
		end
	end
end

----------------------------------------------------------------------
-- Character update
----------------------------------------------------------------------
local function resolveVisual(rec: Rec, now: number, speed: number): string
	local shot = rec.oneShot
	if shot then
		local dur = if shot == "Attack" and rec.rig == "Dragon" then DRAGON_ATTACK_DURATION else DURATION[shot]
		if now - rec.oneShotStart < dur then
			return shot
		end
		rec.oneShot = nil
	end
	local attr = rec.attr
	if attr == "Sleep" or attr == "Dead" then
		return attr
	end
	if speed > MOVE_EPSILON then
		-- hysteresis around RUN_SPEED so we don't flicker between gaits
		local runAt = if rec.visual == "Run" then RUN_SPEED - 2 else RUN_SPEED
		return if attr == "Run" or speed > runAt then "Run" else "Walk"
	end
	if attr == "Walk" or attr == "Run" then
		return attr -- server says move but we're stationary (anchored preview): play at nominal speed
	end
	return "Idle"
end

local function applyPose(rec: Rec, pose)
	local rootOff = pose._Root
	if rootOff and rootOff == IDENTITY then
		rootOff = nil
	end
	for _, j in rec.jointList do
		local p = pose[j.name]
		local tr = if p then j.c0rotInv * p * j.c0rot else IDENTITY
		if rootOff and j.isRoot then
			tr = j.c0Inv * rootOff * j.c0 * tr
		end
		j.motor.Transform = tr
	end
	local mesh = rec.mesh
	if mesh and mesh.Parent then
		local sq = (pose._Squash or SQUASH_ONE).Position
		local base = meshBaseScale[mesh] or Vector3.one
		mesh.Scale = Vector3.new(base.X * sq.X, base.Y * sq.Y, base.Z * sq.Z)
	end
end

local function updateCharacter(rec: Rec, dt: number, now: number, camPos: Vector3)
	local root: BasePart = rec.root
	local v = root.AssemblyLinearVelocity
	local speed = math.sqrt(v.X * v.X + v.Z * v.Z)

	local target = resolveVisual(rec, now, speed)
	if target ~= rec.visual then
		rec.visual = target
		if not ONE_SHOT[target] then
			rec.stateStart[target] = now
		end
	end

	-- gait phase: feet roughly match ground speed
	if target == "Walk" or target == "Run" then
		local eff = if speed > MOVE_EPSILON then speed else NOMINAL_SPEED[target]
		local rate = min(MAX_CYCLES_PER_SECOND, eff / (max(rec.g, 0.5) * STRIDE[target]))
		rec.phase = (rec.phase + dt * rate * 2 * pi) % (2 * pi)
	end

	-- head look toward a nearby camera while idle
	local lookTarget = 0
	if target == "Idle" then
		local rel = root.CFrame:PointToObjectSpace(camPos)
		if rel.Magnitude < LOOK_DISTANCE then
			lookTarget = math.clamp(math.atan2(-rel.X, -rel.Z), -0.7, 0.7)
		end
	end
	rec.lookYaw += (lookTarget - rec.lookYaw) * min(1, dt * 4)

	-- cross-fade weights
	local weights = rec.weights
	local stepW = dt / (BLEND_IN[target] or BLEND_TIME)
	for _, st in STATES do
		local w = weights[st]
		weights[st] = if st == target then min(1, w + stepW) else max(0, w - stepW)
	end

	-- evaluate active states and blend (progressive normalized lerp, reusing tables)
	local acc = rec.acc
	table.clear(acc)
	local total = 0
	for _, st in STATES do
		local w = weights[st]
		if w > 0.001 then
			local pose = rec.poses[st]
			table.clear(pose)
			local stT = now - (if ONE_SHOT[st] then (rec.shotStart[st] or now) else (rec.stateStart[st] or now))
			if st == "Dead" then
				stT = now - (rec.deadStart or now)
			end
			evalState(rec, st, pose, stT)
			total += w
			if total == w then
				for k, cf in pose do
					acc[k] = cf
				end
			else
				local f = w / total
				for k, cf in pose do
					acc[k] = (acc[k] or defaultFor(k)):Lerp(cf, f)
				end
				for k, cf in acc do
					if pose[k] == nil then
						acc[k] = cf:Lerp(defaultFor(k), f)
					end
				end
			end
		end
	end
	applyPose(rec, acc)

	-- fade out the dead, with a little poof
	if rec.attr == "Dead" and rec.deadStart then
		local m = clamp01((now - rec.deadStart - DEAD_FADE_DELAY) / DEAD_FADE_TIME)
		setFade(rec, m)
		if m >= 1 and not rec.poofed then
			rec.poofed = true
			burst(root.Position, Color3.fromRGB(230, 230, 240), max(2, rec.g), 25)
		end
	end
end

----------------------------------------------------------------------
-- Attribute reactions
----------------------------------------------------------------------
local function startOneShot(rec: Rec, name: string, now: number)
	rec.oneShot = name
	rec.oneShotStart = now
	rec.shotStart[name] = now
	if rec.weights[name] and rec.weights[name] > 0.5 then
		rec.weights[name] = 0.5 -- retrigger: quick re-blend rather than a hard pop
	end
end

local function onAnimState(rec: Rec)
	local new = rec.model:GetAttribute("AnimState")
	new = if type(new) == "string" then new else "Idle"
	local old = rec.attr
	if new == old then
		return
	end
	rec.attr = new
	if rec.isEgg then
		return
	end
	local now = os.clock()
	if new == "Wake" or (old == "Sleep" and new ~= "Dead") then
		-- Sleep -> anything (even without an explicit Wake) gets the surprised hop and "!"
		startOneShot(rec, "Wake", now)
		popAlert(rec)
	elseif new == "Attack" or new == "Hurt" then
		startOneShot(rec, new, now)
		if new == "Hurt" then
			flashHurt(rec)
		end
	end
	if new == "Sleep" then
		showZzz(rec)
	else
		hideZzz(rec)
	end
	if new == "Dead" then
		rec.deadStart = now
		rec.poofed = false
		rec.oneShot = nil
	elseif old == "Dead" then
		rec.deadStart = nil
		setFade(rec, 0)
	end
end

local function register(model: Instance)
	if not model:IsA("Model") or records[model] then
		return
	end
	slotCounter += 1
	local rig = model:GetAttribute("Rig")
	local kind = model:GetAttribute("Kind")
	local isEgg = rig == "Egg" or kind == "Egg"
	local hp = model:GetAttribute("HatchProgress")
	local rec: Rec = {
		model = model,
		rig = if type(rig) == "string" then rig else (if isEgg then "Egg" else "Biped"),
		isEgg = isEgg,
		dirty = true,
		inWorld = model:IsDescendantOf(workspace),
		slot = slotCounter % LOD_EVERY,
		accum = 0,
		t = math.random() * 100, -- desync identical models
		phase = math.random() * 2 * pi,
		lookYaw = 0,
		weights = {},
		poses = {},
		acc = {},
		stateStart = {},
		shotStart = {},
		visual = nil,
		attr = nil,
		prevHatch = if type(hp) == "number" then hp else 0,
		fade = 0,
		conns = {},
	}
	for _, st in STATES do
		rec.weights[st] = 0
		rec.poses[st] = {}
	end
	records[model] = rec
	rebuild(rec)

	local function markDirty(d: Instance)
		if d:IsA("Motor6D") or d:IsA("BasePart") or d:IsA("SpecialMesh") then
			rec.dirty = true
		end
	end
	table.insert(rec.conns, model.DescendantAdded:Connect(markDirty))
	table.insert(rec.conns, model.DescendantRemoving:Connect(markDirty))
	table.insert(rec.conns, model.AncestryChanged:Connect(function()
		rec.inWorld = model:IsDescendantOf(workspace)
	end))
	table.insert(rec.conns, model:GetAttributeChangedSignal("AnimState"):Connect(function()
		onAnimState(rec)
	end))
	table.insert(rec.conns, model:GetAttributeChangedSignal("Rig"):Connect(function()
		local r = model:GetAttribute("Rig")
		if type(r) == "string" then
			rec.rig = r
			rec.dirty = true
		end
	end))

	-- initial state: snap straight into it (no blend, no one-shot replay for late joiners)
	local initial = model:GetAttribute("AnimState")
	rec.attr = if type(initial) == "string" then initial else "Idle"
	if not isEgg then
		local start = if ONE_SHOT[rec.attr] then "Idle" else rec.attr
		rec.weights[start] = 1
		rec.visual = start
		rec.stateStart[start] = os.clock()
		if rec.attr == "Sleep" then
			showZzz(rec)
		elseif rec.attr == "Dead" then
			rec.deadStart = os.clock()
		end
	end
end

local function unregister(model: Instance)
	local rec = records[model :: Model]
	if not rec then
		return
	end
	records[model :: Model] = nil
	for _, c in rec.conns do
		c:Disconnect()
	end
	hideZzz(rec)
	if rec.isEgg then
		releaseExternalJoint(rec)
		-- tag removed but model still around: put it back where the server had it
		local shell = rec.root
		if rec.basePivot and shell and shell.Parent and shell.Anchored and rec.lastWritten then
			(model :: Model):PivotTo(rec.basePivot)
		end
	else
		setFade(rec, 0)
	end
end

----------------------------------------------------------------------
-- Main loop (single connection for every model)
----------------------------------------------------------------------
local function step(dt: number)
	frameCount += 1
	local now = os.clock()
	local cam = workspace.CurrentCamera
	local camPos = if cam then cam.CFrame.Position else Vector3.zero
	for _, rec in records do
		if rec.inWorld then
			if rec.dirty then
				rebuild(rec)
			end
			local root = rec.root
			if root and root.Parent then
				rec.accum += dt
				local dist = (root.Position - camPos).Magnitude
				local due = dist <= LOD_DISTANCE
					or (dist <= CULL_DISTANCE and (frameCount + rec.slot) % LOD_EVERY == 0)
				if due then
					local d = min(rec.accum, 0.25)
					rec.accum = 0
					rec.t += d
					if rec.isEgg then
						updateEgg(rec, now)
					else
						updateCharacter(rec, d, now, camPos)
						if rec.zzzLabels then
							updateZzz(rec)
						end
					end
				end
			elseif root and root.Parent == nil then
				rec.dirty = true -- streamed out / replaced; look again next frame
			end
		end
	end
end

function ProceduralAnimator.start()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(TAG):Connect(register)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(unregister)
	for _, inst in CollectionService:GetTagged(TAG) do
		register(inst)
	end
	RunService.PreSimulation:Connect(step)
end

-- Exposed for tuning/tests.
ProceduralAnimator.Rigs = Rigs

return ProceduralAnimator
