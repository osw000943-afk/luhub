local DebugSettings = {}

local LEVELS = { "DEBUG", "INFO", "WARN", "ERROR" }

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

local function configSet(config, path, value)
	if not hasMethod(config, "Set") then
		return false, "config unavailable"
	end
	local ok, result, detail = pcall(config.Set, config, path, value)
	if not ok then
		return false, tostring(result)
	end
	if result == false then
		return false, tostring(detail or "set failed")
	end
	return true
end

local function setText(object, text)
	if hasMethod(object, "SetText") then
		pcall(object.SetText, object, text)
	elseif hasMethod(object, "SetValue") then
		pcall(object.SetValue, object, text)
	elseif hasMethod(object, "SetBody") then
		pcall(object.SetBody, object, text)
	end
end

function DebugSettings.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.uiObjects = {}
	self.buttons = {}
	self.subscriptions = {}

	local config = context and context.config
	local ui = context and context.ui
	local window = ui and ui.window
	local components = ui and ui.components
	local frame = nil
	if hasMethod(window, "GetContentFrame") then
		local ok, content = pcall(window.GetContentFrame, window, options.tab or "settings")
		if ok then
			frame = content
		end
	end

	local function trackObject(object)
		if object ~= nil and table.find(self.uiObjects, object) == nil then
			table.insert(self.uiObjects, object)
		end
		return object
	end

	local function create(kind, opts)
		if frame == nil or not hasMethod(components, kind) then
			return nil
		end
		local ok, object = pcall(components[kind], components, frame, opts)
		if not ok then
			return nil
		end
		return trackObject(object)
	end

	function self:GetExports()
		local exports = { errors = "N/A", log = "N/A", logger = "N/A", timestamp = os.time() }
		local errors = context and context.errors
		if hasMethod(errors, "Export") then
			local ok, payload = pcall(errors.Export, errors)
			if ok and type(payload) == "string" then
				exports.errors = payload
			end
		end
		local logger = context and context.logger
		if hasMethod(logger, "Export") then
			local ok, payload = pcall(logger.Export, logger)
			if ok and type(payload) == "string" then
				exports.log = payload
				exports.logger = payload
			end
		end
		return exports
	end

	function self:GetLogLevel()
		return configGet(config, "settings.logLevel", "INFO")
	end

	function self:SetLogLevel(level)
		if type(level) ~= "string" or table.find(LEVELS, level) == nil then
			return false, "unknown log level: " .. tostring(level)
		end
		configSet(config, "settings.logLevel", level)
		local logger = context and context.logger
		if hasMethod(logger, "SetLevel") then
			pcall(logger.SetLevel, logger, level)
		end
		self:Refresh()
		return true
	end

	function self:SetDebug(enabled)
		return configSet(config, "settings.debug", enabled == true)
	end

	function self:Refresh()
		local level = self:GetLogLevel()
		local debug = configGet(config, "settings.debug", false) == true
		for _, entry in ipairs(self.buttons) do
			if hasMethod(entry.object, "SetActive") then
				pcall(entry.object.SetActive, entry.object, entry.level == level)
			end
		end
		setText(self.debugLabel, "Debug Mode: " .. (debug and "On" or "Off"))
		return { level = level, debug = debug }
	end

	function self:ShowExport(kind)
		local exports = self:GetExports()
		local payload = kind == "errors" and exports.errors or exports.log
		setText(self.exportBox, payload)
		return payload
	end

	create("Section", { title = "Debug", description = "Logging and diagnostics export", text = "Debug" })

	local debugValue = configGet(config, "settings.debug", false) == true
	local toggleFactory = ui and ui.toggle
	local toggleOpts = {
		label = "Debug Mode",
		description = "Expose debug information in the interface.",
		text = "Debug Mode",
		value = debugValue,
		theme = ui and ui.theme,
		onChange = function(value)
			return self:SetDebug(value)
		end,
	}
	local toggle = nil
	if type(toggleFactory) == "table" and hasMethod(toggleFactory, "new") then
		local ok, created = pcall(toggleFactory.new, toggleFactory, frame, toggleOpts)
		if ok then
			toggle = created
		end
	elseif type(toggleFactory) == "function" then
		local ok, created = pcall(toggleFactory, frame, toggleOpts)
		if ok then
			toggle = created
		end
	end
	if toggle == nil then
		toggle = create("Button", {
			text = "Debug Mode: " .. (debugValue and "On" or "Off"),
			label = "Debug Mode",
			callback = function()
				return self:SetDebug(configGet(config, "settings.debug", false) ~= true)
			end,
		})
		if toggle ~= nil and hasMethod(toggle, "SetCallback") then
			pcall(toggle.SetCallback, toggle, function()
				local nextValue = configGet(config, "settings.debug", false) ~= true
				self:SetDebug(nextValue)
				setText(toggle, "Debug Mode: " .. (nextValue and "On" or "Off"))
				return nextValue
			end)
		end
	end
	trackObject(toggle)
	self.debugLabel = toggle

	for _, level in ipairs(LEVELS) do
		local button = create("Button", {
			text = level,
			label = level,
			callback = function()
				return self:SetLogLevel(level)
			end,
			onclick = function()
				return self:SetLogLevel(level)
			end,
		})
		if button ~= nil and hasMethod(button, "SetCallback") then
			pcall(button.SetCallback, button, function()
				return self:SetLogLevel(level)
			end)
		end
		if button ~= nil then
			table.insert(self.buttons, { level = level, object = button })
		end
	end

	self.exportBox = create("TextBox", { text = "", label = "Diagnostics Export", placeholder = "Diagnostics export" })
	create("Button", {
		text = "Export Errors",
		label = "Export Errors",
		callback = function()
			return self:ShowExport("errors")
		end,
	})
	create("Button", {
		text = "Export Logs",
		label = "Export Logs",
		callback = function()
			return self:ShowExport("log")
		end,
	})

	if hasMethod(config, "Subscribe") then
		local okDebug, debugConnection = pcall(config.Subscribe, config, "settings.debug", function(value)
			setText(self.debugLabel, "Debug Mode: " .. (value == true and "On" or "Off"))
		end)
		if okDebug then
			table.insert(self.subscriptions, debugConnection)
		end
		local okLevel, levelConnection = pcall(config.Subscribe, config, "settings.logLevel", function(value)
			self:Refresh()
			return value
		end)
		if okLevel then
			table.insert(self.subscriptions, levelConnection)
		end
	end
	self:Refresh()

	function self:GetUIObjects()
		return table.move(self.uiObjects, 1, #self.uiObjects, 1, {})
	end

	function self:Destroy()
		for _, object in ipairs(self.uiObjects) do
			if hasMethod(object, "Destroy") then
				pcall(object.Destroy, object)
			end
		end
		for _, connection in ipairs(self.subscriptions) do
			if hasMethod(connection, "Disconnect") then
				pcall(connection.Disconnect, connection)
			end
		end
		table.clear(self.uiObjects)
		table.clear(self.buttons)
		table.clear(self.subscriptions)
		self.context = nil
		self.destroyed = true
		return true
	end

	return self
end

DebugSettings.LEVELS = LEVELS

return DebugSettings
