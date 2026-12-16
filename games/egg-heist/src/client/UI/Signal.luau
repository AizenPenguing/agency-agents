-- Signal: minimal synchronous event (no BindableEvent, no value copying).
-- Listeners run in their own thread so one erroring listener can't break the others.

local Signal = {}
Signal.__index = Signal

export type Connection = { Disconnect: (Connection) -> () }

function Signal.new()
	return setmetatable({ _listeners = {} }, Signal)
end

function Signal:Connect(fn: (...any) -> ())
	local listeners = self._listeners
	table.insert(listeners, fn)
	local conn = {}
	function conn.Disconnect()
		local i = table.find(listeners, fn)
		if i then
			table.remove(listeners, i)
		end
	end
	return conn
end

function Signal:Fire(...)
	-- snapshot so Connect/Disconnect during Fire is safe
	for _, fn in table.clone(self._listeners) do
		task.spawn(fn, ...)
	end
end

return Signal
