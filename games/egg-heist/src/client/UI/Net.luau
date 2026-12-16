-- Net: the UI's only door to the server. Wraps Shared.Remotes.get() defensively so a missing
-- or late remote never breaks the whole UI. Names are the ARCHITECTURE.md Remotes table.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

local Remotes = nil
local cache = {}

local function getRemote(name: string)
	local r = cache[name]
	if r then
		return r
	end
	if not Remotes then
		local shared = ReplicatedStorage:WaitForChild("Shared")
		Remotes = require(shared:WaitForChild("Remotes"))
	end
	local ok, res = pcall(Remotes.get, name)
	if ok and res then
		cache[name] = res
		return res
	end
	warn("[UI] remote unavailable:", name, res)
	return nil
end

-- Listen to a server->client RemoteEvent. Never yields the caller.
function Net.on(name: string, fn: (...any) -> ())
	task.spawn(function()
		local r = getRemote(name)
		if r then
			r.OnClientEvent:Connect(fn)
		end
	end)
end

-- Fire a client->server RemoteEvent. Never yields the caller.
function Net.fire(name: string, ...)
	local args = table.pack(...)
	task.spawn(function()
		local r = getRemote(name)
		if r then
			r:FireServer(table.unpack(args, 1, args.n))
		end
	end)
end

-- Invoke a RemoteFunction (yields). Returns (ok, result).
function Net.invoke(name: string, ...): (boolean, any)
	local r = getRemote(name)
	if not r then
		return false, "missing remote"
	end
	return pcall(r.InvokeServer, r, ...)
end

return Net
