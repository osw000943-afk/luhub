local NPCDatabase = require(script.Parent.NPCDatabase)
local EnemyDatabase = require(script.Parent.EnemyDatabase)
local SeaManager = require(script.Parent.SeaManager)
local QuestTracker = require(script.Parent.QuestTracker)
local LevelGuide = require(script.Parent.LevelGuide)
local ProgressTracker = require(script.Parent.ProgressTracker)
local FarmSettings = require(script.Parent.FarmSettings)

local Farm = {}

local moduleName = "Farm"
local tabId = "farm"
local NA = "N/A"
local initialized = false
local enabled = false
local destroyed = false
local contextRef = nil
local bus = nil
local contentFrame = nil
local npcDatabase = nil
local enemyDatabase = nil
local seaManager = nil
local questTracker = nil
local progressTracker = nil
local farmSettings = nil
local npcSearch = nil
local enemySearch = nil
local questSearch = nil
local seaDropdown = nil
local recommendationLabel = nil
local disclaimerLabel = nil
local npcLabel = nil
local enemyLabel = nil
local questLabel = nil
local refreshButton = nil
local applyButton = nil
local steppedConnection = nil
local configConnection = nil
local selectedSea = nil
local currentRecommendation = nil
local lastAutoRefresh = 0
local refreshCount = 0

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
	return pcall(cleanup.TrackInstance, cleanup, moduleName, object)
end

local function getContentFrame()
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

local function configValue(path)
	local config = type(contextRef) == "table" and contextRef.config or nil
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(config.Get, config, path)
	if ok then
		return value
	end
	return nil
end

local function configSet(path, value, extraPath, extraValue)
	local config = type(contextRef) == "table" and contextRef.config or nil
	if type(config) ~= "table" or type(config.Set) ~= "function" then
		return false
	end
	local ok = pcall(config.Set, config, path, value)
	if extraPath ~= nil then
		pcall(config.Set, config, extraPath, extraValue)
	end
	return ok
end

local function notify(kind, title, message)
	local notifications = type(contextRef) == "table" and contextRef.notifications or nil
	if type(notifications) ~= "table" or type(notifications.Show) ~= "function" then
		return
	end
	pcall(notifications.Show, notifications, kind, title, message)
end

local controlBuilders = {
	SearchBar = {
		function()
			return require(script.Parent.Parent.Parent.UI.SearchBar)
		end,
		function()
			return require(script.Parent.Parent.UI.SearchBar)
		end,
	},
	Dropdown = {
		function()
			return require(script.Parent.Parent.Parent.UI.Dropdown)
		end,
		function()
			return require(script.Parent.Parent.UI.Dropdown)
		end,
	},
}

local function findFactory(names)
	local ui = type(contextRef) == "table" and contextRef.ui or nil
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

local function requireFactory(kind)
	for _, builder in ipairs(controlBuilders[kind] or {}) do
		local ok, module = pcall(builder)
		if ok and type(module) == "table" and type(module.new) == "function" then
			return module.new
		end
	end
	return nil
end

local function buildSearch(parent, opts, names)
	local factory = findFactory(names)
	if factory == nil then
		factory = requireFactory("SearchBar")
	end
	if factory == nil then
		return nil
	end
	local state = { text = "" }
	local ok, object = pcall(factory, parent, opts)
	if not ok or type(object) ~= "table" then
		return nil
	end
	local wrapper = {}
	function wrapper:GetText()
		local value = callMethod(object, "GetText")
		return type(value) == "string" and value or state.text
	end
	function wrapper:SetText(text)
		state.text = type(text) == "string" and text or ""
		callMethod(object, "SetText", state.text)
	end
	function wrapper:SetCallback(callback)
		if type(callback) ~= "function" then
			return
		end
		pcall(function()
			object:SetCallback(function(text)
				if type(text) == "string" then
					state.text = text
					callback(text)
				end
			end)
		end)
	end
	function wrapper:SetEnabled(value)
		callMethod(object, "SetEnabled", value)
	end
	function wrapper:Destroy()
		callMethod(object, "Destroy")
	end
	function wrapper:GetInstance()
		return object
	end
	return wrapper
end

local function buildDropdown(parent, opts, names)
	local factory = findFactory(names)
	if factory == nil then
		factory = requireFactory("Dropdown")
	end
	if factory == nil then
		return nil
	end
	local state = { value = opts.value }
	local ok, object = pcall(factory, parent, opts)
	if not ok or type(object) ~= "table" then
		return nil
	end
	local wrapper = {}
	function wrapper:GetValue()
		local value = callMethod(object, "GetValue")
		if value ~= nil then
			return value
		end
		return state.value
	end
	function wrapper:SetValue(value)
		state.value = value
		callMethod(object, "SetValue", value)
	end
	function wrapper:SetItems(items)
		callMethod(object, "SetItems", items)
	end
	function wrapper:SetCallback(callback)
		if type(callback) ~= "function" then
			return
		end
		pcall(function()
			object:SetCallback(function(value)
				state.value = value
				callback(value)
			end)
		end)
	end
	function wrapper:Destroy()
		callMethod(object, "Destroy")
	end
	function wrapper:GetInstance()
		return object
	end
	return wrapper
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

local function snapshotFromContext()
	if type(contextRef) == "table" then
		local state = contextRef.state
		if type(state) == "table" and type(state.Get) == "function" then
			for _, path in ipairs({ "playerData", "player", "player.data", "dashboard.snapshot" }) do
				local ok, value = pcall(state.Get, state, path)
				if ok and type(value) == "table" then
					return value
				end
			end
		end
		local modules = contextRef.modules
		if type(modules) == "table" and type(modules.Dashboard) == "table" and type(modules.Dashboard.GetStatus) == "function" then
			local ok, status = pcall(modules.Dashboard.GetStatus, modules.Dashboard)
			if ok and type(status) == "table" and type(status.playerCard) == "table" and status.playerCard.hasSnapshot then
				return nil
			end
		end
	end
	return nil
end

local function filterSea(records, sea)
	if sea == nil then
		return records
	end
	local wanted = SeaManager.Resolve(sea)
	if wanted == nil then
		return records
	end
	local result = {}
	for _, record in ipairs(records) do
		local recordSea = SeaManager.Resolve(lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "world", "region" }))
		if recordSea == wanted then
			table.insert(result, record)
		end
	end
	return result
end

local function filterVerified(records)
	if configValue("farm.showUnverified") == false then
		local result = {}
		for _, record in ipairs(records) do
			if record.verified == true then
				table.insert(result, record)
			end
		end
		return result
	end
	return records
end

local function recordName(record)
	if record == nil then
		return NA
	end
	local name = lookup(record, { "name", "Name", "title", "id" })
	return name ~= nil and tostring(name) or NA
end

local function recordLine(record)
	local name = recordName(record)
	local id = tostring(record.id or NA)
	local minLevel, maxLevel = NPCDatabase.LevelRange(record)
	local level = NA
	if type(minLevel) == "number" and type(maxLevel) == "number" then
		level = minLevel == maxLevel and tostring(minLevel) or (tostring(minLevel) .. "-" .. tostring(maxLevel))
	elseif type(minLevel) == "number" then
		level = tostring(minLevel) .. "+"
	elseif type(maxLevel) == "number" then
		level = "<=" .. tostring(maxLevel)
	end
	local seaNumber = SeaManager.Resolve(lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "world", "region" }))
	local seaName = seaNumber ~= nil and callMethod(seaManager, "GetName", seaNumber) or nil
	local verified = record.verified == true and "verified" or "unverified"
	return name .. " [" .. id .. "] level " .. level .. " sea " .. (seaName or NA) .. " (" .. verified .. ")"
end

local function recordsText(records)
	if #records == 0 then
		return "No records available"
	end
	local lines = {}
	for index, record in ipairs(records) do
		if index > 40 then
			table.insert(lines, "... " .. tostring(#records - 40) .. " more")
			break
		end
		table.insert(lines, recordLine(record))
	end
	return table.concat(lines, "\n")
end

local function updateLists()
	local sea = selectedSea
	local showUnverified = configValue("farm.showUnverified") ~= false
	local function prepare(records, search)
		local filtered = showUnverified and records or filterVerified(records)
		return filterSea(filtered, sea)
	end
	local npcQuery = callMethod(npcSearch, "GetText")
	local enemyQuery = callMethod(enemySearch, "GetText")
	local questQuery = callMethod(questSearch, "GetText")
	local npcs = prepare(npcDatabase:GetAll())
	local enemies = prepare(enemyDatabase:GetAll())
	local quests = prepare(questTracker:GetAll())
	if type(npcQuery) == "string" and npcQuery ~= "" then
		npcs = callMethod(npcDatabase, "Search", npcQuery)
		npcs = prepare(npcs)
	end
	if type(enemyQuery) == "string" and enemyQuery ~= "" then
		enemies = callMethod(enemyDatabase, "Search", enemyQuery)
		enemies = prepare(enemies)
	end
	if type(questQuery) == "string" and questQuery ~= "" then
		local result = {}
		for _, quest in ipairs(quests) do
			local haystack = {}
			for key, value in pairs(quest) do
				if type(key) == "string" then
					table.insert(haystack, string.lower(key))
				end
				if type(value) == "string" or type(value) == "number" then
					table.insert(haystack, string.lower(tostring(value)))
				end
			end
			if string.find(table.concat(haystack, " "), string.lower(questQuery), 1, true) then
				table.insert(result, quest)
			end
		end
		quests = result
	end
	callMethod(npcLabel, "SetText", "NPCs (" .. tostring(#npcs) .. ")\n" .. recordsText(npcs))
	callMethod(enemyLabel, "SetText", "Enemies (" .. tostring(#enemies) .. ")\n" .. recordsText(enemies))
	callMethod(questLabel, "SetText", "Quests (" .. tostring(#quests) .. ")\n" .. recordsText(quests))
end

local function recommendationText(result)
	if type(result) ~= "table" then
		return "Recommendation: " .. NA
	end
	if result.status == "unknown" or result.status == "missing" or result.quest == nil then
		return "Recommendation: " .. tostring(result.explanation or NA)
	end
	local lines = {
		"Recommendation: " .. recordName(result.quest),
		tostring(result.explanation or NA),
		"Enemy: " .. recordName(result.enemy),
		"NPC: " .. recordName(result.npc),
		"Island: " .. tostring(result.island or NA),
		"Sea: " .. tostring(result.seaName or NA),
	}
	local count = #result.recommendations
	if count > 1 then
		table.insert(lines, "Alternatives: " .. tostring(count - 1))
	end
	if type(result.missing) == "table" and #result.missing > 0 then
		table.insert(lines, "Missing fields: " .. table.concat(result.missing, ", "))
	end
	return table.concat(lines, "\n")
end

local function refreshRecommendation()
	local snapshot = snapshotFromContext()
	local result = LevelGuide.Recommend(snapshot, {
		sea = selectedSea,
		limit = 5,
		includeUnverified = configValue("farm.showUnverified") ~= false,
	})
	currentRecommendation = result
	refreshCount += 1
	callMethod(recommendationLabel, "SetText", recommendationText(result))
	return result
end

local function applyRecommendation()
	if type(currentRecommendation) ~= "table" or type(currentRecommendation.quest) ~= "table" then
		notify("warn", "Farm", "No recommendation is available to apply")
		return false
	end
	local quest = currentRecommendation.quest
	local questId = lookup(quest, { "id", "name", "Name", "title" })
	if questId == nil then
		notify("warn", "Farm", "The recommended quest has no identifier")
		return false
	end
	questId = tostring(questId)
	configSet("farm.lastQuest", questId, "farm.trackedQuest", questId)
	configSet("farm.trackedLevel", currentRecommendation.level)
	callMethod(questTracker, "SetQuest", questId)
	callMethod(progressTracker, "SetQuest", questId)
	callMethod(progressTracker, "SetTrackedLevel", currentRecommendation.level)
	callMethod(progressTracker, "Refresh")
	callMethod(farmSettings, "Refresh")
	notify("success", "Farm", "Tracking " .. questId)
	return true
end

local function buildUI()
	contentFrame = getContentFrame()
	if contentFrame == nil then
		return false
	end
	local accent = themeColor("Accent")
	local section = makeComponent("Section", contentFrame, { title = "Farm Database", Title = "Farm Database" })
	disclaimerLabel = makeComponent("Label", contentFrame, {
		text = "Informational data only: no NPC, player or remote automation. Records come from local datasets and unverified entries are marked; missing values show N/A.",
		Text = "Informational data only: no NPC, player or remote automation. Records come from local datasets and unverified entries are marked; missing values show N/A.",
	})
	npcSearch = buildSearch(contentFrame, { placeholder = "Search NPCs", PlaceholderText = "Search NPCs", theme = type(contextRef) == "table" and contextRef.ui and contextRef.ui.theme or nil }, { "SearchBar", "searchBar" })
	enemySearch = buildSearch(contentFrame, { placeholder = "Search enemies", PlaceholderText = "Search enemies", theme = type(contextRef) == "table" and contextRef.ui and contextRef.ui.theme or nil }, { "SearchBar", "searchBar" })
	questSearch = buildSearch(contentFrame, { placeholder = "Search quests", PlaceholderText = "Search quests", theme = type(contextRef) == "table" and contextRef.ui and contextRef.ui.theme or nil }, { "SearchBar", "searchBar" })
	local seaItems = callMethod(seaManager, "GetItems", true) or {}
	seaDropdown = buildDropdown(contentFrame, {
		label = "Sea filter",
		Label = "Sea filter",
		items = seaItems,
		Items = seaItems,
		value = "All Seas",
		Value = "All Seas",
		theme = type(contextRef) == "table" and contextRef.ui and contextRef.ui.theme or nil,
	}, { "Dropdown", "dropdown" })
	refreshButton = makeComponent("Button", contentFrame, {
		text = "Refresh recommendation",
		Text = "Refresh recommendation",
		label = "Refresh recommendation",
		Label = "Refresh recommendation",
		accent = accent,
	})
	applyButton = makeComponent("Button", contentFrame, {
		text = "Apply recommendation",
		Text = "Apply recommendation",
		label = "Apply recommendation",
		Label = "Apply recommendation",
		accent = themeColor("Success"),
	})
	recommendationLabel = makeComponent("Label", contentFrame, { text = "Recommendation: " .. NA, Text = "Recommendation: " .. NA })
	npcLabel = makeComponent("Label", contentFrame, { text = "NPCs", Text = "NPCs" })
	enemyLabel = makeComponent("Label", contentFrame, { text = "Enemies", Text = "Enemies" })
	questLabel = makeComponent("Label", contentFrame, { text = "Quests", Text = "Quests" })

	callMethod(npcSearch, "SetCallback", updateLists)
	callMethod(enemySearch, "SetCallback", updateLists)
	callMethod(questSearch, "SetCallback", updateLists)
	callMethod(seaDropdown, "SetCallback", function(value)
		selectedSea = value == "All Seas" and nil or SeaManager.Resolve(value)
		updateLists()
		refreshRecommendation()
	end)
	callMethod(refreshButton, "SetCallback", function()
		callMethod(questTracker, "Refresh")
		callMethod(progressTracker, "Refresh")
		updateLists()
		refreshRecommendation()
	end)
	callMethod(applyButton, "SetCallback", applyRecommendation)

	questTracker = QuestTracker.new(contextRef, contentFrame)
	progressTracker = ProgressTracker.new(contextRef, contentFrame)
	farmSettings = FarmSettings.new(contextRef, contentFrame)
	for _, object in ipairs({ section, disclaimerLabel, npcSearch, enemySearch, questSearch, seaDropdown, refreshButton, applyButton, recommendationLabel, npcLabel, enemyLabel, questLabel, questTracker, progressTracker, farmSettings }) do
		track(object)
	end
	updateLists()
	refreshRecommendation()
	return true
end

local function disconnectStep()
	if steppedConnection == nil then
		return
	end
	pcall(function()
		steppedConnection:Disconnect()
	end)
	steppedConnection = nil
end

local function onConfigChanged()
	callMethod(farmSettings, "Refresh")
	callMethod(progressTracker, "Refresh")
	callMethod(questTracker, "Refresh")
	updateLists()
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
			if not enabled or configValue("farm.autoRefresh") ~= true then
				return
			end
			local ok, clock = pcall(function()
				return os.clock()
			end)
			local interval = configValue("farm.refreshInterval")
			if not ok or type(interval) ~= "number" or clock - lastAutoRefresh < interval then
				return
			end
			lastAutoRefresh = clock
			callMethod(questTracker, "Refresh")
			updateLists()
			refreshRecommendation()
		end
		if bus ~= nil then
			local ok, connection = pcall(function()
				return bus:Connect(stepped, callback, { tag = "farm.autoRefresh" })
			end)
			if ok then
				steppedConnection = connection
			end
		end
	end
	local config = context.config
	if type(config) == "table" and type(config.Subscribe) == "function" then
		local ok, connection = pcall(config.Subscribe, config, "farm", onConfigChanged)
		if ok and connection ~= nil and type(connection.Disconnect) == "function" then
			configConnection = connection
			if type(context.cleanup) == "table" and type(context.cleanup.TrackConnection) == "function" then
				pcall(context.cleanup.TrackConnection, context.cleanup, moduleName, connection)
			end
		end
	end
	local signals = context.signals
	if bus ~= nil and type(signals) == "table" and type(signals.ConfigChanged) == "table" then
		pcall(function()
			bus:Connect(signals.ConfigChanged, onConfigChanged, { tag = "farm.config" })
		end)
	end
end

function Farm.Init(context)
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
	npcDatabase = NPCDatabase.new(context)
	enemyDatabase = EnemyDatabase.new(context)
	seaManager = SeaManager.new(context)
	questTracker = QuestTracker.new(context)
	progressTracker = ProgressTracker.new(context)
	farmSettings = FarmSettings.new(context)
	buildUI()
	initialized = true
	return true
end

function Farm.Enable()
	if destroyed then
		return false, "destroyed"
	end
	enabled = true
	lastAutoRefresh = 0
	connectSignals()
	onConfigChanged()
	return true
end

function Farm.Disable()
	if not enabled then
		return true
	end
	disconnectStep()
	enabled = false
	return true
end

function Farm.Destroy()
	if destroyed then
		return true
	end
	disconnectStep()
	if configConnection ~= nil then
		pcall(function()
			configConnection:Disconnect()
		end)
		configConnection = nil
	end
	if bus ~= nil and type(bus.DisconnectAll) == "function" then
		pcall(bus.DisconnectAll, bus)
	end
	local cleanup = type(contextRef) == "table" and contextRef.cleanup or nil
	if type(cleanup) == "table" and type(cleanup.CleanupModule) == "function" then
		pcall(cleanup.CleanupModule, cleanup, moduleName)
	end
	for _, object in ipairs({ questTracker, progressTracker, farmSettings, npcSearch, enemySearch, questSearch, seaDropdown, refreshButton, applyButton, recommendationLabel, disclaimerLabel, npcLabel, enemyLabel, questLabel }) do
		callMethod(object, "Destroy")
	end
	questTracker = nil
	progressTracker = nil
	farmSettings = nil
	npcSearch = nil
	enemySearch = nil
	questSearch = nil
	seaDropdown = nil
	refreshButton = nil
	applyButton = nil
	recommendationLabel = nil
	disclaimerLabel = nil
	npcLabel = nil
	enemyLabel = nil
	questLabel = nil
	contentFrame = nil
	bus = nil
	enabled = false
	destroyed = true
	initialized = false
	return true
end

function Farm.GetStatus()
	return {
		name = moduleName,
		tab = tabId,
		initialized = initialized,
		enabled = enabled,
		destroyed = destroyed,
		sea = selectedSea,
		refreshCount = refreshCount,
		recommendation = type(currentRecommendation) == "table" and recordName(currentRecommendation.quest) or NA,
		npcs = callMethod(npcDatabase, "Count") or 0,
		enemies = callMethod(enemyDatabase, "Count") or 0,
		npcDatabase = callMethod(npcDatabase, "GetStatus") or {},
		enemyDatabase = callMethod(enemyDatabase, "GetStatus") or {},
		seaManager = callMethod(seaManager, "GetStatus") or {},
		questTracker = callMethod(questTracker, "GetStatus") or {},
		progressTracker = callMethod(progressTracker, "GetStatus") or {},
		farmSettings = callMethod(farmSettings, "GetStatus") or {},
	}
end

return Farm
