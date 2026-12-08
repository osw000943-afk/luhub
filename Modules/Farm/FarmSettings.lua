local FarmSettings = {}

local function callMethod(object, method, ...)
	if type(object) ~= "table" or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function makeComponent(context, kind, parent, opts)
	local ui = type(context) == "table" and context.ui or nil
	if type(ui) ~= "table" or type(ui.components) ~= "table" or parent == nil then
		return nil
	end
	local factory = ui.components[kind]
	if type(factory) ~= "function" then
		return nil
	end
	local ok, object = pcall(factory, parent, opts)
	if not ok or object == nil then
		return nil
	end
	return object
end

local function configValue(context, path)
	local config = type(context) == "table" and context.config or nil
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(config.Get, config, path)
	if ok then
		return value
	end
	return nil
end

local function configSet(context, path, value)
	local config = type(context) == "table" and context.config or nil
	if type(config) ~= "table" or type(config.Set) ~= "function" then
		return false
	end
	return pcall(config.Set, config, path, value)
end

local function findFactory(context, names)
	local ui = type(context) == "table" and context.ui or nil
	if type(ui) ~= "table" then
		return nil
	end
	for _, name in ipairs(names) do
		local candidate = ui[name]
		if type(candidate) == "function" then
			return candidate
		end
		if type(candidate) == "table" and type(candidate.new) == "function" then
			return candidate.new
		end
	end
	if type(ui.components) == "table" then
		for _, name in ipairs(names) do
			local candidate = ui.components[name]
			if type(candidate) == "function" then
				return candidate
			end
			if type(candidate) == "table" and type(candidate.new) == "function" then
				return candidate.new
			end
		end
	end
	return nil
end

local controlBuilders = {
	Toggle = {
		function()
			return require(script.Parent.Parent.Parent.UI.Toggle)
		end,
		function()
			return require(script.Parent.Parent.UI.Toggle)
		end,
	},
	Slider = {
		function()
			return require(script.Parent.Parent.Parent.UI.Slider)
		end,
		function()
			return require(script.Parent.Parent.UI.Slider)
		end,
	},
}

local function requireControl(primary)
	for _, builder in ipairs(controlBuilders[primary] or {}) do
		local ok, module = pcall(builder)
		if ok and type(module) == "table" and type(module.new) == "function" then
			return module.new
		end
	end
	return nil
end

local function buildControl(context, parent, kind, opts, names)
	local factory = findFactory(context, names)
	if factory == nil then
		factory = requireControl(kind)
	end
	if factory == nil then
		return nil
	end
	local ok, object = pcall(factory, parent, opts)
	if ok and type(object) == "table" then
		return object
	end
	return nil
end

function FarmSettings.new(context, parent, opts)
	opts = opts or {}
	local objects = {}
	local controls = {}
	local function remember(object)
		if object ~= nil then
			table.insert(objects, object)
		end
		return object
	end

	local section = remember(makeComponent(context, "Section", parent, {
		title = "Farm Settings",
		Title = "Farm Settings",
	}))

	local autoRefresh = configValue(context, "farm.autoRefresh")
	local refreshInterval = configValue(context, "farm.refreshInterval")
	local showUnverified = configValue(context, "farm.showUnverified")

	local autoToggle = remember(buildControl(context, parent, "Toggle", {
		label = "Auto refresh",
		Label = "Auto refresh",
		description = "Refresh farm data on a timer",
		Description = "Refresh farm data on a timer",
		value = autoRefresh == true,
		Value = autoRefresh == true,
		onChange = function(state)
			configSet(context, "farm.autoRefresh", state == true)
		end,
	}, { "Toggle", "toggle", "Toggles" }))
	if autoToggle == nil then
		local label = remember(makeComponent(context, "Label", parent, {
			text = "Auto refresh: " .. tostring(autoRefresh == true),
			Text = "Auto refresh: " .. tostring(autoRefresh == true),
		}))
		table.insert(controls, { kind = "toggle", path = "farm.autoRefresh", object = label })
	else
		table.insert(controls, { kind = "toggle", path = "farm.autoRefresh", object = autoToggle })
	end

	local unverifiedToggle = remember(buildControl(context, parent, "Toggle", {
		label = "Show unverified records",
		Label = "Show unverified records",
		description = "Display records that are not verified",
		Description = "Display records that are not verified",
		value = showUnverified == true,
		Value = showUnverified == true,
		onChange = function(state)
			configSet(context, "farm.showUnverified", state == true)
		end,
	}, { "Toggle", "toggle", "Toggles" }))
	if unverifiedToggle == nil then
		local label = remember(makeComponent(context, "Label", parent, {
			text = "Show unverified records: " .. tostring(showUnverified == true),
			Text = "Show unverified records: " .. tostring(showUnverified == true),
		}))
		table.insert(controls, { kind = "toggle", path = "farm.showUnverified", object = label })
	else
		table.insert(controls, { kind = "toggle", path = "farm.showUnverified", object = unverifiedToggle })
	end

	local intervalSlider = remember(buildControl(context, parent, "Slider", {
		label = "Refresh interval (s)",
		Label = "Refresh interval (s)",
		min = 1,
		Min = 1,
		max = 300,
		Max = 300,
		step = 1,
		Step = 1,
		value = type(refreshInterval) == "number" and refreshInterval or 15,
		Value = type(refreshInterval) == "number" and refreshInterval or 15,
		onChange = function(value)
			if type(value) == "number" and value == value then
				configSet(context, "farm.refreshInterval", math.max(1, math.min(300, math.floor(value))))
			end
		end,
	}, { "Slider", "slider", "Sliders" }))
	if intervalSlider == nil then
		local label = remember(makeComponent(context, "Label", parent, {
			text = "Refresh interval: " .. tostring(refreshInterval or "N/A"),
			Text = "Refresh interval: " .. tostring(refreshInterval or "N/A"),
		}))
		table.insert(controls, { kind = "slider", path = "farm.refreshInterval", object = label })
	else
		table.insert(controls, { kind = "slider", path = "farm.refreshInterval", object = intervalSlider })
	end

	local notesBox = remember(makeComponent(context, "TextBox", parent, {
		placeholder = "Personal farming notes",
		PlaceholderText = "Personal farming notes",
		text = type(configValue(context, "farm.notes")) == "string" and configValue(context, "farm.notes") or "",
		Text = "",
	}))
	if notesBox ~= nil then
		callMethod(notesBox, "SetCallback", function(text)
			if type(text) == "string" then
				configSet(context, "farm.notes", text)
			end
		end)
	end

	local self = {}

	function self:Refresh()
		for _, control in ipairs(controls) do
			local value = configValue(context, control.path)
			if control.kind == "toggle" then
				callMethod(control.object, "SetState", value == true)
				callMethod(control.object, "SetText", control.path .. ": " .. tostring(value == true))
			elseif control.kind == "slider" and type(value) == "number" then
				callMethod(control.object, "SetValue", value)
				callMethod(control.object, "SetText", control.path .. ": " .. tostring(value))
			end
		end
		local notes = configValue(context, "farm.notes")
		if type(notes) == "string" then
			callMethod(notesBox, "SetText", notes)
		end
	end

	function self:GetInstance()
		return section
	end

	function self:GetStatus()
		return {
			controls = #controls,
			hasNotes = notesBox ~= nil,
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			callMethod(objects[index], "Destroy")
		end
		objects = {}
		controls = {}
		notesBox = nil
	end

	self:Refresh()
	return self
end

return FarmSettings
