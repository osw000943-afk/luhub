local EventManager = {}

function EventManager.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.modules = {}
	self.total = 0

	local function log(level, message, data)
		if self.logger and self.logger[level] then
			self.logger[level](self.logger, message, data)
		end
	end

	function self:Register(moduleName, signal, callback, settings)
		if type(moduleName) ~= "string" or moduleName == "" then
			return nil, "moduleName must be a non-empty string"
		end
		if signal == nil or type(signal.Connect) ~= "function" then
			return nil, "signal must implement Connect"
		end
		if type(callback) ~= "function" then
			return nil, "callback must be a function"
		end
		settings = settings or {}
		local bucket = self.modules[moduleName]
		if not bucket then
			bucket = {}
			self.modules[moduleName] = bucket
		end
		for _, entry in ipairs(bucket) do
			if entry.signal == signal and entry.callback == callback and entry.key == settings.key then
				return nil, "duplicate listener"
			end
		end

		local connection
		local ok, err = pcall(function()
			connection = signal:Connect(function(...)
				local results = table.pack(pcall(callback, ...))
				if not results[1] then
					log("Error", string.format("listener failed for %s: %s", moduleName, tostring(results[2])))
				end
			end)
		end)
		if not ok then
			return nil, "connect failed: " .. tostring(err)
		end
		if connection == nil or type(connection.Disconnect) ~= "function" then
			return nil, "connect returned an invalid connection"
		end

		local record = {
			module = moduleName,
			signal = signal,
			callback = callback,
			connection = connection,
			key = settings.key,
			tag = settings.tag,
			active = true,
		}
		table.insert(bucket, record)
		self.total = self.total + 1
		return setmetatable({
			Connected = function()
				return record.active and connection.Connected ~= false
			end,
			Disconnect = function()
				return self:_remove(record)
			end,
			_record = record,
		}, {
			__index = function(_, key)
				local ok, value = pcall(function()
					return connection[key]
				end)
				return ok and value or nil
			end,
		})
	end

	function self:_remove(record)
		if not record.active then
			return false
		end
		record.active = false
		local bucket = self.modules[record.module]
		if bucket then
			for index, entry in ipairs(bucket) do
				if entry == record then
					table.remove(bucket, index)
					break
				end
			end
			if #bucket == 0 then
				self.modules[record.module] = nil
			end
		end
		self.total = math.max(0, self.total - 1)
		pcall(function()
			record.connection:Disconnect()
		end)
		return true
	end

	function self:ForModule(moduleName)
		return {
			Connect = function(signal, callback, settings)
				return self:Register(moduleName, signal, callback, settings)
			end,
			Count = function()
				return self:Count(moduleName)
			end,
			DisconnectAll = function()
				return self:DisconnectModule(moduleName)
			end,
		}
	end

	function self:DisconnectModule(moduleName)
		local bucket = self.modules[moduleName]
		if not bucket then
			return 0
		end
		local removed = 0
		for index = #bucket, 1, -1 do
			if self:_remove(bucket[index]) then
				removed += 1
			end
		end
		self.modules[moduleName] = nil
		return removed
	end

	function self:DisconnectAll()
		local removed = 0
		for moduleName in pairs(self.modules) do
			removed += self:DisconnectModule(moduleName)
		end
		return removed
	end

	function self:Count(moduleName)
		if moduleName ~= nil then
			local bucket = self.modules[moduleName]
			return bucket and #bucket or 0
		end
		return self.total
	end

	function self:GetModules()
		local names = {}
		for name in pairs(self.modules) do
			table.insert(names, name)
		end
		table.sort(names)
		return names
	end

	function self:Emit(signal, ...)
		if signal == nil or type(signal.Fire) ~= "function" then
			return false
		end
		local ok, err = pcall(signal.Fire, signal, ...)
		if not ok then
			log("Warn", "event emit failed: " .. tostring(err))
			return false
		end
		return true
	end

	function self:Destroy()
		self:DisconnectAll()
		self.logger = nil
	end

	return self
end

return EventManager
