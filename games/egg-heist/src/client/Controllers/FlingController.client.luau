--!strict
-- FlingController: the owning client simulates its own character, so the guardian fling's
-- ragdoll + impulse is applied here (the server also sets the velocity as a fallback).
-- Flung payload: (guardianId: string, velocity: Vector3?, ragdollSeconds: number?)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local DEFAULT_RAGDOLL_SECONDS = 1.5

local player = Players.LocalPlayer
local flingToken = 0

Remotes.get("Flung").OnClientEvent:Connect(function(_guardianId: string, velocity: Vector3?, ragdollSeconds: number?)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not root or not root:IsA("BasePart") or hum.Health <= 0 then
		return
	end
	flingToken += 1
	local token = flingToken
	local seconds = if typeof(ragdollSeconds) == "number" then math.clamp(ragdollSeconds, 0.2, 5) else DEFAULT_RAGDOLL_SECONDS

	hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
	hum:ChangeState(Enum.HumanoidStateType.Ragdoll)
	if typeof(velocity) == "Vector3" then
		root.AssemblyLinearVelocity = velocity
		root.AssemblyAngularVelocity = Vector3.new(math.random() * 6 - 3, math.random() * 6 - 3, math.random() * 6 - 3)
	end

	task.delay(seconds, function()
		if token ~= flingToken or not hum.Parent then
			return
		end
		hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
		if hum.Health > 0 then
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
	end)
end)

-- Safety: a respawned character always gets GettingUp back.
player.CharacterAdded:Connect(function(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, true)
	end
end)
