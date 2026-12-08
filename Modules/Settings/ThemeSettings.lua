local ThemeSettings = {}

local THEMES = { "Purple Premium", "Midnight", "Cyber Blue", "Crimson" }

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
	elseif hasMethod(object, "SetBody") then
		pcall(object.SetBody, object, text)
	end
end

function ThemeSettings.new(first, second)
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

	function self:GetThemes()
		return table.move(THEMES, 1, #THEMES, 1, {})
	end

	function self:GetCurrentTheme()
		return configGet(config, "ui.theme", THEMES[1])
	end

	function self:SetTheme(name)
		if self.destroyed then
			return false, "destroyed"
		end
		if type(name) ~= "string" or table.find(THEMES, name) == nil then
			return false, "unknown theme: " .. tostring(name)
		end
		local theme = ui and ui.theme
		if hasMethod(theme, "SetTheme") then
			local ok, applied, detail = pcall(theme.SetTheme, theme, name)
			if not ok then
				return false, tostring(applied)
			elseif applied == false then
				return false, tostring(detail or "theme could not be persisted")
			end
			self:Refresh()
			return true, name
		end
		local saved, saveError = configSet(config, "ui.theme", name)
		if not saved then
			return false, saveError
		end
		self:Refresh()
		return true, name
	end

	function self:Refresh()
		local current = self:GetCurrentTheme()
		for _, entry in ipairs(self.buttons) do
			if hasMethod(entry.object, "SetActive") then
				pcall(entry.object.SetActive, entry.object, entry.name == current)
			end
			if hasMethod(entry.object, "SetText") then
				pcall(entry.object.SetText, entry.object, entry.name == current and entry.name .. " (Active)" or entry.name)
			end
		end
		return current
	end

	create("Section", { title = "Theme", description = "Select a colour theme", text = "Theme" })
	for _, name in ipairs(THEMES) do
		local button = create("Button", {
			text = name,
			label = name,
			callback = function()
				return self:SetTheme(name)
			end,
			onclick = function()
				return self:SetTheme(name)
			end,
		})
		if button ~= nil then
			if hasMethod(button, "SetCallback") then
				pcall(button.SetCallback, button, function()
					return self:SetTheme(name)
				end)
			end
			table.insert(self.buttons, { name = name, object = button })
		end
	end
	local label = create("Label", { text = "Current Theme: " .. tostring(self:GetCurrentTheme()), label = "Current Theme" })
	if hasMethod(config, "Subscribe") then
		local ok, connection = pcall(config.Subscribe, config, "ui.theme", function(value)
			setText(label, "Current Theme: " .. tostring(value))
			self:Refresh()
		end)
		if ok then
			table.insert(self.subscriptions, connection)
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

ThemeSettings.THEMES = THEMES

return ThemeSettings
