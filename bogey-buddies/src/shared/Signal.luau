--!strict
--[[
	A tiny event for code on the same machine. Handlers run at once, in the order they were
	connected; an error in one is reported and does not stop the others.
]]

export type Connection = { disconnect: () -> () }

export type Signal<T...> = {
	connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	fire: (self: Signal<T...>, T...) -> (),
}

local Signal = {}
Signal.__index = Signal

function Signal.new(): Signal<...any>
	return setmetatable({ handlers = {} }, Signal) :: any
end

function Signal.connect(self: any, handler: (...any) -> ()): Connection
	local handlers = table.clone(self.handlers)
	table.insert(handlers, handler)
	self.handlers = handlers
	return {
		disconnect = function()
			local rest = table.clone(self.handlers)
			local index = table.find(rest, handler)
			if index then
				table.remove(rest, index)
				self.handlers = rest
			end
		end,
	}
end

function Signal.fire(self: any, ...: any)
	for _, handler in self.handlers do
		-- Its own thread: a handler may wait, and its errors stay its own.
		task.spawn(handler, ...)
	end
end

return Signal
