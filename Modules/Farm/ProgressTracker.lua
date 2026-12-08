local LevelGuide = require(script.Parent.LevelGuide)
local NPCDatabase = require(script.Parent.NPCDatabase)

local ProgressTracker = {}

local NA = "N/A"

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

local function shallowCopy(value)
	if type(value) ~= "table" then
		return nil
	end
	local result = {}
	for key, child in pairs(value) do
		result[key] = child
	end
	return result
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
	local ok = pcall(config.Set, config, path, value)
	return ok
end

local function snapshotFrom(context)
	if type(context) == "table" then
		local state = context.state
		if type(state) == "table" and type(state.Get) == "function" then
			for _, path in ipairs({ "playerData", "player", "player.data", "dashboard.snapshot" }) do
				local ok, value = pcall(state.Get, state, path)
				if ok and type(value) == "table" then
					return value
				end
			end
		end
	end
	return nil
end

local function readLevel(snapshot)
	local value = lookup(snapshot, { "level", "Level", "currentLevel", "stats.level", "player.level", "data.level", "lvl" })
	if type(value) == "string" then
		value = tonumber(string.match(value, "%d+"))
	end
	if type(value) == "number" and value == value then
		return math.floor(value)
	end
	return nil
end

local function formatNumber(value)
	if type(value) ~= "number" or value ~= value then
		return NA
	end
	return string.format("%d", math.floor(value))
end

local function collectMilestones(level)
	local nextMilestone = nil
	local previousMilestone = nil
	local records = {}
	for _, record in ipairs(LevelGuide.GetQuests()) do
		table.insert(records, record)
	end
	for _, record in ipairs(LevelGuide.GetEnemies()) do
		table.insert(records, record)
	end
	for _, record in ipairs(records) do
		local minLevel, maxLevel = NPCDatabase.LevelRange(record)
		for _, candidate in ipairs({ minLevel, maxLevel }) do
			if type(candidate) == "number" then
				if candidate > level and (nextMilestone == nil or candidate < nextMilestone) then
					nextMilestone = candidate
				elseif candidate <= level and (previousMilestone == nil or candidate > previousMilestone) then
					previousMilestone = candidate
				end
			end
		end
	end
	return previousMilestone, nextMilestone
end

function ProgressTracker.new(context, parent, opts)
	opts = opts or {}
	local objects = {}
	local labels = {}
	local function remember(object)
		if object ~= nil then
			table.insert(objects, object)
		end
		return object
	end

	local section = remember(makeComponent(context, "Section", parent, {
		title = "Farming Progress",
		Title = "Farming Progress",
	}))
	local definitions = {
		{ key = "level", title = "Level" },
		{ key = "milestone", title = "Next milestone" },
		{ key = "quest", title = "Tracked quest" },
		{ key = "session", title = "Session progress" },
	}
	for _, definition in ipairs(definitions) do
		local label = remember(makeComponent(context, "Label", parent, {
			text = definition.title .. ": " .. NA,
			Text = definition.title .. ": " .. NA,
		}))
		labels[definition.key] = label
		callMethod(label, "SetText", definition.title .. ": " .. NA)
	end
	local notesBox = remember(makeComponent(context, "TextBox", parent, {
		placeholder = "Farming notes",
		PlaceholderText = "Farming notes",
		text = "",
		Text = "",
	}))

	local self = {}
	self.startSnapshot = nil
	self.currentSnapshot = nil
	self.notes = nil
	self.trackedLevel = nil
	self.questId = nil
	self.progress = nil
	self.nextMilestone = nil

	local function deltas()
		if type(self.startSnapshot) ~= "table" or type(self.currentSnapshot) ~= "table" then
			return {}
		end
		local result = {}
		local fields = {
			{ key = "Level", paths = { "level", "Level", "stats.level" } },
			{ key = "EXP", paths = { "exp", "Exp", "stats.exp" } },
			{ key = "Beli", paths = { "beli", "Beli", "money" } },
			{ key = "Fragments", paths = { "fragments", "Fragments" } },
		}
		for _, field in ipairs(fields) do
			local from = lookup(self.startSnapshot, field.paths)
			local to = lookup(self.currentSnapshot, field.paths)
			if type(from) == "number" and type(to) == "number" then
				result[field.key] = to - from
			end
		end
		return result
	end

	function self:SetNotes(text)
		self.notes = type(text) == "string" and text or nil
		configSet(context, "farm.notes", self.notes or "")
		callMethod(notesBox, "SetText", self.notes or "")
	end

	function self:SetTrackedLevel(level)
		if type(level) == "string" then
			level = tonumber(string.match(level, "%d+"))
		end
		self.trackedLevel = type(level) == "number" and level or nil
		configSet(context, "farm.trackedLevel", self.trackedLevel)
		self:Render()
	end

	function self:SetQuest(id)
		self.questId = type(id) == "string" and id or (id ~= nil and tostring(id) or nil)
		configSet(context, "farm.lastQuest", self.questId or "")
		configSet(context, "farm.trackedQuest", self.questId or "")
		self:Render()
	end

	function self:Capture(snapshot)
		local candidate = shallowCopy(snapshot or snapshotFrom(context))
		if candidate == nil then
			return self.currentSnapshot
		end
		if self.startSnapshot == nil then
			self.startSnapshot = shallowCopy(candidate)
		end
		self.currentSnapshot = candidate
		self:Render()
		return self.currentSnapshot
	end

	function self:Refresh()
		self.notes = configValue(context, "farm.notes")
		if type(self.notes) ~= "string" then
			self.notes = nil
		end
		self.trackedLevel = configValue(context, "farm.trackedLevel")
		if type(self.trackedLevel) ~= "string" and type(self.trackedLevel) ~= "number" then
			self.trackedLevel = nil
		end
		self.questId = configValue(context, "farm.lastQuest") or configValue(context, "farm.trackedQuest")
		if type(self.questId) ~= "string" then
			self.questId = nil
		end
		callMethod(notesBox, "SetText", self.notes or "")
		self:Capture(snapshotFrom(context))
		return self:GetSnapshot()
	end

	function self:GetSnapshot()
		local level = readLevel(self.currentSnapshot) or readLevel(self.startSnapshot)
		local previous, nextMilestone = nil, nil
		if level ~= nil then
			previous, nextMilestone = collectMilestones(level)
			if type(self.trackedLevel) == "number" and self.trackedLevel < level then
				if previous == nil or self.trackedLevel > previous then
					previous = self.trackedLevel
				end
			end
			if type(nextMilestone) == "number" and type(previous) == "number" and nextMilestone > previous then
				self.progress = math.max(0, math.min(1, (level - previous) / (nextMilestone - previous)))
			else
				self.progress = nil
			end
		end
		self.nextMilestone = nextMilestone
		local change = deltas()
		return {
			level = level,
			previousMilestone = previous,
			nextMilestone = nextMilestone,
			progress = self.progress,
			quest = self.questId,
			trackedLevel = self.trackedLevel,
			notes = self.notes,
			session = change,
			sessionProgress = change,
		}
	end

	function self:Render()
		local snapshot = self:GetSnapshot()
		callMethod(labels.level, "SetText", "Level: " .. formatNumber(snapshot.level))
		callMethod(labels.milestone, "SetText", "Next milestone: " .. formatNumber(snapshot.nextMilestone))
		callMethod(labels.quest, "SetText", "Tracked quest: " .. (snapshot.quest or NA))
		local parts = {}
		for _, key in ipairs({ "Level", "EXP", "Beli", "Fragments" }) do
			local value = snapshot.session[key]
			if type(value) == "number" then
				local sign = value > 0 and "+" or ""
				table.insert(parts, key .. " " .. sign .. formatNumber(value))
			end
		end
		callMethod(labels.session, "SetText", "Session progress: " .. (#parts > 0 and table.concat(parts, ", ") or NA))
		callMethod(notesBox, "SetText", self.notes or "")
	end

	function self:GetInstance()
		return section
	end

	function self:GetStatus()
		return {
			level = self:GetSnapshot().level,
			quest = self.questId,
			trackedLevel = self.trackedLevel,
			hasNotes = self.notes ~= nil,
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			callMethod(objects[index], "Destroy")
		end
		objects = {}
		labels = {}
		notesBox = nil
		self.startSnapshot = nil
		self.currentSnapshot = nil
	end

	callMethod(notesBox, "SetCallback", function(text)
		if type(text) == "string" then
			self:SetNotes(text)
		end
	end)
	self:Refresh()
	return self
end

return ProgressTracker
