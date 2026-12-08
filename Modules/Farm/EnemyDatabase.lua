local NPCDatabase = require(script.Parent.NPCDatabase)

local EnemyDatabase = {}

local function requireCandidate(builders)
	for _, builder in ipairs(builders) do
		local ok, module = pcall(builder)
		if ok and type(module) == "table" then
			return module
		end
	end
	return nil
end

local dataUtils = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.DataUtils)
	end,
	function()
		return require(script.Parent.Parent.Data.DataUtils)
	end,
})

local sourceData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.EnemyData)
	end,
	function()
		return require(script.Parent.Parent.Data.EnemyData)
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

local function searchRecords(records, query, fields)
	if type(query) ~= "string" or query == "" then
		return records
	end
	if type(dataUtils) == "table" and type(dataUtils.Search) == "function" then
		local ok, result = pcall(dataUtils.Search, records, query, fields)
		if ok and type(result) == "table" then
			return result
		end
	end
	local needle = string.lower(query)
	local result = {}
	for _, record in ipairs(records) do
		local haystack = {}
		for key, value in pairs(record) do
			if type(key) == "string" then
				table.insert(haystack, string.lower(key))
			end
			if type(value) == "string" or type(value) == "number" then
				table.insert(haystack, string.lower(tostring(value)))
			end
		end
		if string.find(table.concat(haystack, " "), needle, 1, true) then
			table.insert(result, record)
		end
	end
	return result
end

local function filterRecords(records, filters)
	if type(filters) == "function" then
		if type(dataUtils) == "table" and type(dataUtils.Filter) == "function" then
			local ok, result = pcall(dataUtils.Filter, records, filters)
			if ok and type(result) == "table" then
				return result
			end
		end
		local result = {}
		for _, record in ipairs(records) do
			local ok, keep = pcall(filters, record)
			if ok and keep then
				table.insert(result, record)
			end
		end
		return result
	end
	if type(filters) ~= "table" then
		return records
	end
	local result = {}
	for _, record in ipairs(records) do
		local keep = true
		if filters.sea ~= nil then
			local recordSea = NPCDatabase.ResolveSea(lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "world", "region" }))
			local wanted = NPCDatabase.ResolveSea(filters.sea)
			if recordSea == nil or wanted == nil or recordSea ~= wanted then
				keep = false
			end
		end
		if keep and filters.level ~= nil then
			local minLevel, maxLevel = NPCDatabase.LevelRange(record)
			local level = tonumber(filters.level)
			if level == nil then
				keep = false
			elseif type(minLevel) == "number" and level < minLevel then
				keep = false
			elseif type(maxLevel) == "number" and level > maxLevel then
				keep = false
			end
		end
		if keep and filters.quest ~= nil then
			local wanted = tostring(filters.quest)
			local questId = lookup(record, { "questId", "quest_id", "quest.id", "quest", "questName" })
			if tostring(questId or "") ~= wanted then
				keep = false
			end
		end
		if keep and filters.island ~= nil then
			local wanted = string.lower(tostring(filters.island))
			local island = lookup(record, { "island", "islandName", "island.name", "location" })
			if type(island) == "table" then
				island = lookup(island, { "name", "id" })
			end
			if type(island) ~= "string" or string.lower(island) ~= wanted then
				keep = false
			end
		end
		if keep and filters.verified ~= nil then
			if (record.verified == true) ~= (filters.verified == true) then
				keep = false
			end
		end
		if keep then
			table.insert(result, record)
		end
	end
	return result
end

local function sortRecords(records, field)
	if type(dataUtils) == "table" and type(dataUtils.Sort) == "function" then
		local ok, result = pcall(dataUtils.Sort, records, field)
		if ok and type(result) == "table" then
			return result
		end
	end
	local result = {}
	for index, record in ipairs(records) do
		result[index] = record
	end
	table.sort(result, function(a, b)
		local left = lookup(a, { field, tostring(field) })
		local right = lookup(b, { field, tostring(field) })
		if type(left) == "number" and type(right) == "number" then
			return left < right
		end
		return tostring(left or "") < tostring(right or "")
	end)
	return result
end

function EnemyDatabase.new(context)
	local self = {}
	self.context = context
	self.data = sourceData
	self.records = recordsFrom(sourceData)

	function self:GetAll()
		local result = {}
		for index, record in ipairs(self.records) do
			result[index] = shallowCopy(record)
		end
		return result
	end

	function self:All()
		return self:GetAll()
	end

	function self:Get(id)
		if id == nil then
			return nil
		end
		if type(id) == "table" then
			return shallowCopy(id)
		end
		local wanted = string.lower(tostring(id))
		for _, record in ipairs(self.records) do
			if string.lower(tostring(record.id)) == wanted then
				return shallowCopy(record)
			end
			if string.lower(tostring(lookup(record, { "name", "Name", "title" }))) == wanted then
				return shallowCopy(record)
			end
		end
		return nil
	end

	function self:Lookup(id)
		return self:Get(id)
	end

	function self:Search(query, fields)
		return searchRecords(self:GetAll(), query, fields)
	end

	function self:Filter(filters)
		return filterRecords(self:GetAll(), filters)
	end

	function self:BySea(sea)
		return self:Filter({ sea = sea })
	end

	function self:ByLevel(level)
		return self:Filter({ level = level })
	end

	function self:ByQuest(quest)
		return self:Filter({ quest = quest })
	end

	function self:Sort(field)
		return sortRecords(self:GetAll(), field or "level")
	end

	function self:Count()
		return #self.records
	end

	function self:GetStatus()
		return {
			records = #self.records,
			available = sourceData ~= nil,
			version = type(sourceData) == "table" and sourceData.version or nil,
			lastUpdated = type(sourceData) == "table" and sourceData.lastUpdated or nil,
		}
	end

	return self
end

function EnemyDatabase.GetAll(context)
	return EnemyDatabase.new(context):GetAll()
end

function EnemyDatabase.Get(id, context)
	return EnemyDatabase.new(context):Get(id)
end

function EnemyDatabase.Search(query, context)
	return EnemyDatabase.new(context):Search(query)
end

function EnemyDatabase.Filter(filters, context)
	return EnemyDatabase.new(context):Filter(filters)
end

function EnemyDatabase.BySea(sea, context)
	return EnemyDatabase.new(context):BySea(sea)
end

function EnemyDatabase.ByLevel(level, context)
	return EnemyDatabase.new(context):ByLevel(level)
end

return EnemyDatabase
