local MovementHUD = require(script.Parent.MovementHUD)
local InputSettings = require(script.Parent.InputSettings)

local Movement = {}

local MODULE_NAME = "Movement"
local current = {
	context = nil,
	config = nil,
	scope = nil,
	hud = nil,
	input = nil,
	uiObjects = {},
	labels = {},
	guideLabels = {},
	toggles = {},
	subscriptions = {},
	frameConnection = nil,
	enabled = false,
	initialised = false,
	destroyed = false,
	frames = 0,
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

local function trackConnection(context, connection)
	if connection ~= nil and hasMethod(context and context.cleanup, "TrackConnection") then
		pcall(context.cleanup.TrackConnection, context.cleanup, MODULE_NAME, connection)
	end
end

local function createScope(context)
	local events = context and context.events
	if hasMethod(events, "ForModule") then
		local ok, scope = pcall(events.ForModule, events, MODULE_NAME)
		if ok and type(scope) == "table" then
			return scope
		end
	end
	local connections = {}
	return {
		Connect = function(signal, callback)
			if not hasMethod(signal, "Connect") then
				return nil
			end
			local ok, connection = pcall(signal.Connect, signal, callback)
			if not ok or not hasMethod(connection, "Disconnect") then
				return nil
			end
			table.insert(connections, connection)
			return connection
		end,
		DisconnectAll = function()
			for _, connection in ipairs(connections) do
				pcall(connection.Disconnect, connection)
			end
			table.clear(connections)
			return true
		end,
		Count = function()
			return #connections
		end,
	}
end

local function connect(scope, signal, callback, settings)
	if scope == nil or not hasMethod(scope, "Connect") or not hasMethod(signal, "Connect") then
		return nil
	end
	local ok, connection = pcall(scope.Connect, scope, signal, callback, settings)
	if not ok then
		return nil
	end
	return connection
end

local function getFrameSignal(runService)
	if runService == nil then
		return nil, false
	end
	if hasMethod(runService.Heartbeat, "Connect") then
		return runService.Heartbeat, true
	end
	if hasMethod(runService.Stepped, "Connect") then
		return runService.Stepped, false
	end
	return nil, false
end

local function createComponent(context, kind, parent, opts)
	local components = context and context.ui and context.ui.components
	if not hasMethod(components, kind) then
		return nil
	end
	local ok, object = pcall(components[kind], components, parent, opts)
	if not ok then
		return nil
	end
	table.insert(current.uiObjects, object)
	return object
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

local function setVisible(object, visible)
	if hasMethod(object, "SetVisible") then
		pcall(object.SetVisible, object, visible)
	end
end

local function formatVector(value)
	if value == nil then
		return "N/A"
	end
	local ok, text = pcall(tostring, value)
	if ok then
		return text
	end
	return "N/A"
end

local function updateVisibility()
	local showHud = configGet(current.config, "movement.showHud", false) == true
	local showGuide = configGet(current.config, "movement.showInputGuide", false) == true
	for _, object in pairs(current.labels) do
		setVisible(object, showHud)
	end
	for _, object in ipairs(current.guideLabels) do
		setVisible(object, showGuide)
	end
end

local function updateHUD()
	local data = current.hud ~= nil and current.hud:Sample() or {}
	setText(current.labels.walkSpeed, "WalkSpeed: " .. (type(data.walkSpeed) == "number" and tostring(data.walkSpeed) or "N/A"))
	setText(current.labels.jumpPower, "JumpPower: " .. (type(data.jumpPower) == "number" and tostring(data.jumpPower) or "N/A"))
	setText(current.labels.position, "Position: " .. formatVector(data.position))
	setText(current.labels.velocity, "Velocity: " .. formatVector(data.velocity))
	setText(current.labels.availability, "Humanoid: " .. (data.humanoidAvailable and "Detected" or "N/A"))
end

local function makeToggle(context, parent, spec)
	local config = context and context.config
	local value = configGet(config, spec.path, false) == true
	local factory = context and context.ui and context.ui.toggle
	local opts = {
		label = spec.label,
		description = spec.description,
		text = spec.label,
		value = value,
		theme = context and context.ui and context.ui.theme,
		onChange = function(nextValue)
			return configSet(config, spec.path, nextValue == true)
		end,
	}
	if type(factory) == "table" and hasMethod(factory, "new") then
		local ok, object = pcall(factory.new, factory, parent, opts)
		if ok and object ~= nil then
			table.insert(current.uiObjects, object)
			table.insert(current.toggles, object)
			return object
		end
	elseif type(factory) == "function" then
		local ok, object = pcall(factory, parent, opts)
		if ok and object ~= nil then
			table.insert(current.uiObjects, object)
			table.insert(current.toggles, object)
			return object
		end
	end
	local button = createComponent(context, "Button", parent, {
		text = spec.label .. ": " .. (value and "On" or "Off"),
		label = spec.label,
		callback = function()
			local nextValue = configGet(config, spec.path, false) ~= true
			configSet(config, spec.path, nextValue)
			setText(button, spec.label .. ": " .. (nextValue and "On" or "Off"))
			return nextValue
		end,
	})
	if button ~= nil and hasMethod(button, "SetCallback") then
		pcall(button.SetCallback, button, function()
			local nextValue = configGet(config, spec.path, false) ~= true
			configSet(config, spec.path, nextValue)
			setText(button, spec.label .. ": " .. (nextValue and "On" or "Off"))
			updateVisibility()
			return nextValue
		end)
	end
	return button
end

local function buildUI(context)
	local window = context and context.ui and context.ui.window
	if not hasMethod(window, "GetContentFrame") then
		return
	end
	local ok, frame = pcall(window.GetContentFrame, window, "movement")
	if not ok or frame == nil then
		return
	end
	createComponent(context, "Section", frame, { title = "Movement", description = "Read-only movement information", text = "Movement" })
	current.labels.walkSpeed = createComponent(context, "StatTile", frame, { title = "WalkSpeed", label = "WalkSpeed", text = "WalkSpeed: N/A", value = "N/A" })
	current.labels.jumpPower = createComponent(context, "StatTile", frame, { title = "JumpPower", label = "JumpPower", text = "JumpPower: N/A", value = "N/A" })
	current.labels.position = createComponent(context, "Label", frame, { text = "Position: N/A", label = "Position: N/A" })
	current.labels.velocity = createComponent(context, "Label", frame, { text = "Velocity: N/A", label = "Velocity: N/A" })
	current.labels.availability = createComponent(context, "Label", frame, { text = "Humanoid: N/A", label = "Humanoid: N/A" })

	local input = current.input
	if input ~= nil then
		for _, entry in ipairs(input:GetToggles()) do
			makeToggle(context, frame, entry)
		end
		for _, line in ipairs(input:GetGuide()) do
			table.insert(current.guideLabels, createComponent(context, "Label", frame, { text = line, label = line }) or {})
		end
	end
	updateVisibility()
	updateHUD()
end

function Movement:Init(context)
	if current.initialised and not current.destroyed then
		return true
	end
	if type(context) ~= "table" then
		return false, "context is required"
	end
	current.context = context
	current.config = context.config
	current.scope = createScope(context)
	current.hud = MovementHUD.new(context, {})
	current.input = InputSettings.new(context, {})
	current.initialised = true
	current.destroyed = false
	buildUI(context)

	if hasMethod(current.config, "Subscribe") then
		for _, path in ipairs({ "movement.showHud", "movement.showInputGuide" }) do
			local ok, subscription = pcall(current.config.Subscribe, current.config, path, updateVisibility)
			if ok then
				table.insert(current.subscriptions, subscription)
				trackConnection(context, subscription)
			end
		end
	end
	return true
end

function Movement:Enable()
	if current.destroyed then
		return false, "module is destroyed"
	end
	if current.enabled then
		return true
	end
	current.enabled = true
	local services = current.context and current.context.services
	local signal, isHeartbeat = getFrameSignal(services and services.RunService)
	current.frameConnection = connect(current.scope, signal, function(a, b)
		current.frames += 1
		if current.frames % 5 == 0 then
			updateHUD()
		end
	end, { key = "frame", tag = "MovementFrame" })
	updateHUD()
	return true
end

function Movement:Disable()
	if not current.enabled then
		return true
	end
	current.enabled = false
	if current.frameConnection ~= nil and hasMethod(current.frameConnection, "Disconnect") then
		pcall(current.frameConnection.Disconnect, current.frameConnection)
	end
	current.frameConnection = nil
	if current.scope ~= nil and hasMethod(current.scope, "DisconnectAll") then
		pcall(current.scope.DisconnectAll, current.scope)
	end
	return true
end

function Movement:Destroy()
	if current.destroyed then
		return true
	end
	Movement:Disable()
	for _, subscription in ipairs(current.subscriptions) do
		if hasMethod(subscription, "Disconnect") then
			pcall(subscription.Disconnect, subscription)
		end
	end
	table.clear(current.subscriptions)
	for _, object in ipairs(current.uiObjects) do
		if hasMethod(object, "Destroy") then
			pcall(object.Destroy, object)
		end
	end
	table.clear(current.uiObjects)
	table.clear(current.labels)
	table.clear(current.guideLabels)
	table.clear(current.toggles)
	if current.hud ~= nil then
		pcall(current.hud.Destroy, current.hud)
	end
	if current.input ~= nil then
		pcall(current.input.Destroy, current.input)
	end
	if hasMethod(current.context and current.context.cleanup, "CleanupModule") then
		pcall(current.context.cleanup.CleanupModule, current.context.cleanup, MODULE_NAME)
	end
	current.hud = nil
	current.input = nil
	current.scope = nil
	current.config = nil
	current.context = nil
	current.destroyed = true
	return true
end

function Movement:GetStatus()
	local data = current.hud ~= nil and current.hud:GetData() or {}
	return {
		name = MODULE_NAME,
		enabled = current.enabled,
		initialised = current.initialised,
		destroyed = current.destroyed,
		walkSpeed = data.walkSpeed,
		jumpPower = data.jumpPower,
		humanoidAvailable = data.humanoidAvailable == true,
		showHud = configGet(current.config, "movement.showHud", false) == true,
		showInputGuide = configGet(current.config, "movement.showInputGuide", false) == true,
	}
end

return Movement
