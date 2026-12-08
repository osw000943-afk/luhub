local Visuals = {}

local function getChild(node, key)
	if node == nil then
		return nil
	end
	if type(node) == "table" then
		return node[key]
	end
	return nil
end

local function findNode(name, depth)
	local node = script
	for _ = 1, depth or 6 do
		if node == nil then
			break
		end
		local found = getChild(node, name)
		if found ~= nil then
			return found
		end
		node = getChild(node, "Parent")
	end
	return nil
end

local function requireNode(node)
	if node == nil then
		return nil
	end
	local ok, result = pcall(require, node)
	if ok then
		return result
	end
	return nil
end

local function requireSibling(name)
	return requireNode(findNode(name, 3))
end

local HealthHUD = requireSibling("HealthHUD")
local NPCInformation = requireSibling("NPCInformation")
local QuestMarkers = requireSibling("QuestMarkers")
local CustomCrosshair = requireSibling("CustomCrosshair")

local function call(object, method, ...)
	if object == nil or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local CONSTRUCTORS = {
	HealthHUD = HealthHUD,
	NPCInformation = NPCInformation,
	QuestMarkers = QuestMarkers,
	CustomCrosshair = CustomCrosshair,
}

local FLAGS = {
	HealthHUD = "showHealthHud",
	NPCInformation = "showNpcInformation",
	QuestMarkers = "showQuestMarkers",
	CustomCrosshair = "showCrosshair",
}

local ORDER = { "HealthHUD", "NPCInformation", "QuestMarkers", "CustomCrosshair" }

local state = {
	context = nil,
	enabled = false,
	initialised = false,
	destroyed = false,
	root = nil,
	components = {},
	configSubscription = nil,
	signalConnection = nil,
	values = {},
}

local function readConfig(path, fallback)
	local value = call(state.context and state.context.config, "Get", path, fallback)
	return value == nil and fallback or value
end

local function snapshot()
	return {
		size = tonumber(readConfig("visuals.size", 1)) or 1,
		position = readConfig("visuals.position", "TopLeft"),
		transparency = tonumber(readConfig("visuals.transparency", 0.1)) or 0.1,
		color = readConfig("visuals.color", "Accent"),
		textScale = tonumber(readConfig("visuals.textScale", 1)) or 1,
	}
end

local function componentConfig(name)
	local cfg = snapshot()
	cfg.context = state.context
	cfg.visible = readConfig("visuals." .. FLAGS[name], false) == true and state.enabled
	return cfg
end

local function ensure(name)
	if state.components[name] ~= nil then
		return state.components[name]
	end
	local constructor = CONSTRUCTORS[name]
	if type(constructor) ~= "table" or type(constructor.new) ~= "function" then
		return nil
	end
	local parent = state.root or call(state.context and state.context.ui and state.context.ui.window, "GetContentFrame", "visuals")
	local component = constructor.new(state.context, parent, componentConfig(name))
	if component == nil then
		return nil
	end
	call(component, "Init", state.context)
	state.components[name] = component
	return component
end

local function applyConfig()
	for _, name in ipairs(ORDER) do
		local enabled = readConfig("visuals." .. FLAGS[name], false) == true
		local component = state.components[name]
		if component == nil then
			if enabled and state.enabled then
				component = ensure(name)
			end
		end
		if component ~= nil then
			call(component, "SetConfig", componentConfig(name))
			if state.enabled and enabled then
				call(component, "Show")
			else
				call(component, "Hide")
			end
			call(component, "Update")
		end
	end
end

local function track(connection)
	if connection ~= nil then
		call(state.context and state.context.cleanup, "TrackConnection", "Visuals", connection)
	end
	return connection
end

function Visuals.Init(context)
	if type(context) ~= "table" then
		return false, "context must be a table"
	end
	if state.initialised and not state.destroyed then
		return true
	end
	state.destroyed = false
	state.enabled = false
	state.context = context
	state.root = call(context.ui and context.ui.window, "GetContentFrame", "visuals")
	state.configSubscription = track(call(context.config, "Subscribe", "visuals", applyConfig))
	if context.events ~= nil then
		local bus = call(context.events, "ForModule", "Visuals")
		if context.signals ~= nil and type(context.signals.ConfigChanged) == "table" then
			state.signalConnection = track(call(bus, "Connect", context.signals.ConfigChanged, applyConfig))
		end
	end
	state.values = snapshot()
	state.initialised = true
	return true
end

function Visuals.Enable()
	if state.destroyed then
		return false, "module destroyed"
	end
	if not state.initialised then
		local ok, err = Visuals.Init(state.context)
		if not ok then
			return false, err
		end
	end
	if state.enabled then
		return true
	end
	state.enabled = true
	applyConfig()
	return true
end

function Visuals.Disable()
	if not state.enabled then
		return true
	end
	state.enabled = false
	for _, name in ipairs(ORDER) do
		call(state.components[name], "Hide")
	end
	return true
end

function Visuals.Destroy()
	Visuals.Disable()
	call(state.configSubscription, "Disconnect")
	state.configSubscription = nil
	call(state.signalConnection, "Disconnect")
	state.signalConnection = nil
	for _, name in ipairs(ORDER) do
		call(state.components[name], "Destroy")
		state.components[name] = nil
	end
	local bus = call(state.context and state.context.events, "ForModule", "Visuals")
	if bus ~= nil then
		call(bus, "DisconnectAll")
	end
	call(state.context and state.context.cleanup, "CleanupModule", "Visuals")
	state.root = nil
	state.values = {}
	state.destroyed = true
	state.initialised = false
	return true
end

function Visuals.GetStatus()
	local details = { enabled = state.enabled, values = snapshot() }
	for _, name in ipairs(ORDER) do
		details[name] = state.components[name] and call(state.components[name], "GetStatus") or { created = false }
	end
	return {
		name = "Visuals",
		enabled = state.enabled,
		initialised = state.initialised,
		destroyed = state.destroyed,
		details = details,
	}
end

function Visuals.GetComponent(name)
	return state.components[name]
end

function Visuals.GetComponents()
	return state.components
end

function Visuals.Refresh()
	applyConfig()
	return snapshot()
end

return Visuals
