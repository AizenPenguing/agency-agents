--!strict
-- Signal: minimal server-side event (Connect / Once / Fire / Wait). Handlers run in their own
-- thread via task.spawn, in connection order, so a yielding handler never blocks the others.

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal = {
	Connect: (self: Signal, fn: (...any) -> ()) -> Connection,
	Once: (self: Signal, fn: (...any) -> ()) -> Connection,
	Fire: (self: Signal, ...any) -> (),
	Wait: (self: Signal) -> ...any,
	DisconnectAll: (self: Signal) -> (),
}

local Signal = {}
Signal.__index = Signal

function Signal.new(): Signal
	local self = setmetatable({ _handlers = {} :: { any } }, Signal)
	return (self :: any) :: Signal
end

function Signal:Connect(fn: (...any) -> ()): Connection
	local handlers = self._handlers
	local entry = { fn = fn }
	table.insert(handlers, entry)
	local conn = {} :: any
	conn.Connected = true
	function conn.Disconnect(c)
		if not c.Connected then
			return
		end
		c.Connected = false
		local idx = table.find(handlers, entry)
		if idx then
			table.remove(handlers, idx)
		end
	end
	return conn :: Connection
end

function Signal:Once(fn: (...any) -> ()): Connection
	local conn: Connection
	conn = self:Connect(function(...)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function Signal:Fire(...: any)
	-- copy so handlers can disconnect while we iterate
	local snapshot = table.clone(self._handlers)
	for _, entry in snapshot do
		task.spawn(entry.fn, ...)
	end
end

function Signal:Wait(): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function Signal:DisconnectAll()
	table.clear(self._handlers)
end

return Signal
