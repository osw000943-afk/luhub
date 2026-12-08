local NPCDatabase = require(script.Parent.NPCDatabase)
local EnemyDatabase = require(script.Parent.EnemyDatabase)
local SeaManager = require(script.Parent.SeaManager)

local QuestTracker = {}

local NA = "N/A"

local function requireCandidate(builders)
	for _, builder in ipairs(builders) do
		local ok, module = pcall(builder)
		if ok and type(module) == "table" then
			return module
		end
	end
	return nil
end

local sourceData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.QuestData)
	end,
	function()
		return require(script.Parent.Parent.Data.QuestData)
	end,
})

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

local function recordsFrom(source)
	local result = {}
	local function add(key, record)
		if type(record) ~= "table" then
			return
		end
		local copy = shallowCopy(record)
		if type(copy.id) ~= "string" and type(key) == "string" then
			copy.id = key
		end
		table.insert(result, copy)
	end
	if type(source) ~= "table" then
		return result
	end
	local entries = source.entries
	if type(entries) == "table" then
		for key, record in pairs(entries) do
			add(key, record)
		end
	else
		for key, record in pairs(source) do
			if key ~= "version" and key ~= "lastUpdated" and key ~= "source" then
				add(key, record)
			end
		end
	end
	table.sort(result, function(a, b)
		return tostring(a.id) < tostring(b.id)
	end)
	return result
end

local function displayValue(value)
	if value == nil or value == false or value == "" then
		return NA
	end
	if type(value) == "table" then
		local name = lookup(value, { "name", "Name", "title", "id" })
		if name ~= nil then
			return tostring(name)
		end
		local parts = {}
		for _, child in pairs(value) do
			if type(child) == "string" or type(child) == "number" then
				table.insert(parts, tostring(child))
			end
		end
		table.sort(parts)
		return #parts > 0 and table.concat(parts, ", ") or NA
	end
	return tostring(value)
end

local function formatNumber(value)
	if type(value) ~= "number" or value ~= value then
		return NA
	end
	return string.format("%d", math.floor(value))
end

local function findQuest(records, id)
	if id == nil then
		return nil
	end
	local wanted = string.lower(tostring(id))
	for _, record in ipairs(records) do
		if string.lower(tostring(record.id)) == wanted then
			return record
		end
		if string.lower(tostring(lookup(record, { "name", "Name", "title" }))) == wanted then
			return record
		end
	end
	return nil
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

local function readQuestId(context, snapshot)
	if type(snapshot) == "table" then
		local value = lookup(snapshot, { "currentQuest.id", "currentQuestId", "activeQuest.id", "quest.id", "questId", "quest" })
		if type(value) == "table" then
			value = lookup(value, { "id", "name" })
		end
		if value ~= nil and value ~= false and value ~= "" then
			return tostring(value)
		end
	end
	if type(context) == "table" then
		local config = context.config
		if type(config) == "table" and type(config.Get) == "function" then
			for _, path in ipairs({ "farm.lastQuest", "farm.trackedQuest", "farm.quest" }) do
				local ok, value = pcall(config.Get, config, path)
				if ok and value ~= nil and value ~= false and value ~= "" then
					return tostring(value)
				end
			end
		end
		local state = context.state
		if type(state) == "table" and type(state.Get) == "function" then
			for _, path in ipairs({ "farm.quest", "quest.current", "quest.id" }) do
				local ok, value = pcall(state.Get, state, path)
				if ok and value ~= nil and value ~= false and value ~= "" then
					return tostring(value)
				end
			end
		end
	end
	return nil
end

function QuestTracker.new(context, parent, opts)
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
		title = "Quest Tracker",
		Title = "Quest Tracker",
	}))
	local definitions = {
		{ key = "quest", title = "Current quest" },
		{ key = "requirements", title = "Requirements" },
		{ key = "level", title = "Required level" },
		{ key = "npc", title = "Target NPC" },
		{ key = "enemy", title = "Target enemy" },
		{ key = "progress", title = "Progress" },
		{ key = "completion", title = "Completion" },
	}
	for _, definition in ipairs(definitions) do
		local label = remember(makeComponent(context, "Label", parent, {
			text = definition.title .. ": " .. NA,
			Text = definition.title .. ": " .. NA,
		}))
		labels[definition.key] = label
		callMethod(label, "SetText", definition.title .. ": " .. NA)
	end

	local self = {}
	self.records = recordsFrom(sourceData)
	self.questId = nil
	self.quest = nil
	self.snapshot = nil
	self.npcDatabase = NPCDatabase.new(context)
	self.enemyDatabase = EnemyDatabase.new(context)
	self.seaManager = SeaManager.new(context)

	local function setField(key, value)
		callMethod(labels[key], "SetText", value)
	end

	function self:SetQuest(id)
		self.questId = type(id) == "string" and id or tostring(id or "")
		self.quest = findQuest(self.records, self.questId)
		self:Render()
		return self.quest
	end

	function self:SetSnapshot(snapshot)
		self.snapshot = type(snapshot) == "table" and snapshot or nil
		self:Render()
	end

	function self:GetQuest()
		return shallowCopy(self.quest)
	end

	function self:GetRequirements()
		if self.quest == nil then
			return nil
		end
		return lookup(self.quest, { "requirements", "requirement", "description", "objective", "objectives", "details", "notes" })
	end

	function self:GetRequiredLevel()
		if self.quest == nil then
			return nil
		end
		local value = lookup(self.quest, { "requiredLevel", "minLevel", "level", "level.min", "levelRange.min", "questLevel" })
		if type(value) == "string" then
			value = tonumber(string.match(value, "%d+"))
		end
		return value
	end

	function self:GetTarget()
		if self.quest == nil then
			return nil, nil
		end
		local npcId = lookup(self.quest, { "npcId", "npc_id", "npc.id", "giverId", "giver.id", "targetNpc", "npc" })
		local enemyId = lookup(self.quest, { "enemyId", "enemy_id", "enemy.id", "targetEnemy", "targetEnemyId", "enemy" })
		if type(npcId) == "table" then
			npcId = lookup(npcId, { "id", "name" })
		end
		if type(enemyId) == "table" then
			enemyId = lookup(enemyId, { "id", "name" })
		end
		local npc = self.npcDatabase:Get(npcId)
		local enemy = self.enemyDatabase:Get(enemyId)
		if npc == nil and npcId ~= nil then
			npc = { id = tostring(npcId) }
		end
		if enemy == nil and enemyId ~= nil then
			enemy = { id = tostring(enemyId) }
		end
		return npc, enemy
	end

	function self:GetProgress()
		if self.quest == nil or self.snapshot == nil then
			return nil, nil
		end
		local key = tostring(self.quest.id)
		local current = lookup(self.snapshot, { "questProgress." .. key, "quests." .. key .. ".progress", "currentQuest.progress", "quest.progress" })
		local total = lookup(self.snapshot, { "quests." .. key .. ".total", "currentQuest.total", "quest.total", "quest.target" })
		if type(current) == "string" then
			current = tonumber(string.match(current, "%d+"))
		end
		if type(total) == "string" then
			total = tonumber(string.match(total, "%d+"))
		end
		if type(current) ~= "number" then
			return nil, nil
		end
		return current, type(total) == "number" and total or nil
	end

	function self:GetCompletion()
		if self.snapshot == nil then
			return lookup(self.quest or {}, { "completed", "isComplete", "complete" })
		end
		local key = tostring(self.quest and self.quest.id or "")
		local value = lookup(self.snapshot, {
			"quests." .. key .. ".completed",
			"questProgress." .. key .. ".completed",
			"currentQuest.completed",
			"quest.completed",
			"questComplete",
		})
		if value == nil then
			value = lookup(self.quest or {}, { "completed", "isComplete", "complete" })
		end
		return value
	end

	function self:Render()
		local quest = self.quest
		local questName = quest and lookup(quest, { "name", "Name", "title", "questName" }) or nil
		local name = questName and tostring(questName) or (self.questId ~= nil and self.questId ~= "" and self.questId or NA)
		setField("quest", name)
		setField("requirements", displayValue(self:GetRequirements()))
		setField("level", formatNumber(self:GetRequiredLevel()))
		local npc, enemy = self:GetTarget()
		setField("npc", npc and displayValue(lookup(npc, { "name", "Name", "title", "id" })) or NA)
		setField("enemy", enemy and displayValue(lookup(enemy, { "name", "Name", "title", "id" })) or NA)
		local current, total = self:GetProgress()
		if current ~= nil and total ~= nil and total > 0 then
			setField("progress", formatNumber(current) .. " / " .. formatNumber(total) .. " (" .. math.floor((current / total) * 100) .. "%)")
		elseif current ~= nil then
			setField("progress", formatNumber(current))
		else
			setField("progress", NA)
		end
		local completion = self:GetCompletion()
		if type(completion) == "boolean" then
			setField("completion", completion and "Complete" or "Incomplete")
		else
			setField("completion", NA)
		end
	end

	function self:Refresh()
		self.snapshot = snapshotFrom(context)
		self:SetQuest(readQuestId(context, self.snapshot))
		return self.quest
	end

	function self:GetAll()
		local result = {}
		for index, record in ipairs(self.records) do
			result[index] = shallowCopy(record)
		end
		return result
	end

	function self:GetInstance()
		return section
	end

	function self:GetStatus()
		return {
			quests = #self.records,
			questId = self.questId,
			hasQuestData = self.quest ~= nil,
			seaStatus = callMethod(self.seaManager, "GetStatus") or {},
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			callMethod(objects[index], "Destroy")
		end
		objects = {}
		labels = {}
		self.quest = nil
		self.snapshot = nil
		self.records = {}
	end

	self:Refresh()
	return self
end

function QuestTracker.GetAll(context)
	return QuestTracker.new(context):GetAll()
end

function QuestTracker.Get(id, context)
	local tracker = QuestTracker.new(context)
	return tracker:SetQuest(id)
end

return QuestTracker
