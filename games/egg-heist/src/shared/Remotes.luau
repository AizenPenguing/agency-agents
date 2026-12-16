--!strict
-- Remotes: one place that knows every network channel. See docs/ARCHITECTURE.md.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = {}

local EVENTS = {
	"StateUpdate",
	"CycleUpdate",
	"Notify",
	"EggEvent",
	"ZoneEntered",
	"Flung",
	"MonsterKilled",
	"ShopOpen",
	"PurchaseRequest",
	"EquipCosmetic",
	"PlaceCreature",
	"RemoveCreature",
	"HealPet",
	"HealPetInstant",
	"DebugAction",
	"DebugState",
}
local FUNCTIONS = { "GetState" }

local FOLDER_NAME = "Remotes"

-- Server only: create the folder and every remote. Safe to call twice.
function Remotes.init()
	assert(RunService:IsServer(), "Remotes.init is server-only")
	local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
	end
	for _, name in EVENTS do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
	end
	for _, name in FUNCTIONS do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("RemoteFunction")
			r.Name = name
			r.Parent = folder
		end
	end
end

-- Both sides. On the client this waits for the server to create the remote.
function Remotes.get(name: string): any
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:FindFirstChild(name) or folder:WaitForChild(name, 10)
	assert(remote, "Unknown remote: " .. name)
	return remote
end

return Remotes
