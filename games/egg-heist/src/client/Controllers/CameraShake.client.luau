--!strict
-- CameraShake: on Flung, shake the camera (Humanoid.CameraOffset jitter) and punch the FOV.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local SHAKE_SECONDS = 0.6
local SHAKE_MAGNITUDE = 1.1
local FOV_PUNCH = 14
local BIND_NAME = "EggHeistCameraShake"

local player = Players.LocalPlayer
local shakeUntil = 0
local shaking = false
local baseFov: number? = nil
local fovTween: Tween? = nil

local function getHumanoid(): Humanoid?
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid") or nil
end

local function stopShake()
	shaking = false
	RunService:UnbindFromRenderStep(BIND_NAME)
	local hum = getHumanoid()
	if hum then
		hum.CameraOffset = Vector3.zero
	end
end

local function shake()
	shakeUntil = os.clock() + SHAKE_SECONDS
	if shaking then
		return
	end
	shaking = true
	RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function()
		local remaining = shakeUntil - os.clock()
		local hum = getHumanoid()
		if remaining <= 0 or not hum then
			stopShake()
			return
		end
		local strength = SHAKE_MAGNITUDE * (remaining / SHAKE_SECONDS)
		hum.CameraOffset = Vector3.new(
			(math.random() * 2 - 1) * strength,
			(math.random() * 2 - 1) * strength,
			(math.random() * 2 - 1) * strength * 0.5
		)
	end)
end

local function fovPunch()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if fovTween then
		fovTween:Cancel()
	end
	local base = baseFov or camera.FieldOfView
	baseFov = base
	camera.FieldOfView = base + FOV_PUNCH
	local tween = TweenService:Create(camera, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { FieldOfView = base })
	fovTween = tween
	tween.Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed and fovTween == tween then
			fovTween = nil
			baseFov = nil
		end
	end)
	tween:Play()
end

Remotes.get("Flung").OnClientEvent:Connect(function()
	shake()
	fovPunch()
end)
