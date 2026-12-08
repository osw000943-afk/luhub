local General = {}

local NUMBERS = {
	{ path = "ui.scale", label = "UI Scale", min = 0.6, max = 1.8, step = 0.05 },
	{ path = "ui.animationSpeed", label = "Animation Speed", min = 0, max = 4, step = 0.1 },
	{ path = "notifications.duration", label = "Notification Duration", min = 0, max = 30, step = 1 },
}
local BOOLEANS = {
	{ path = "notifications.enabled", label = "Notifications", description = "Show in-game notifications." },
	{ path = "notifications.sound", label = "Notification Sounds", description = "Play a sound with notifications." },
	{ path = "settings.debug", label = "Debug Mode", description = "Enable diagnostic information." },
}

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

local function notify(context, kind, title, message)
	local notifications = context and context.notifications
	local method = kind == "Warning" and "Warn" or kind
	if hasMethod(notifications, method) then
		pcall(notifications[method], notifications, title, message)
	elseif hasMethod(notifications, "Show") then
		pcall(notifications.Show, notifications, kind, title, message)
	end
end

function General.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.uiObjects = {}
	self.sliders = {}
	self.toggles = {}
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

	local function subscribe(path, callback)
		if not hasMethod(config, "Subscribe") then
			return
		end
		local ok, connection = pcall(config.Subscribe, config, path, callback)
		if ok then
			table.insert(self.subscriptions, connection)
		end
	end

	local function confirmModal(title, message, onConfirm)
		local modal = ui and ui.modal
		if modal == nil then
			return false
		end
		local opts = {
			title = title,
			message = message,
			confirmText = "Reset",
			cancelText = "Cancel",
			destructive = true,
			onConfirm = onConfirm,
			theme = ui.theme,
		}
		if type(modal) == "table" and hasMethod(modal, "new") then
			local ok, instance = pcall(modal.new, modal, frame, opts)
			if ok and instance ~= nil then
				table.insert(self.uiObjects, instance)
				if hasMethod(instance, "SetCallback") then
					pcall(instance.SetCallback, instance, onConfirm)
				end
				if hasMethod(instance, "Show") then
					local shown = pcall(instance.Show, instance)
					return shown
				end
			end
		elseif hasMethod(modal, "Show") then
			if hasMethod(modal, "SetCallback") then
				pcall(modal.SetCallback, modal, onConfirm)
			end
			return pcall(modal.Show, modal, opts)
		elseif type(modal) == "function" then
			return pcall(modal, frame, opts)
		end
		return false
	end

	function self:GetBindings()
		local result = {}
		for _, spec in ipairs(NUMBERS) do
			table.insert(result, {
				kind = "number",
				path = spec.path,
				label = spec.label,
				min = spec.min,
				max = spec.max,
				step = spec.step,
				value = configGet(config, spec.path, spec.min),
			})
		end
		for _, spec in ipairs(BOOLEANS) do
			table.insert(result, {
				kind = "boolean",
				path = spec.path,
				label = spec.label,
				description = spec.description,
				value = configGet(config, spec.path, false) == true,
			})
		end
		return result
	end

	function self:Reset()
		if not hasMethod(config, "Reset") then
			return false, "config unavailable"
		end
		local ok, err = pcall(config.Reset, config)
		if not ok then
			return false, tostring(err)
		end
		self:Refresh()
		notify(context, "Info", "Settings reset", "Configuration was restored to defaults.")
		return true
	end

	function self:RequestReset()
		if configGet(config, "settings.confirmDestructive", true) == true then
			return confirmModal("Reset configuration?", "This restores every setting to its default value.", function()
				return self:Reset()
			end)
		end
		return self:Reset()
	end

	function self:Refresh()
		for _, entry in ipairs(self.sliders) do
			local value = configGet(config, entry.path, entry.min)
			if hasMethod(entry.object, "SetValue") then
				pcall(entry.object.SetValue, entry.object, value)
			else
				setText(entry.object, entry.label .. ": " .. tostring(value))
			end
		end
		for _, entry in ipairs(self.toggles) do
			local value = configGet(config, entry.path, false) == true
			if hasMethod(entry.object, "SetState") then
				pcall(entry.object.SetState, entry.object, value)
			elseif hasMethod(entry.object, "SetActive") then
				pcall(entry.object.SetActive, entry.object, value)
			else
				setText(entry.object, entry.label .. ": " .. (value and "On" or "Off"))
			end
		end
		return true
	end

	local function makeNumber(spec)
		local value = configGet(config, spec.path, spec.min)
		local opts = {
			label = spec.label,
			text = spec.label,
			min = spec.min,
			max = spec.max,
			step = spec.step,
			value = value,
			theme = ui and ui.theme,
			onChange = function(nextValue)
				configSet(config, spec.path, nextValue)
				return true
			end,
		}
		local factory = ui and ui.slider
		local object = nil
		if type(factory) == "table" and hasMethod(factory, "new") then
			local ok, created = pcall(factory.new, factory, frame, opts)
			if ok then
				object = created
			end
		elseif type(factory) == "function" then
			local ok, created = pcall(factory, frame, opts)
			if ok then
				object = created
			end
		end
		if object == nil then
			object = create("Button", {
				text = spec.label .. ": " .. tostring(value),
				label = spec.label,
				callback = function()
					local currentValue = configGet(config, spec.path, spec.min)
					if type(currentValue) ~= "number" then
						currentValue = spec.min
					end
					local nextValue = currentValue + spec.step
					if nextValue > spec.max then
						nextValue = spec.min
					end
					configSet(config, spec.path, nextValue)
					setText(object, spec.label .. ": " .. tostring(nextValue))
					return nextValue
				end,
			})
		end
		if object ~= nil then
			trackObject(object)
			table.insert(self.sliders, { path = spec.path, label = spec.label, min = spec.min, object = object })
			subscribe(spec.path, function(nextValue)
				if hasMethod(object, "SetValue") then
					pcall(object.SetValue, object, nextValue)
				else
					setText(object, spec.label .. ": " .. tostring(nextValue))
				end
			end)
		end
	end

	local function makeBoolean(spec)
		local value = configGet(config, spec.path, false) == true
		local opts = {
			label = spec.label,
			description = spec.description,
			text = spec.label,
			value = value,
			theme = ui and ui.theme,
			onChange = function(nextValue)
				configSet(config, spec.path, nextValue == true)
				return true
			end,
		}
		local factory = ui and ui.toggle
		local object = nil
		if type(factory) == "table" and hasMethod(factory, "new") then
			local ok, created = pcall(factory.new, factory, frame, opts)
			if ok then
				object = created
			end
		elseif type(factory) == "function" then
			local ok, created = pcall(factory, frame, opts)
			if ok then
				object = created
			end
		end
		if object == nil then
			object = create("Button", {
				text = spec.label .. ": " .. (value and "On" or "Off"),
				label = spec.label,
				callback = function()
					local nextValue = configGet(config, spec.path, false) ~= true
					configSet(config, spec.path, nextValue)
					setText(object, spec.label .. ": " .. (nextValue and "On" or "Off"))
					return nextValue
				end,
			})
			if object ~= nil and hasMethod(object, "SetCallback") then
				pcall(object.SetCallback, object, function()
					local nextValue = configGet(config, spec.path, false) ~= true
					configSet(config, spec.path, nextValue)
					setText(object, spec.label .. ": " .. (nextValue and "On" or "Off"))
					return nextValue
				end)
			end
		end
		if object ~= nil then
			trackObject(object)
			table.insert(self.toggles, { path = spec.path, label = spec.label, object = object })
			subscribe(spec.path, function(nextValue)
				setText(object, spec.label .. ": " .. (nextValue == true and "On" or "Off"))
			end)
		end
	end

	create("Section", { title = "General", description = "Interface and notification settings", text = "General" })
	for _, spec in ipairs(NUMBERS) do
		makeNumber(spec)
	end
	for _, spec in ipairs(BOOLEANS) do
		makeBoolean(spec)
	end
	create("Button", {
		text = "Reset Configuration",
		label = "Reset Configuration",
		destructive = true,
		callback = function()
			return self:RequestReset()
		end,
		onclick = function()
			return self:RequestReset()
		end,
	})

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
		table.clear(self.subscriptions)
		table.clear(self.sliders)
		table.clear(self.toggles)
		self.context = nil
		self.destroyed = true
		return true
	end

	return self
end

General.NUMBERS = NUMBERS
General.BOOLEANS = BOOLEANS

return General
