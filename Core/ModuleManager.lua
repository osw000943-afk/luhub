local ModuleManager = {}

local REQUIRED_METHODS = { "Init", "Enable", "Disable", "Destroy", "GetStatus" }

function ModuleManager.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.events = options.events
	self.cleanup = options.cleanup
	self.context = options.context or {}
	self.modules = {}
	self.order = {}
	self.initialising = {}

	local function log(level, message, detail)
		if self.logger and self.logger[level] then
			self.logger[level](self.logger, message, detail)
		end
	end

	local function broadcast(eventName, ...)
		local signal = self.events and self.events[eventName]
		if signal and type(signal.Fire) == "function" then
			pcall(signal.Fire, signal, ...)
		end
	end

	function self:Register(name, module, settings)
		if type(name) ~= "string" or name == "" then
			return false, "module name is required"
		end
		if type(module) ~= "table" then
			return false, "module must be a table"
		end
		if self.modules[name] then
			return false, "duplicate registration: " .. name
		end
		for _, method in ipairs(REQUIRED_METHODS) do
			if type(module[method]) ~= "function" then
				return false, string.format("module %s is missing %s()", name, method)
			end
		end
		settings = settings or {}
		self.modules[name] = {
			name = name,
			instance = module,
			dependencies = settings.dependencies or {},
			priority = settings.priority or 100,
			group = settings.group,
			status = "registered",
			error = nil,
			enabledAt = nil,
			initAt = nil,
		}
		table.insert(self.order, name)
		log("Debug", "registered module " .. name)
		broadcast("ModuleRegistered", name)
		return true
	end

	function self:Get(name)
		local record = self.modules[name]
		return record and record.instance or nil
	end

	function self:Has(name)
		return self.modules[name] ~= nil
	end

	function self:SetContext(context)
		self.context = context or {}
	end

	function self:Init(name, context)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status == "initialised" or record.status == "enabled" or record.status == "destroyed" then
			return false, "module already initialised: " .. name
		end
		if self.initialising[name] then
			return false, "circular initialisation: " .. name
		end
		for _, dependency in ipairs(record.dependencies) do
			local dependencyRecord = self.modules[dependency]
			if not dependencyRecord then
				return false, string.format("module %s depends on unregistered %s", name, dependency)
			end
			if dependencyRecord.status == "registered" then
				local ok, err = self:Init(dependency, context)
				if not ok then
					return false, string.format("module %s dependency %s failed: %s", name, dependency, tostring(err))
				end
			elseif dependencyRecord.status == "error" then
				return false, string.format("module %s dependency %s is in error state", name, dependency)
			end
		end
		self.initialising[name] = true
		local ok, result, detail = pcall(record.instance.Init, record.instance, context or self.context)
		self.initialising[name] = nil
		if not ok then
			record.status = "error"
			record.error = tostring(result)
			log("Error", string.format("module %s Init failed: %s", name, record.error))
			broadcast("ModuleError", name, record.error)
			return false, record.error
		end
		if result == false then
			record.status = "error"
			record.error = tostring(detail or "Init returned false")
			log("Error", string.format("module %s Init rejected: %s", name, record.error))
			broadcast("ModuleError", name, record.error)
			return false, record.error
		end
		record.status = "initialised"
		record.error = nil
		record.initAt = os.time()
		log("Info", "initialised module " .. name)
		broadcast("ModuleInitialised", name)
		return true
	end

	function self:InitAll(context)
		local list = table.move(self.order, 1, #self.order, 1, {})
		table.sort(list, function(a, b)
			return self.modules[a].priority < self.modules[b].priority
		end)
		local failures = {}
		for _, name in ipairs(list) do
			if self.modules[name].status == "registered" then
				local ok, err = self:Init(name, context)
				if not ok then
					table.insert(failures, { name = name, error = err })
				end
			end
		end
		return #failures == 0, failures
	end

	function self:Enable(name)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status == "destroyed" then
			return false, "module was destroyed: " .. name
		end
		if record.status == "enabled" then
			return true
		end
		if record.status == "registered" then
			local ok, err = self:Init(name)
			if not ok then
				return false, err
			end
		end
		local ok, result, detail = pcall(record.instance.Enable, record.instance)
		if not ok or result == false then
			record.status = "error"
			record.error = not ok and tostring(result) or tostring(detail or "Enable returned false")
			log("Error", string.format("module %s Enable failed: %s", name, record.error))
			broadcast("ModuleError", name, record.error)
			return false, record.error
		end
		record.status = "enabled"
		record.error = nil
		record.enabledAt = os.time()
		broadcast("ModuleEnabled", name)
		return true
	end

	function self:Disable(name)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status ~= "enabled" then
			return true
		end
		local ok, err = pcall(record.instance.Disable, record.instance)
		if not ok then
			record.status = "error"
			record.error = tostring(err)
			log("Error", string.format("module %s Disable failed: %s", name, record.error))
			return false, record.error
		end
		record.status = "initialised"
		record.error = nil
		if self.events and type(self.events.ModuleDisabled) == "table" then
			pcall(self.events.ModuleDisabled.Fire, self.events.ModuleDisabled, name)
		end
		return true
	end

	function self:Destroy(name)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status == "destroyed" then
			return true
		end
		local ok, err = pcall(record.instance.Destroy, record.instance)
		if self.cleanup then
			pcall(function()
				self.cleanup:CleanupModule(name)
			end)
		end
		if self.events and type(self.events.ModuleDestroyed) == "table" then
			pcall(self.events.ModuleDestroyed.Fire, self.events.ModuleDestroyed, name)
		end
		record.status = "destroyed"
		if not ok then
			record.error = tostring(err)
			log("Warn", string.format("module %s Destroy failed: %s", name, record.error))
			return false, record.error
		end
		record.error = nil
		return true
	end

	function self:DestroyAll()
		local results = {}
		for index = #self.order, 1, -1 do
			local name = self.order[index]
			if self.modules[name].status ~= "destroyed" then
				local ok, err = self:Destroy(name)
				if not ok then
					results[name] = err
				end
			end
		end
		return results
	end

	function self:IsEnabled(name)
		local record = self.modules[name]
		return record ~= nil and record.status == "enabled"
	end

	function self:GetStatus(name)
		local record = self.modules[name]
		if not record then
			return { name = name, status = "unregistered", enabled = false }
		end
		local custom = {}
		local ok, result = pcall(record.instance.GetStatus, record.instance)
		if ok and type(result) == "table" then
			custom = result
		end
		return {
			name = name,
			status = record.status,
			enabled = record.status == "enabled",
			initialised = record.status ~= "registered" and record.status ~= "error",
			destroyed = record.status == "destroyed",
			error = record.error,
			dependencies = table.move(record.dependencies, 1, #record.dependencies, 1, {}),
			priority = record.priority,
			group = record.group,
			initAt = record.initAt,
			enabledAt = record.enabledAt,
			details = custom,
		}
	end

	function self:GetAll()
		local result = {}
		for _, name in ipairs(self.order) do
			table.insert(result, self:GetStatus(name))
		end
		return result
	end

	function self:Count()
		local counts = { registered = 0, initialised = 0, enabled = 0, error = 0, destroyed = 0 }
		for _, record in pairs(self.modules) do
			if counts[record.status] then
				counts[record.status] += 1
			end
		end
		return counts
	end

	function self:Destroy()
		self:DestroyAll()
		self.modules = {}
		self.order = {}
		self.logger = nil
	end

	return self
end

return ModuleManager
