local CleanupManager = {}

function CleanupManager.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.entries = {}
	self.count = 0

	local function log(level, message, data)
		if self.logger and self.logger[level] then
			self.logger[level](self.logger, message, data)
		end
	end

	local function add(moduleName, kind, resource, cleanup)
		if type(moduleName) ~= "string" or moduleName == "" then
			return false, "moduleName is required"
		end
		if resource == nil then
			return false, "resource is nil"
		end
		local bucket = self.entries[moduleName]
		if not bucket then
			bucket = {}
			self.entries[moduleName] = bucket
		end
		table.insert(bucket, {
			kind = kind,
			resource = resource,
			cleanup = cleanup,
			active = true,
		})
		self.count += 1
		return true
	end

	function self:TrackConnection(moduleName, connection)
		if connection == nil or type(connection.Disconnect) ~= "function" then
			return false, "invalid connection"
		end
		return add(moduleName, "connection", connection, function()
			connection:Disconnect()
		end)
	end

	function self:TrackInstance(moduleName, instance)
		if instance == nil or type(instance.Destroy) ~= "function" then
			return false, "invalid instance"
		end
		return add(moduleName, "instance", instance, function()
			instance:Destroy()
		end)
	end

	function self:TrackTask(moduleName, thread)
		if type(thread) ~= "thread" then
			return false, "invalid thread"
		end
		return add(moduleName, "task", thread, function()
			if type(task) == "table" and type(task.cancel) == "function" then
				task.cancel(thread)
			end
		end)
	end

	function self:RestoreProperty(moduleName, instance, property, originalValue)
		if instance == nil then
			return false, "invalid instance"
		end
		if type(property) ~= "string" or property == "" then
			return false, "invalid property"
		end
		local ok, value = pcall(function()
			return instance[property]
		end)
		if not ok then
			return false, "cannot read property " .. property
		end
		return add(moduleName, "property", { instance = instance, property = property }, function()
			pcall(function()
				instance[property] = originalValue == nil and value or originalValue
			end)
		end)
	end

	function self:Track(moduleName, cleanupFunction)
		if type(cleanupFunction) ~= "function" then
			return false, "cleanup must be a function"
		end
		return add(moduleName, "callback", cleanupFunction, cleanupFunction)
	end

	function self:TrackSignal(moduleName, signal, callback)
		if signal == nil or type(signal.Connect) ~= "function" then
			return false, "invalid signal"
		end
		local ok, connection = pcall(function()
			return signal:Connect(callback)
		end)
		if not ok then
			return false, "signal connection failed: " .. tostring(connection)
		end
		return self:TrackConnection(moduleName, connection)
	end

	function self:CleanupModule(moduleName)
		local bucket = self.entries[moduleName]
		if not bucket then
			return 0, {}
		end
		local removed = 0
		local failures = {}
		local remaining = {}
		for index = #bucket, 1, -1 do
			local entry = bucket[index]
			if entry.active then
				local ok, err = pcall(entry.cleanup)
				if ok then
					entry.active = false
					removed += 1
					self.count = math.max(0, self.count - 1)
				else
					table.insert(remaining, entry)
					local failure = {
						kind = entry.kind,
						message = tostring(err),
					}
					table.insert(failures, failure)
					log("Warn", string.format("cleanup failed for %s (%s): %s", moduleName, entry.kind, tostring(err)))
				end
			end
		end
		if #remaining > 0 then
			local ordered = {}
			for index = #remaining, 1, -1 do
				table.insert(ordered, remaining[index])
			end
			self.entries[moduleName] = ordered
		else
			self.entries[moduleName] = nil
		end
		return removed, failures
	end

	function self:CleanupAll()
		local removed = 0
		local failures = {}
		local modules = self:GetModules()
		for _, moduleName in ipairs(modules) do
			local count, moduleFailures = self:CleanupModule(moduleName)
			removed += count
			for _, failure in ipairs(moduleFailures) do
				failure.module = moduleName
				table.insert(failures, failure)
			end
		end
		return removed, failures
	end

	function self:Count(moduleName)
		if moduleName ~= nil then
			local bucket = self.entries[moduleName]
			return bucket and #bucket or 0
		end
		return self.count
	end

	function self:GetModules()
		local names = {}
		for name in pairs(self.entries) do
			table.insert(names, name)
		end
		table.sort(names)
		return names
	end

	function self:Destroy()
		self:CleanupAll()
		self.logger = nil
	end

	return self
end

return CleanupManager
