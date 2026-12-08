local ServerInformation = require(script.Parent.ServerInformation)
local SessionInformation = require(script.Parent.SessionInformation)

local Server = {}

local MODULE_NAME = "Server"
local current = {
	context = nil,
	scope = nil,
	serverInfo = nil,
	sessionInfo = nil,
	uiObjects = {},
	labels = {},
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

local function refreshUI()
	local server = current.serverInfo ~= nil and current.serverInfo:GetData() or {}
	local session = current.sessionInfo ~= nil and current.sessionInfo:GetData() or {}
	setText(current.labels.jobId, "Job ID: " .. tostring(server.jobId or "N/A"))
	setText(current.labels.placeId, "Place ID: " .. tostring(server.placeId or "N/A"))
	setText(current.labels.ping, "Ping: " .. tostring(server.ping or "N/A"))
	setText(current.labels.playerCount, "Players: " .. tostring(server.playerCount or "N/A"))
	setText(current.labels.connection, "Connection: " .. tostring(server.connectionStatus or "N/A"))
	setText(current.labels.duration, "Session Time: " .. tostring(session.durationText or "N/A"))
	setText(current.labels.player, "Player: " .. tostring(session.playerName or "N/A"))
	setText(current.labels.userId, "User ID: " .. tostring(session.userId or "N/A"))
end

local function buildUI(context)
	local window = context and context.ui and context.ui.window
	if not hasMethod(window, "GetContentFrame") then
		return
	end
	local ok, frame = pcall(window.GetContentFrame, window, "server")
	if not ok or frame == nil then
		return
	end
	createComponent(context, "Section", frame, { title = "Server", description = "Read-only server and session information", text = "Server" })
	current.labels.jobId = createComponent(context, "Label", frame, { text = "Job ID: N/A", label = "Job ID" })
	current.labels.placeId = createComponent(context, "Label", frame, { text = "Place ID: N/A", label = "Place ID" })
	current.labels.ping = createComponent(context, "Label", frame, { text = "Ping: N/A", label = "Ping" })
	current.labels.playerCount = createComponent(context, "Label", frame, { text = "Players: N/A", label = "Players" })
	current.labels.connection = createComponent(context, "Label", frame, { text = "Connection: N/A", label = "Connection" })
	createComponent(context, "Section", frame, { title = "Session", description = "Current session details", text = "Session" })
	current.labels.duration = createComponent(context, "Label", frame, { text = "Session Time: N/A", label = "Session Time" })
	current.labels.player = createComponent(context, "Label", frame, { text = "Player: N/A", label = "Player" })
	current.labels.userId = createComponent(context, "Label", frame, { text = "User ID: N/A", label = "User ID" })
	refreshUI()
end

function Server:Init(context)
	if current.initialised and not current.destroyed then
		return true
	end
	if type(context) ~= "table" then
		return false, "context is required"
	end
	current.context = context
	current.scope = createScope(context)
	current.serverInfo = ServerInformation.new(context, {})
	current.sessionInfo = SessionInformation.new(context, {})
	current.initialised = true
	current.destroyed = false
	buildUI(context)
	return true
end

function Server:Enable()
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
		if current.frames % 30 == 0 then
			if current.serverInfo ~= nil then
				current.serverInfo:Refresh()
			end
			if current.sessionInfo ~= nil then
				current.sessionInfo:Refresh()
			end
			refreshUI()
		end
	end, { key = "frame", tag = "ServerFrame" })
	if current.serverInfo ~= nil then
		current.serverInfo:Refresh()
	end
	if current.sessionInfo ~= nil then
		current.sessionInfo:Refresh()
	end
	refreshUI()
	return true
end

function Server:Disable()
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

function Server:Destroy()
	if current.destroyed then
		return true
	end
	Server:Disable()
	for _, object in ipairs(current.uiObjects) do
		if hasMethod(object, "Destroy") then
			pcall(object.Destroy, object)
		end
	end
	table.clear(current.uiObjects)
	table.clear(current.labels)
	if current.serverInfo ~= nil then
		pcall(current.serverInfo.Destroy, current.serverInfo)
	end
	if current.sessionInfo ~= nil then
		pcall(current.sessionInfo.Destroy, current.sessionInfo)
	end
	if hasMethod(current.context and current.context.cleanup, "CleanupModule") then
		pcall(current.context.cleanup.CleanupModule, current.context.cleanup, MODULE_NAME)
	end
	current.serverInfo = nil
	current.sessionInfo = nil
	current.scope = nil
	current.context = nil
	current.destroyed = true
	return true
end

function Server:GetStatus()
	return {
		name = MODULE_NAME,
		enabled = current.enabled,
		initialised = current.initialised,
		destroyed = current.destroyed,
		server = current.serverInfo ~= nil and current.serverInfo:GetData() or nil,
		session = current.sessionInfo ~= nil and current.sessionInfo:GetData() or nil,
	}
end

return Server
