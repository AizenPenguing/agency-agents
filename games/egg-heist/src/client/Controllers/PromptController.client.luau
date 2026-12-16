--!strict
-- PromptController: hides owner-only ProximityPrompts (attribute OwnerUserId) from everyone but
-- the owner, and "Place Egg" prompts (attribute RequiresCarry) unless the local player is
-- carrying an egg. Purely cosmetic: the server validates every trigger anyway.
-- The server never toggles Enabled on these prompts, so local changes are not overwritten.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local player = Players.LocalPlayer
local carrying = false
local tracked: { [ProximityPrompt]: boolean } = {}

local function refresh(prompt: ProximityPrompt)
	local owner = prompt:GetAttribute("OwnerUserId")
	if owner == nil then
		return
	end
	local isOwner = owner == player.UserId
	local needsCarry = prompt:GetAttribute("RequiresCarry") == true
	prompt.Enabled = isOwner and (not needsCarry or carrying)
end

local function track(inst: Instance)
	if not inst:IsA("ProximityPrompt") or tracked[inst] then
		return
	end
	if inst:GetAttribute("OwnerUserId") == nil then
		return
	end
	tracked[inst] = true
	refresh(inst)
	inst.Destroying:Connect(function()
		tracked[inst] = nil
	end)
end

local function refreshAll()
	for prompt in tracked do
		if prompt.Parent then
			refresh(prompt)
		else
			tracked[prompt] = nil
		end
	end
end

workspace.DescendantAdded:Connect(function(inst)
	if inst:IsA("ProximityPrompt") then
		-- attributes replicate with the instance, but defer one frame to be safe
		task.defer(track, inst)
	end
end)
for _, inst in workspace:GetDescendants() do
	track(inst)
end

local function applyState(state: any)
	if type(state) ~= "table" then
		return
	end
	local now = state.carrying ~= nil
	if now ~= carrying then
		carrying = now
		refreshAll()
	end
end

Remotes.get("StateUpdate").OnClientEvent:Connect(applyState)
task.spawn(function()
	local ok, state = pcall(function()
		return Remotes.get("GetState"):InvokeServer()
	end)
	if ok then
		applyState(state)
	end
end)
