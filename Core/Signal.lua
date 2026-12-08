local Signal = {}
Signal.__index = Signal

function Signal.new()
	local self = setmetatable({}, Signal)
	self.listeners = {}
	self.frames = {}
	return self
end

function Signal:Connect(callback)
	if type(callback) ~= "function" then
		return nil, "callback must be a function"
	end
	local entry = { callback = callback, active = true }
	table.insert(self.listeners, entry)
	return {
		Connected = function()
			return entry.active
		end,
		Disconnect = function()
			if entry.active then
				entry.active = false
				for index, item in ipairs(self.listeners) do
					if item == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end
		end,
	}
end

function Signal:Once(callback)
	local connection
	connection = self:Connect(function(...)
		if connection then
			connection:Disconnect()
		end
		callback(...)
	end)
	return connection
end

function Signal:Fire(...)
	local args = table.pack(...)
	for _, entry in ipairs(table.move(self.listeners, 1, #self.listeners, 1, {})) do
		if entry.active then
			entry.callback(table.unpack(args, 1, args.n))
		end
	end
end

function Signal:Count()
	return #self.listeners
end

function Signal:DisconnectAll()
	table.clear(self.listeners)
end

function Signal:Destroy()
	self:DisconnectAll()
end

return Signal
