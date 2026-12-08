local FPSMonitor = require(script.Parent.FPSMonitor)
local PingMonitor = require(script.Parent.PingMonitor)
local MemoryMonitor = require(script.Parent.MemoryMonitor)
local GraphicsManager = require(script.Parent.GraphicsManager)
local Diagnostics = require(script.Parent.Diagnostics)

local Performance = {}

local MODULE_NAME = "Performance"
local current = {
	context = nil,
	config = nil,
	scope = nil,
	fps = nil,
	ping = nil,
	memory = nil,
	graphics = nil,
	diagnostics = nil,
	uiObjects = {},
	labels = {},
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
	local cleanup = context and context.cleanup
	if connection ~= nil and hasMethod(cleanup, "TrackConnection") then
		pcall(cleanup.TrackConnection, cleanup, MODULE_NAME, connection)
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
	local heartbeat = runService.Heartbeat
	if hasMethod(heartbeat, "Connect") then
		return heartbeat, true
	end
	local stepped = runService.Stepped
	if hasMethod(stepped, "Connect") then
		return stepped, false
	end
	return nil, false
end

local function setLabel(object, text)
	if object == nil then
		return
	end
	if hasMethod(object, "SetText") then
		pcall(object.SetText, object, text)
	elseif hasMethod(object, "SetValue") then
		pcall(object.SetValue, object, text)
	elseif hasMethod(object, "SetBody") then
		pcall(object.SetBody, object, text)
	end
end

local function formatNumber(value, decimals)
	if type(value) ~= "number" or value ~= value then
		return "N/A"
	end
	return string.format("%." .. tostring(decimals) .. "f", value)
end

local function destroyUI()
	for _, object in ipairs(current.uiObjects) do
		if hasMethod(object, "Destroy") then
			pcall(object.Destroy, object)
		end
	end
	table.clear(current.uiObjects)
	table.clear(current.labels)
end

local function applyPreset(name)
	if current.graphics == nil then
		return false
	end
	local ok, err = current.graphics:Apply(name)
	if not ok then
		local logger = current.context and current.context.logger
		if hasMethod(logger, "Warn") then
			pcall(logger.Warn, logger, "performance preset: " .. tostring(err))
		end
		return false
	end
	configSet(current.config, "performance.preset", name)
	return true
end

local function updateUI()
	if next(current.labels) == nil then
		return
	end
	local snapshot = Performance:GetSnapshot()
	setLabel(current.labels.fps, "FPS: " .. formatNumber(snapshot.fps, 0))
	setLabel(current.labels.frameTime, "Frame Time: " .. formatNumber(snapshot.frameTime, 2) .. " ms")
	setLabel(current.labels.ping, "Ping: " .. formatNumber(snapshot.ping, 0) .. (snapshot.ping and " ms" or ""))
	setLabel(current.labels.memory, "Memory: " .. (snapshot.memoryAvailable and formatNumber(snapshot.memory, 1) .. " KB" or "N/A"))
	setLabel(current.labels.preset, "Preset: " .. tostring(snapshot.preset or "N/A"))
	setLabel(current.labels.status, "Status: " .. (current.enabled and "Enabled" or "Disabled"))
end

local function buildUI(context)
	local objects = {}
	local labels = {}
	local window = context and context.ui and context.ui.window
	local components = context and context.ui and context.ui.components
	if not hasMethod(window, "GetContentFrame") then
		return objects, labels
	end
	local ok, frame = pcall(window.GetContentFrame, window, "performance")
	if not ok or frame == nil then
		return objects, labels
	end

	local function create(kind, opts)
		if not hasMethod(components, kind) then
			return nil
		end
		local created, object = pcall(components[kind], components, frame, opts)
		if not created then
			return nil
		end
		table.insert(objects, object)
		return object
	end

	create("Section", { title = "Performance", description = "Live runtime statistics and graphics presets", text = "Performance" })
	labels.fps = create("StatTile", { title = "FPS", label = "FPS", text = "FPS: N/A", value = "N/A" })
	labels.frameTime = create("StatTile", { title = "Frame Time", label = "Frame Time", text = "Frame Time: N/A", value = "N/A" })
	labels.ping = create("StatTile", { title = "Ping", label = "Ping", text = "Ping: N/A", value = "N/A" })
	labels.memory = create("StatTile", { title = "Memory", label = "Memory", text = "Memory: N/A", value = "N/A" })
	labels.status = create("Label", { text = "Status: Disabled", label = "Status: Disabled" })
	labels.preset = create("Label", { text = "Preset: N/A", label = "Preset: N/A" })
	for _, name in ipairs({ "Quality", "Balanced", "Performance", "Ultra Performance" }) do
		create("Button", {
			text = name,
			label = name,
			title = name,
			callback = function()
				return applyPreset(name)
			end,
			onclick = function()
				return applyPreset(name)
			end,
		})
	end
	create("Button", {
		text = "Refresh",
		label = "Refresh",
		callback = function()
			updateUI()
			return true
		end,
	})
	return objects, labels
end

local function subscribe(context)
	local config = context and context.config
	if not hasMethod(config, "Subscribe") then
		return
	end
	local okPreset, presetConnection = pcall(config.Subscribe, config, "performance.preset", function(value)
		if current.graphics ~= nil and value ~= current.graphics:GetPreset() then
			current.graphics:Apply(value)
		end
		updateUI()
	end)
	if okPreset then
		table.insert(current.subscriptions, presetConnection)
		trackConnection(context, presetConnection)
	end
	local okHistory, historyConnection = pcall(config.Subscribe, config, "performance.historySize", function(value)
		if current.fps ~= nil then
			current.fps:SetHistorySize(value)
		end
	end)
	if okHistory then
		table.insert(current.subscriptions, historyConnection)
		trackConnection(context, historyConnection)
	end
end

function Performance:Init(context)
	if current.initialised and not current.destroyed then
		return true
	end
	if type(context) ~= "table" then
		return false, "context is required"
	end
	current.context = context
	current.config = context.config
	current.scope = createScope(context)
	current.destroyed = false
	current.initialised = true
	current.fps = FPSMonitor.new(context, {})
	current.ping = PingMonitor.new(context, {})
	current.memory = MemoryMonitor.new(context, {})
	current.graphics = GraphicsManager.new(context, {})
	current.diagnostics = Diagnostics.new(context, {
		tab = "performance",
		fpsMonitor = current.fps,
		pingMonitor = current.ping,
		memoryMonitor = current.memory,
		graphics = current.graphics,
	})
	current.uiObjects, current.labels = buildUI(context)
	subscribe(context)
	updateUI()
	return true
end

function Performance:Enable()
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
		local dt = nil
		if isHeartbeat then
			dt = a
		else
			dt = type(b) == "number" and b or a
		end
		if current.fps ~= nil then
			current.fps:Sample(dt)
		end
		if current.ping ~= nil then
			current.ping:Sample()
		end
		if current.memory ~= nil then
			current.memory:Sample()
		end
		current.frames += 1
		updateUI()
		if current.diagnostics ~= nil and current.frames % 20 == 0 then
			current.diagnostics:Refresh()
		end
	end, { key = "frame", tag = "PerformanceFrame" })
	applyPreset(configGet(current.config, "performance.preset", "Balanced"))
	updateUI()
	return true
end

function Performance:Disable()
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
	if current.graphics ~= nil then
		current.graphics:Restore()
	end
	updateUI()
	return true
end

function Performance:Destroy()
	if current.destroyed then
		return true
	end
	Performance:Disable()
	for _, subscription in ipairs(current.subscriptions) do
		if hasMethod(subscription, "Disconnect") then
			pcall(subscription.Disconnect, subscription)
		end
	end
	table.clear(current.subscriptions)
	destroyUI()
	if current.diagnostics ~= nil then
		pcall(current.diagnostics.Destroy, current.diagnostics)
	end
	if current.graphics ~= nil then
		pcall(current.graphics.Destroy, current.graphics)
	end
	if current.fps ~= nil then
		pcall(current.fps.Destroy, current.fps)
	end
	if current.ping ~= nil then
		pcall(current.ping.Destroy, current.ping)
	end
	if current.memory ~= nil then
		pcall(current.memory.Destroy, current.memory)
	end
	local cleanup = current.context and current.context.cleanup
	if hasMethod(cleanup, "CleanupModule") then
		pcall(cleanup.CleanupModule, cleanup, MODULE_NAME)
	end
	current.fps = nil
	current.ping = nil
	current.memory = nil
	current.graphics = nil
	current.diagnostics = nil
	current.scope = nil
	current.config = nil
	current.context = nil
	current.destroyed = true
	current.initialised = true
	return true
end

function Performance:GetStatus()
	return {
		name = MODULE_NAME,
		enabled = current.enabled,
		initialised = current.initialised,
		destroyed = current.destroyed,
		fps = current.fps ~= nil and current.fps:GetFPS() or nil,
		frameTime = current.fps ~= nil and current.fps:GetFrameTime() or nil,
		ping = current.ping ~= nil and current.ping:GetPing() or nil,
		memory = current.memory ~= nil and current.memory:GetMemory() or nil,
		preset = current.graphics ~= nil and current.graphics:GetPreset() or nil,
		samples = current.fps ~= nil and current.fps:GetSamples() or 0,
	}
end

function Performance:GetSnapshot()
	return Diagnostics.BuildReport(current.context, {
		fpsMonitor = current.fps,
		pingMonitor = current.ping,
		memoryMonitor = current.memory,
		graphics = current.graphics,
	})
end

return Performance
