local Diagnostics = {}

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function resolveArgs(first, second)
	local context = nil
	local options = {}
	if type(first) == "table" then
		if first.config or first.services or first.ui or first.events or first.logger or first.errors or first.cleanup or first.context then
			context = first
		else
			options = first
		end
	end
	if type(second) == "table" then
		options = second
	end
	if context == nil and type(options.context) == "table" then
		context = options.context
	end
	return context, options
end

local function configGet(config, path, fallback)
	if not hasMethod(config, "Get") then
		return fallback
	end
	local ok, value = pcall(config.Get, config, path, fallback)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

local function collectModuleStatus(context)
	local result = {}
	local manager = context and context.moduleManager
	if hasMethod(manager, "GetAll") then
		local ok, records = pcall(manager.GetAll, manager)
		if ok and type(records) == "table" then
			for _, record in ipairs(records) do
				if type(record) == "table" and type(record.name) == "string" then
					result[record.name] = record.status or "unknown"
				end
			end
		end
	end
	if next(result) == nil and type(context and context.modules) == "table" then
		for name, module in pairs(context.modules) do
			if type(name) == "string" and type(module) == "table" then
				local ok, status = pcall(module.GetStatus, module)
				if ok and type(status) == "table" then
					result[name] = status.status or "unknown"
				else
					result[name] = "registered"
				end
			end
		end
	end
	return result
end

local function collectModuleCounts(context)
	local counts = { registered = 0, initialised = 0, enabled = 0, error = 0, destroyed = 0 }
	local manager = context and context.moduleManager
	if hasMethod(manager, "Count") then
		local ok, result = pcall(manager.Count, manager)
		if ok and type(result) == "table" then
			for key, value in pairs(result) do
				if type(value) == "number" then
					counts[key] = value
				end
			end
		end
	end
	return counts
end

local function collectListeners(context)
	local result = { total = 0, modules = {} }
	local events = context and context.events
	if not hasMethod(events, "Count") then
		return result
	end
	local ok, total = pcall(events.Count, events)
	if ok and type(total) == "number" then
		result.total = total
	end
	if hasMethod(events, "GetModules") then
		local okList, names = pcall(events.GetModules, events)
		if okList and type(names) == "table" then
			for _, name in ipairs(names) do
				local okCount, count = pcall(events.Count, events, name)
				if okCount and type(count) == "number" then
					result.modules[name] = count
				end
			end
		end
	end
	return result
end

function Diagnostics.BuildReport(context, options)
	options = type(options) == "table" and options or {}
	local report = {}
	report.app = context and context.app or "Luhub"
	report.build = context and context.build or "N/A"
	report.version = context and context.version or "N/A"
	report.timestamp = os.time()
	report.fps = nil
	report.frameTime = nil
	report.ping = nil
	report.pingAvailable = false
	report.memory = nil
	report.memoryAvailable = false
	report.eventCount = 0
	report.errorCount = 0
	report.moduleStatus = collectModuleStatus(context)
	report.moduleCounts = collectModuleCounts(context)
	report.listenerCounts = collectListeners(context)
	report.history = {}

	local config = context and context.config
	report.config = {
		version = configGet(config, "version", "N/A"),
		theme = configGet(config, "ui.theme", "N/A"),
		preset = configGet(config, "performance.preset", "N/A"),
		debug = configGet(config, "settings.debug", false),
		logLevel = configGet(config, "settings.logLevel", "N/A"),
		confirmDestructive = configGet(config, "settings.confirmDestructive", false),
	}
	report.configVersion = report.config.version
	report.preset = report.config.preset

	local fpsMonitor = options.fpsMonitor
	if type(fpsMonitor) == "table" then
		if hasMethod(fpsMonitor, "GetStats") then
			local ok, stats = pcall(fpsMonitor.GetStats, fpsMonitor)
			if ok and type(stats) == "table" then
				report.fps = stats.fps
				report.frameTime = stats.frameTime
				report.history = type(stats.history) == "table" and table.move(stats.history, 1, #stats.history, 1, {}) or {}
			end
		end
		if report.fps == nil and hasMethod(fpsMonitor, "GetFPS") then
			local ok, value = pcall(fpsMonitor.GetFPS, fpsMonitor)
			if ok then
				report.fps = value
			end
		end
		if report.frameTime == nil and hasMethod(fpsMonitor, "GetFrameTime") then
			local ok, value = pcall(fpsMonitor.GetFrameTime, fpsMonitor)
			if ok then
				report.frameTime = value
			end
		end
		if #report.history == 0 and hasMethod(fpsMonitor, "GetHistory") then
			local ok, value = pcall(fpsMonitor.GetHistory, fpsMonitor)
			if ok and type(value) == "table" then
				report.history = table.move(value, 1, #value, 1, {})
			end
		end
	end

	local pingMonitor = options.pingMonitor
	if type(pingMonitor) == "table" and hasMethod(pingMonitor, "GetPing") then
		local ok, value, available = pcall(pingMonitor.GetPing, pingMonitor)
		if ok then
			report.ping = value
			report.pingAvailable = available == true
		end
	end

	local memoryMonitor = options.memoryMonitor
	if type(memoryMonitor) == "table" and hasMethod(memoryMonitor, "GetMemory") then
		local ok, value, available = pcall(memoryMonitor.GetMemory, memoryMonitor)
		if ok then
			report.memory = value
			report.memoryAvailable = available == true
		end
	end

	local events = context and context.events
	if hasMethod(events, "Count") then
		local ok, count = pcall(events.Count, events)
		if ok and type(count) == "number" then
			report.eventCount = count
		end
	end

	local errors = context and context.errors
	if hasMethod(errors, "GetCount") then
		local ok, count = pcall(errors.GetCount, errors)
		if ok and type(count) == "number" then
			report.errorCount = count
		end
	end

	return report
end

function Diagnostics.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.uiObjects = {}
	self.labels = {}
	self.report = Diagnostics.BuildReport(context, options)

	local components = context and context.ui and context.ui.components
	local tab = options.tab or "diagnostics"
	local frame = nil
	local window = context and context.ui and context.ui.window
	if hasMethod(window, "GetContentFrame") then
		local ok, content = pcall(window.GetContentFrame, window, tab)
		if ok then
			frame = content
		end
	end

	local function create(kind, opts)
		if frame == nil or not hasMethod(components, kind) then
			return nil
		end
		local ok, object = pcall(components[kind], components, frame, opts)
		if not ok then
			return nil
		end
		table.insert(self.uiObjects, object)
		return object
	end

	create("Section", { title = "Diagnostics", description = "Live runtime information" })

	local fields = {
		{ key = "app", label = "App" },
		{ key = "version", label = "Version" },
		{ key = "fps", label = "FPS" },
		{ key = "frameTime", label = "Frame Time" },
		{ key = "ping", label = "Ping" },
		{ key = "memory", label = "Memory" },
		{ key = "eventCount", label = "Event Listeners" },
		{ key = "errorCount", label = "Errors" },
		{ key = "moduleCount", label = "Modules" },
		{ key = "configVersion", label = "Config Version" },
		{ key = "theme", label = "Theme" },
		{ key = "preset", label = "Preset" },
		{ key = "logLevel", label = "Log Level" },
	}
	for _, field in ipairs(fields) do
		local object = create("Label", { text = field.label .. ": N/A" })
		if object then
			self.labels[field.key] = object
		end
	end

	function self:GetData()
		return Diagnostics.BuildReport(self.context, self.options)
	end

	function self:Collect()
		return self:GetData()
	end

	function self:GetReport()
		return self:GetData()
	end

	local function formatValue(key, value)
		if value == nil then
			return "N/A"
		end
		if key == "frameTime" or key == "ping" or key == "memory" then
			if type(value) == "number" then
				return string.format("%.2f", value)
			end
		end
		return tostring(value)
	end

	function self:Refresh()
		self.report = self:GetData()
		for key, object in pairs(self.labels) do
			local value = self.report[key]
			if key == "moduleCount" then
				local count = 0
				for _ in pairs(self.report.moduleStatus) do
					count += 1
				end
				value = count
			end
			if key == "theme" then
				value = self.report.config.theme
			end
			if key == "logLevel" then
				value = self.report.config.logLevel
			end
			if hasMethod(object, "SetText") then
				pcall(object.SetText, object, formatValue(key, value))
			elseif hasMethod(object, "SetBody") then
				pcall(object.SetBody, object, formatValue(key, value))
			end
		end
		return self.report
	end

	function self:Destroy()
		for _, object in ipairs(self.uiObjects) do
			if hasMethod(object, "Destroy") then
				pcall(object.Destroy, object)
			end
		end
		table.clear(self.uiObjects)
		table.clear(self.labels)
		self.context = nil
		self.destroyed = true
		return true
	end

	self:Refresh()
	return self
end

return Diagnostics
