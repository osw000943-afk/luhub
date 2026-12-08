local PvP = {}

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

local CombatHUD = requireSibling("CombatHUD")
local HealthMonitor = requireSibling("HealthMonitor")
local CooldownTracker = requireSibling("CooldownTracker")
local Crosshair = requireSibling("Crosshair")
local CombatStats = requireSibling("CombatStats")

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

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return { xScale = xScale, xOffset = xOffset, yScale = yScale, yOffset = yOffset }
end

local function makeInstance(className, props, parent)
	local constructor = type(Instance) == "table" and Instance.new or nil
	if type(constructor) ~= "function" then
		return nil
	end
	local ok, instance = pcall(constructor, className)
	if not ok or instance == nil then
		return nil
	end
	for key, value in pairs(props or {}) do
		if value ~= nil then
			pcall(function()
				instance[key] = value
			end)
		end
	end
	if parent ~= nil then
		pcall(function()
			instance.Parent = parent
		end)
	end
	return instance
end

local function readConfig(context, path, fallback)
	local value = call(context and context.config, "Get", path, fallback)
	return value == nil and fallback or value
end

local function themeColor(context, name, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(name) == "string" then
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local state = {
	context = nil,
	enabled = false,
	initialised = false,
	destroyed = false,
	root = nil,
	title = nil,
	monitor = nil,
	hud = nil,
	cooldowns = nil,
	crosshair = nil,
	stats = nil,
	heartbeat = nil,
	configSubscription = nil,
	monitorSubscription = nil,
}

local function moduleBus()
	return call(state.context and state.context.events, "ForModule", "PvP")
end

local function track(connection)
	if connection ~= nil then
		call(state.context and state.context.cleanup, "TrackConnection", "PvP", connection)
	end
	return connection
end

local function connect(signal, callback)
	if signal == nil then
		return nil
	end
	local bus = moduleBus()
	if bus == nil then
		return nil
	end
	return track(call(bus, "Connect", signal, callback))
end

local function runSignal()
	local services = state.context and state.context.services
	local runService = services and services.RunService
	if runService == nil then
		return nil
	end
	return runService.Heartbeat or runService.RenderStepped or runService.Stepped
end

local function disconnect(entry)
	if entry == nil then
		return
	end
	call(entry, "Disconnect")
end

local function newText(parent, text, name)
	local components = state.context and state.context.ui and state.context.ui.components
	if type(components) == "table" and type(components.Label) == "function" then
		local ok, object = pcall(components.Label, components, parent, { text = text, Text = text, name = name })
		if ok and object ~= nil then
			return object
		end
	end
	return makeInstance("TextLabel", {
		Name = name or "Label",
		Size = udim2(1, 0, 0, 24),
		BackgroundTransparency = 1,
		Text = text or "",
		TextColor3 = themeColor(state.context, "Text"),
		TextSize = 15,
	}, parent)
end

local function destroyView(view)
	if view == nil then
		return
	end
	if type(view) == "table" and type(view.Destroy) == "function" then
		call(view, "Destroy")
	else
		pcall(function()
			view:Destroy()
		end)
	end
end

local function buildUI()
	if state.root ~= nil then
		return true
	end
	local frame = call(state.context and state.context.ui and state.context.ui.window, "GetContentFrame", "pvp")
	if frame == nil then
		return false
	end
	state.root = makeInstance("Frame", {
		Name = "PvPDashboard",
		Size = udim2(1, -32, 1, -32),
		Position = udim2(0, 16, 0, 16),
		BackgroundTransparency = 1,
	}, frame)
	if state.root == nil then
		return false
	end
	state.title = newText(state.root, "Combat dashboard - informational only", "PvPTitle")
	state.monitor = HealthMonitor.new(state.context)
	state.hud = CombatHUD.new(state.context, state.root, state.monitor)
	state.cooldowns = CooldownTracker.new(state.context, state.root, { autoTick = false })
	state.crosshair = Crosshair.new(state.context)
	state.stats = CombatStats.new(state.context, state.monitor)
	call(state.monitor, "Init", state.context)
	call(state.hud, "Init", state.context)
	call(state.cooldowns, "Init", state.context)
	call(state.crosshair, "Init", state.context)
	call(state.stats, "Init", state.context)
	state.monitorSubscription = state.monitor:Subscribe(function(snapshot, delta)
		call(state.stats, "Observe", snapshot, delta)
		call(state.hud, "Update", snapshot)
	end)
	track(state.monitorSubscription)
	return true
end

local function applyConfig()
	if state.hud ~= nil then
		state.hud:SetVisible(state.enabled and readConfig(state.context, "pvp.showHud", false) == true)
	end
	if state.cooldowns ~= nil then
		state.cooldowns:SetVisible(state.enabled and readConfig(state.context, "pvp.showCooldowns", true) == true)
	end
	if state.crosshair ~= nil then
		state.crosshair:SetEnabled(readConfig(state.context, "pvp.showCrosshair", false) == true)
	end
end

function PvP.Init(context)
	if type(context) ~= "table" then
		return false, "context must be a table"
	end
	if state.initialised and not state.destroyed then
		return true
	end
	state.destroyed = false
	state.enabled = false
	state.context = context
	buildUI()
	state.configSubscription = track(call(context.config, "Subscribe", "pvp", applyConfig))
	if context.signals ~= nil and type(context.signals.ConfigChanged) == "table" then
		track(connect(context.signals.ConfigChanged, applyConfig))
	end
	applyConfig()
	state.initialised = true
	return true
end

function PvP.Enable()
	if state.destroyed then
		return false, "module destroyed"
	end
	if not state.initialised then
		local ok, err = PvP.Init(state.context)
		if not ok then
			return false, err
		end
	end
	if state.enabled then
		return true
	end
	buildUI()
	state.enabled = true
	call(state.monitor, "Enable")
	call(state.stats, "Enable")
	call(state.hud, "Enable")
	call(state.cooldowns, "Enable")
	call(state.crosshair, "Enable")
	state.heartbeat = connect(runSignal(), function()
		call(state.hud, "Update")
		call(state.cooldowns, "Update")
	end)
	applyConfig()
	return true
end

function PvP.Disable()
	if not state.enabled then
		return true
	end
	state.enabled = false
	disconnect(state.heartbeat)
	state.heartbeat = nil
	call(state.monitor, "Disable")
	call(state.stats, "Disable")
	call(state.hud, "Disable")
	call(state.cooldowns, "Disable")
	call(state.crosshair, "Disable")
	call(state.crosshair, "Hide")
	applyConfig()
	return true
end

function PvP.Destroy()
	PvP.Disable()
	disconnect(state.configSubscription)
	state.configSubscription = nil
	disconnect(state.monitorSubscription)
	state.monitorSubscription = nil
	for _, name in ipairs({ "monitor", "stats", "hud", "cooldowns", "crosshair" }) do
		local component = state[name]
		if component ~= nil then
			call(component, "Destroy")
		end
		state[name] = nil
	end
	destroyView(state.title)
	state.title = nil
	destroyView(state.root)
	state.root = nil
	local bus = moduleBus()
	if bus ~= nil then
		call(bus, "DisconnectAll")
	end
	call(state.context and state.context.cleanup, "CleanupModule", "PvP")
	state.destroyed = true
	state.initialised = false
	return true
end

function PvP.GetStatus()
	local stats = state.stats and call(state.stats, "GetStats") or nil
	return {
		name = "PvP",
		enabled = state.enabled,
		initialised = state.initialised,
		destroyed = state.destroyed,
		details = {
			health = state.monitor and call(state.monitor, "GetSnapshot") or nil,
			stats = stats,
			cooldowns = state.cooldowns and call(state.cooldowns, "GetStatus") or nil,
			crosshair = state.crosshair and call(state.crosshair, "GetStatus") or nil,
			hud = state.hud and call(state.hud, "GetStatus") or nil,
			showHud = readConfig(state.context, "pvp.showHud", false),
			showCrosshair = readConfig(state.context, "pvp.showCrosshair", false),
		},
	}
end

function PvP.TrackCooldown(name, seconds, options)
	if state.cooldowns == nil then
		return nil, "module not initialised"
	end
	return state.cooldowns:Track(name, seconds, options)
end

function PvP.GetCooldowns()
	if state.cooldowns == nil then
		return {}
	end
	return state.cooldowns:GetAll()
end

function PvP.GetStats()
	return state.stats and state.stats:GetStats() or { damageTaken = 0, healing = 0, samples = 0 }
end

return PvP
