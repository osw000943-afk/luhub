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

	local function traceback(err)
		local ok, result = pcall(debug.traceback, tostring(err), 3)
		return ok and result or tostring(err)
	end

	local function fail(record, stage, operation, message, dependency, err)
		local trace = err ~= nil and traceback(err) or traceback(message)
		record.status = "error"
		record.error = tostring(message)
		record.failure = {
			stage = stage,
			operation = operation,
			dependency = dependency,
			message = record.error,
			traceback = trace,
			recovery = "module retained in error state",
		}
		log("Error", string.format("module %s %s failed at %s: %s", record.name, stage, operation, record.error), record.failure)
		broadcast("ModuleError", record.name, record.error, record.failure)
		return false, record.error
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
			tabId = settings.tabId,
			requiresUI = settings.requiresUI == true,
			required = settings.required ~= false,
			status = "registered",
			error = nil,
			failure = nil,
			destroyed = false,
			initialised = false,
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
		if record.status == "initialised" or record.status == "enabled" then
			return true
		end
		if record.status == "destroyed" then
			return false, "module was destroyed: " .. name
		end
		if record.status == "error" then
			return false, record.error
		end
		if self.initialising[name] then
			return fail(record, "Init", "dependency resolution", "circular initialisation", name)
		end
		local initContext = context or self.context
		if type(initContext) ~= "table" then
			return fail(record, "Init", "context validation", "module context must be a table")
		end
		if record.requiresUI then
			local ui = initContext.ui
			local status = type(ui) == "table" and ui.status or "missing"
			local window = type(ui) == "table" and ui.window or nil
			if type(ui) ~= "table" or ui.ready ~= true or type(window) ~= "table" then
				return fail(
					record,
					"Init",
					"UI context validation",
					string.format("UI context unavailable (ui.status=%s, ui.ready=%s, window=%s)", tostring(status), tostring(type(ui) == "table" and ui.ready == true), tostring(window ~= nil))
				)
			end
			if type(window.GetContentFrame) ~= "function" or type(window.GetContentFrames) ~= "function" then
				return fail(record, "Init", "UI context validation", "UI window is missing content-frame APIs")
			end
			if window.context ~= initContext then
				return fail(record, "Init", "UI context validation", "Window was constructed with a different context instance")
			end
			if ui.contentFrames ~= window:GetContentFrames() then
				return fail(record, "Init", "UI context validation", "context.ui.contentFrames is not the Window-owned frame registry")
			end
			local readyOk, windowReady = false, nil
			if type(window.IsReady) == "function" then
				readyOk, windowReady = pcall(window.IsReady, window)
			end
			if not readyOk or windowReady ~= true then
				return fail(record, "Init", "UI context validation", "UI window is not mounted with prepared content frames")
			end
			local frames = window:GetContentFrames()
			if record.tabId ~= nil and (type(frames) ~= "table" or frames[record.tabId] == nil) then
				return fail(record, "Init", "UI context validation", "required content frame is missing for tab " .. tostring(record.tabId))
			end
		end
		self.initialising[name] = true
		record.status = "initialising"
		local function abort(stage, operation, message, dependency)
			self.initialising[name] = nil
			return fail(record, stage, operation, message, dependency)
		end
		for _, dependency in ipairs(record.dependencies) do
			local dependencyRecord = self.modules[dependency]
			if not dependencyRecord then
				return abort("Init", "dependency resolution", "dependency is not registered: " .. tostring(dependency), dependency)
			end
			if self.initialising[dependency] then
				return abort("Init", "dependency resolution", "circular dependency", dependency)
			elseif dependencyRecord.status == "registered" then
				local ok, err = self:Init(dependency, initContext)
				if not ok then
					return abort("Init", "dependency initialization", tostring(err), dependency)
				end
			elseif dependencyRecord.status == "error" then
				return abort("Init", "dependency validation", "dependency is in error state: " .. tostring(dependencyRecord.error), dependency)
			elseif dependencyRecord.status == "destroyed" then
				return abort("Init", "dependency validation", "dependency was destroyed", dependency)
			end
		end
		local ok, result, detail = pcall(record.instance.Init, record.instance, initContext)
		self.initialising[name] = nil
		if not ok then
			return fail(record, "Init", "module.Init(context)", result, nil, result)
		end
		if result == false then
			return fail(record, "Init", "module.Init(context)", detail or "Init returned false")
		end
		record.status = "initialised"
		record.initialised = true
		record.error = nil
		record.failure = nil
		record.initAt = os.time()
		log("Info", "initialised module " .. name)
		broadcast("ModuleInitialised", name)
		return true
	end

	function self:InitAll(context)
		local list = table.move(self.order, 1, #self.order, 1, {})
		table.sort(list, function(a, b)
			local priorityA = self.modules[a].priority
			local priorityB = self.modules[b].priority
			if priorityA == priorityB then
				return a < b
			end
			return priorityA < priorityB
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
		if record.status == "destroyed" or record.destroyed then
			return false, "module was destroyed: " .. name
		end
		if record.status == "enabled" then
			return true
		end
		if record.status == "error" then
			return false, record.error
		end
		if record.status == "registered" then
			local ok, err = self:Init(name, self.context)
			if not ok then
				return false, err
			end
		end
		if record.status ~= "initialised" then
			return false, string.format("module %s cannot Enable from state %s", name, tostring(record.status))
		end
		local ok, result, detail = pcall(record.instance.Enable, record.instance)
		if not ok or result == false then
			local err = not ok and result or (detail or "Enable returned false")
			local failed, failure = fail(record, "Enable", "module.Enable()", err, nil, not ok and result or nil)
			local cleanupOk, cleanupResult, cleanupDetail = pcall(record.instance.Disable, record.instance)
			record.failure.recovery = cleanupOk and cleanupResult ~= false and "Disable cleanup succeeded" or ("Disable cleanup failed: " .. tostring(not cleanupOk and cleanupResult or cleanupDetail))
			log("Warn", string.format("module %s Enable recovery: %s", name, record.failure.recovery), record.failure)
			return failed, failure
		end
		record.status = "enabled"
		record.error = nil
		record.failure = nil
		record.enabledAt = os.time()
		broadcast("ModuleEnabled", name)
		return true
	end

	function self:Retry(name, context)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status ~= "error" then
			return false, "module is not in error state: " .. tostring(record.status)
		end
		if record.destroyed or record.status == "destroyed" then
			return false, "module was destroyed: " .. name
		end
		record.status = "registered"
		record.error = nil
		record.failure = nil
		record.initialised = false
		record.initAt = nil
		record.enabledAt = nil
		log("Info", "retrying module " .. name)
		local initialised, initError = self:Init(name, context or self.context)
		if not initialised then
			return false, initError
		end
		local enabled, enableError = self:Enable(name)
		if not enabled then
			return false, enableError
		end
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
		local ok, result, detail = pcall(record.instance.Disable, record.instance)
		if not ok then
			return fail(record, "Disable", "module.Disable()", result, nil, result)
		elseif result == false then
			return fail(record, "Disable", "module.Disable()", detail or "Disable returned false")
		end
		record.status = "initialised"
		record.error = nil
		record.failure = nil
		if self.events and type(self.events.ModuleDisabled) == "table" then
			pcall(self.events.ModuleDisabled.Fire, self.events.ModuleDisabled, name)
		end
		return true
	end

	local function destroyModule(name)
		local record = self.modules[name]
		if not record then
			return false, "module not registered: " .. tostring(name)
		end
		if record.status == "destroyed" or record.destroyed then
			return true
		end
		local priorError = record.status == "error" and record.error or nil
		if record.status == "enabled" then
			local disabled, disableError = self:Disable(name)
			if not disabled then
				priorError = disableError
			end
		end
		if priorError == nil and record.status == "error" then
			priorError = record.error
		end
		local ok, result, detail = pcall(record.instance.Destroy, record.instance)
		local cleanupFailure = nil
		if self.cleanup then
			if type(self.cleanup.CleanupModule) == "function" then
				local cleanupOk, _, cleanupFailures = pcall(self.cleanup.CleanupModule, self.cleanup, name)
				if not cleanupOk then
					cleanupFailure = tostring(_)
				elseif type(cleanupFailures) == "table" and #cleanupFailures > 0 then
					local messages = {}
					for _, failure in ipairs(cleanupFailures) do
						table.insert(messages, tostring(failure.kind or "resource") .. ": " .. tostring(failure.message or "cleanup failed"))
					end
					cleanupFailure = table.concat(messages, "; ")
				end
			end
		end
		if self.events and type(self.events.ModuleDestroyed) == "table" then
			pcall(self.events.ModuleDestroyed.Fire, self.events.ModuleDestroyed, name)
		end
		record.destroyed = ok and result ~= false and cleanupFailure == nil
		if not ok or result == false or cleanupFailure ~= nil then
			local err = not ok and result or (detail or "Destroy returned false")
			if cleanupFailure ~= nil then
				err = "tracked cleanup failed: " .. cleanupFailure
			end
			record.destroyed = false
			if priorError ~= nil then
				record.status = "error"
				record.error = priorError
				record.failure.cleanupFailure = {
					stage = "Destroy",
					operation = cleanupFailure ~= nil and "CleanupManager:CleanupModule()" or "module.Destroy()",
					message = tostring(err),
					traceback = traceback(err),
					recovery = "cleanup remains incomplete",
				}
				record.failure.recovery = "original failure retained; Destroy cleanup failed"
				log("Error", string.format("module %s Destroy cleanup failed after %s failure: %s", name, record.failure.stage, tostring(err)), record.failure)
				return false, tostring(err)
			end
			return fail(
				record,
				"Destroy",
				cleanupFailure ~= nil and "CleanupManager:CleanupModule()" or "module.Destroy()",
				err,
				nil,
				not ok and result or nil
			)
		end
		if priorError ~= nil then
			record.status = "error"
			record.error = priorError
			record.failure.recovery = "Destroy cleanup succeeded; original failure retained"
			return true
		end
		record.status = "destroyed"
		record.error = nil
		record.failure = nil
		return true
	end

	function self:DestroyAll()
		local results = {}
		for index = #self.order, 1, -1 do
			local name = self.order[index]
			if not self.modules[name].destroyed and self.modules[name].status ~= "destroyed" then
				local ok, err = destroyModule(name)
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
			initialised = record.initialised,
			destroyed = record.destroyed or record.status == "destroyed",
			error = record.error,
			failure = record.failure,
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
			if record.status == "registered" then
				counts.registered += 1
			elseif record.status == "initialised" then
				counts.initialised += 1
			elseif record.status == "enabled" then
				counts.initialised += 1
				counts.enabled += 1
			elseif record.status == "error" then
				counts.error += 1
			elseif record.status == "destroyed" then
				counts.destroyed += 1
			end
		end
		return counts
	end

	function self:Destroy(name)
		if name ~= nil then
			return destroyModule(name)
		end
		local failures = self:DestroyAll()
		if next(failures) ~= nil then
			return false, failures
		end
		self.modules = {}
		self.order = {}
		self.logger = nil
		return true
	end

	return self
end

return ModuleManager
