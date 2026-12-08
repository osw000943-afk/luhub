local PlayerCard = require(script.Parent.PlayerCard)
local StatsGrid = require(script.Parent.StatsGrid)
local Equipment = require(script.Parent.Equipment)
local SessionStats = require(script.Parent.SessionStats)

local Dashboard = {}

local moduleName = "Dashboard"
local NA = "N/A"
local initialized = false
local enabled = false
local destroyed = false
local contextRef = nil
local bus = nil
local playerData = nil
local card = nil
local grid = nil
local equipment = nil
local session = nil
local refreshButton = nil
local contentFrame = nil
local steppedConnection = nil
local configConnections = {}
local quickNavigationButtons = {}
local refreshCount = 0
local lastAutoRefresh = 0
local uiBuilt = false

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

local function makeComponent(kind, parent, opts)
	local ui = type(contextRef) == "table" and contextRef.ui or nil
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

local function themeColor(key)
	local ui = type(contextRef) == "table" and contextRef.ui or nil
	if type(ui) ~= "table" or type(ui.theme) ~= "table" or type(ui.theme.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(ui.theme.Get, ui.theme, key)
	if ok then
		return value
	end
	return nil
end

local function track(object)
	local cleanup = type(contextRef) == "table" and contextRef.cleanup or nil
	if type(cleanup) ~= "table" or type(cleanup.TrackInstance) ~= "function" then
		return false
	end
	if type(object) ~= "table" or type(object.Destroy) ~= "function" then
		return false
	end
	local ok = pcall(cleanup.TrackInstance, cleanup, moduleName, object)
	return ok
end

local function getContentFrame(tabId)
	local ui = type(contextRef) == "table" and contextRef.ui or nil
	if type(ui) ~= "table" or type(ui.window) ~= "table" or type(ui.window.GetContentFrame) ~= "function" then
		return nil
	end
	local ok, frame = pcall(ui.window.GetContentFrame, ui.window, tabId)
	if ok then
		return frame
	end
	return nil
end

local function requireDataModule()
	local attempts = {
		function()
			return require(script.Parent.Parent.Parent.Data.PlayerData)
		end,
		function()
			return require(script.Parent.Parent.Data.PlayerData)
		end,
	}
	for _, attempt in ipairs(attempts) do
		local ok, module = pcall(attempt)
		if ok and type(module) == "table" then
			return module
		end
	end
	return nil
end

local function getKey(source, key)
	if type(source) ~= "table" then
		return nil
	end
	local direct = source[key]
	if direct ~= nil then
		return direct
	end
	for candidate, value in pairs(source) do
		if type(candidate) == "string" and string.lower(candidate) == string.lower(key) then
			return value
		end
	end
	return nil
end

local function getPath(source, path)
	local node = source
	for part in string.gmatch(path, "[^%.]+") do
		node = getKey(node, part)
		if node == nil then
			return nil
		end
	end
	return node
end

local function lookup(source, paths)
	for _, path in ipairs(paths) do
		local value = getPath(source, path)
		if value ~= nil and value ~= false and value ~= "" then
			return value
		end
	end
	return nil
end

local function createPlayerData()
	local module = requireDataModule()
	if module == nil then
		return nil
	end
	if type(module.new) == "function" then
		local ok, instance = pcall(module.new, module, contextRef)
		if ok and type(instance) == "table" then
			return instance
		end
	end
	return module
end

local function readSnapshot()
	if type(playerData) == "table" then
		for _, method in ipairs({ "GetSnapshot", "Snapshot", "GetData", "GetPlayerData", "GetProfile", "Get", "Read", "Current", "GetCurrent" }) do
			if type(playerData[method]) == "function" then
				local ok, value = pcall(playerData[method], playerData)
				if ok and type(value) == "table" then
					return value
				end
			end
		end
		for _, field in ipairs({ "snapshot", "data", "profile", "values", "record", "Data", "Snapshot" }) do
			local value = playerData[field]
			if type(value) == "table" then
				return value
			end
		end
	end
	if type(contextRef) == "table" then
		local state = contextRef.state
		if type(state) == "table" and type(state.Get) == "function" then
			for _, path in ipairs({ "playerData", "player", "player.data", "playerData.snapshot", "dashboard.snapshot" }) do
				local ok, value = pcall(state.Get, state, path)
				if ok and type(value) == "table" then
					return value
				end
			end
		end
		local modules = contextRef.modules
		if type(modules) == "table" and type(modules.PlayerData) == "table" then
			for _, method in ipairs({ "GetSnapshot", "GetData", "Snapshot" }) do
				if type(modules.PlayerData[method]) == "function" then
					local ok, value = pcall(modules.PlayerData[method], modules.PlayerData)
					if ok and type(value) == "table" then
						return value
					end
				end
			end
		end
	end
	return nil
end

local function readPerformance()
	if type(contextRef) ~= "table" then
		return nil
	end
	local modules = contextRef.modules
	if type(modules) == "table" and type(modules.Performance) == "table" and type(modules.Performance.GetSnapshot) == "function" then
		local ok, value = pcall(modules.Performance.GetSnapshot, modules.Performance)
		if ok and type(value) == "table" then
			return value
		end
	end
	local state = contextRef.state
	if type(state) == "table" and type(state.Get) == "function" then
		local result = {}
		for _, path in ipairs({ "performance.fps", "performance.ping", "fps", "ping" }) do
			local ok, value = pcall(state.Get, state, path)
			if ok and type(value) == "number" then
				result[string.match(path, "[^%.]+$")] = value
			end
		end
		if next(result) ~= nil then
			return result
		end
	end
	return nil
end

local function hasData(snapshot)
	if type(snapshot) ~= "table" then
		return false
	end
	local paths = {
		{ "username", "Username", "player.name" },
		{ "level", "Level", "stats.level" },
		{ "beli", "Beli", "money" },
		{ "fragments", "Fragments" },
		{ "race", "Race" },
	}
	for _, group in ipairs(paths) do
		if lookup(snapshot, group) ~= nil then
			return true
		end
	end
	return false
end

local function notify(kind, title, message)
	local notifications = type(contextRef) == "table" and contextRef.notifications or nil
	if type(notifications) ~= "table" or type(notifications.Show) ~= "function" then
		return
	end
	pcall(notifications.Show, notifications, kind, title, message)
end

local function update(snapshot)
	snapshot = snapshot or readSnapshot()
	callMethod(card, "SetData", snapshot)
	callMethod(equipment, "SetData", snapshot)
	callMethod(grid, "SetData", snapshot)
	callMethod(grid, "SetPerf", readPerformance())
	callMethod(session, "Capture", snapshot)
	callMethod(grid, "SetSession", callMethod(session, "GetSnapshot"))
	local live = hasData(snapshot)
	callMethod(card, "SetStatus", live and "Live data" or "Data unavailable", live)
	return live
end

local function buildUI()
	contentFrame = getContentFrame("dashboard")
	if contentFrame == nil then
		return false
	end
	card = PlayerCard.new(contextRef, contentFrame)
	grid = StatsGrid.new(contextRef, contentFrame)
	equipment = Equipment.new(contextRef, contentFrame)
	session = SessionStats.new(contextRef, contentFrame)
	refreshButton = makeComponent("Button", contentFrame, {
		text = "Refresh data",
		Text = "Refresh data",
		label = "Refresh data",
		Label = "Refresh data",
		accent = themeColor("Accent"),
	})
	callMethod(refreshButton, "SetCallback", function()
		local result = nil
		if type(playerData) == "table" and type(playerData.Refresh) == "function" then
			local ok, value, extra = pcall(playerData.Refresh, playerData)
			if ok then
				result = type(value) == "table" and value or type(extra) == "table" and extra or nil
			end
		end
		refreshCount += 1
		local live = update(result)
		notify(live and "success" or "warn", "Dashboard", live and "Player data refreshed" or "Player data is unavailable")
	end)
	for _, link in ipairs({
		{ tab = "farm", label = "Farm Assistant" },
		{ tab = "quest", label = "Quest Catalog" },
		{ tab = "fruits", label = "Fruit Catalog" },
		{ tab = "weapons", label = "Weapon Catalog" },
		{ tab = "settings", label = "Settings" },
	}) do
		local button = makeComponent("Button", contentFrame, {
			name = "Dashboard_" .. link.tab,
			text = link.label,
			height = 36,
		})
		if button ~= nil then
			callMethod(button, "SetCallback", function()
				local navigation = type(contextRef) == "table" and contextRef.ui and contextRef.ui.navigation or nil
				return callMethod(navigation, "Select", link.tab) == true
			end)
			table.insert(quickNavigationButtons, button)
		end
	end
	for _, object in ipairs({ card, grid, equipment, session, refreshButton }) do
		track(object)
	end
	for _, object in ipairs(quickNavigationButtons) do
		track(object)
	end
	uiBuilt = true
	return true
end

local function disconnectStep()
	if steppedConnection == nil then
		return
	end
	local ok, result = pcall(function()
		return steppedConnection:Disconnect()
	end)
	if not ok and type(steppedConnection.Disconnect) == "function" then
		pcall(steppedConnection.Disconnect, steppedConnection)
	end
	steppedConnection = nil
	return result
end

local function disconnectConfig()
	for index, connection in ipairs(configConnections) do
		pcall(function()
			connection:Disconnect()
		end)
		configConnections[index] = nil
	end
end

local function connectSignals()
	local context = contextRef
	if type(context) ~= "table" then
		return
	end
	local services = context.services
	local runService = type(services) == "table" and services.RunService or nil
	local stepped = runService ~= nil and runService.Stepped or nil
	if stepped ~= nil and type(stepped.Connect) == "function" then
		local callback = function()
			if not enabled then
				return
			end
			local ok, clock = pcall(function()
				return os.clock()
			end)
			if not ok or clock - lastAutoRefresh < 0.5 then
				return
			end
			lastAutoRefresh = clock
			update()
		end
		if bus ~= nil then
			local ok, connection = pcall(function()
				return bus:Connect(stepped, callback, { tag = "dashboard.refresh" })
			end)
			if ok then
				steppedConnection = connection
			end
		elseif type(context.cleanup) == "table" and type(context.cleanup.TrackSignal) == "function" then
			pcall(context.cleanup.TrackSignal, context.cleanup, moduleName, stepped, callback)
		end
	end

	local config = context.config
	if type(config) == "table" and type(config.Subscribe) == "function" then
		for _, path in ipairs({ "ui", "performance", "farm" }) do
			local ok, connection = pcall(config.Subscribe, config, path, function()
				if enabled then
					update()
				end
			end)
			if ok and connection ~= nil and type(connection.Disconnect) == "function" then
				local cleanup = context.cleanup
				if type(cleanup) == "table" and type(cleanup.TrackConnection) == "function" then
					pcall(cleanup.TrackConnection, cleanup, moduleName, connection)
				end
				table.insert(configConnections, connection)
			end
		end
	end

	local signals = context.signals
	if bus ~= nil and type(signals) == "table" and type(signals.ConfigChanged) == "table" then
		pcall(function()
			bus:Connect(signals.ConfigChanged, function()
				if enabled then
					update()
				end
			end, { tag = "dashboard.config" })
		end)
	end
end

function Dashboard.Init(context)
	if initialized then
		return true
	end
	destroyed = false
	enabled = false
	contextRef = context
	local events = type(context) == "table" and context.events or nil
	if type(events) == "table" and type(events.ForModule) == "function" then
		local ok, result = pcall(events.ForModule, events, moduleName)
		if ok then
			bus = result
		end
	end
	playerData = createPlayerData()
	buildUI()
	update(readSnapshot())
	initialized = true
	return true
end

function Dashboard.Enable()
	if destroyed then
		return false, "destroyed"
	end
	enabled = true
	disconnectStep()
	disconnectConfig()
	connectSignals()
	lastAutoRefresh = 0
	update()
	return true
end

function Dashboard.Disable()
	if not enabled then
		return true
	end
	disconnectStep()
	disconnectConfig()
	enabled = false
	return true
end

function Dashboard.Destroy()
	if destroyed then
		return true
	end
	disconnectStep()
	disconnectConfig()
	if bus ~= nil and type(bus.DisconnectAll) == "function" then
		pcall(bus.DisconnectAll, bus)
	end
	local cleanup = type(contextRef) == "table" and contextRef.cleanup or nil
	if type(cleanup) == "table" and type(cleanup.CleanupModule) == "function" then
		pcall(cleanup.CleanupModule, cleanup, moduleName)
	end
	callMethod(card, "Destroy")
	callMethod(grid, "Destroy")
	callMethod(equipment, "Destroy")
	callMethod(session, "Destroy")
	callMethod(refreshButton, "Destroy")
	for _, button in ipairs(quickNavigationButtons) do
		callMethod(button, "Destroy")
	end
	quickNavigationButtons = {}
	card = nil
	grid = nil
	equipment = nil
	session = nil
	refreshButton = nil
	contentFrame = nil
	playerData = nil
	bus = nil
	enabled = false
	destroyed = true
	initialized = false
	return true
end

function Dashboard.GetStatus()
	return {
		name = moduleName,
		tab = "dashboard",
		initialized = initialized,
		enabled = enabled,
		destroyed = destroyed,
		uiBuilt = uiBuilt,
		dataAvailable = hasData(readSnapshot()),
		refreshCount = refreshCount,
		playerCard = callMethod(card, "GetStatus") or {},
		statsGrid = callMethod(grid, "GetStatus") or {},
		equipment = callMethod(equipment, "GetStatus") or {},
		session = callMethod(session, "GetStatus") or {},
		quickNavigationCount = #quickNavigationButtons,
	}
end

return Dashboard
