local NPCDatabase = {}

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
		return require(script.Parent.Parent.Parent.Data.NPCData)
	end,
	function()
		return require(script.Parent.Parent.Data.NPCData)
	end,
})

local seaSource = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.SeaData)
	end,
	function()
		return require(script.Parent.Parent.Data.SeaData)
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
	if direct == nil and type(key) == "string" then
		local numeric = tonumber(key)
		if numeric ~= nil then
			direct = source[numeric]
		end
	end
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

local function matchesReference(record, singularPaths, pluralPath, wanted)
	if wanted == nil then
		return true
	end
	local expected = string.lower(tostring(wanted))
	local direct = lookup(record, singularPaths)
	if direct ~= nil and string.lower(tostring(direct)) == expected then
		return true
	end
	local list = lookup(record, { pluralPath })
	if type(list) == "table" then
		for _, value in ipairs(list) do
			if string.lower(tostring(value)) == expected then
				return true
			end
		end
	end
	return false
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

local ORDINALS = {
	first = 1,
	second = 2,
	third = 3,
	fourth = 4,
	fifth = 5,
	sixth = 6,
	seventh = 7,
	eighth = 8,
	ninth = 9,
	tenth = 10,
}

local function normaliseSeaValue(value)
	if type(value) == "number" then
		return tostring(value)
	end
	if type(value) ~= "string" then
		return nil
	end
	local normalised = string.gsub(string.lower(value), "[%s_%-]", "")
	if normalised == "" then
		return nil
	end
	return normalised
end

local function ordinalOf(value)
	local normalised = normaliseSeaValue(value)
	if normalised == nil then
		return nil
	end
	local digits = string.match(normalised, "%d+")
	if digits then
		return tonumber(digits)
	end
	local word = string.gsub(normalised, "sea$", "")
	return ORDINALS[word] or ORDINALS[normalised]
end

local function resolveFromSeaData(value)
	local needle = normaliseSeaValue(value)
	if needle == nil then
		return nil
	end
	if type(seaSource) ~= "table" then
		return nil
	end
	local entries = seaSource.entries
	if type(entries) ~= "table" then
		return nil
	end
	for _, record in pairs(entries) do
		if type(record) == "table" then
			local candidates = { record.id, record.name, record.number, record.index, record.order }
			if type(record.aliases) == "table" then
				for _, alias in ipairs(record.aliases) do
					table.insert(candidates, alias)
				end
			end
			for _, candidate in ipairs(candidates) do
				if normaliseSeaValue(candidate) == needle then
					local number = ordinalOf(record.number) or ordinalOf(record.index) or ordinalOf(record.order) or ordinalOf(record.id) or ordinalOf(record.name)
					if type(record.aliases) == "table" then
						for _, alias in ipairs(record.aliases) do
							number = number or ordinalOf(alias)
						end
					end
					if number ~= nil then
						return number
					end
				end
			end
		end
	end
	return nil
end

local function resolveSeaNumber(value)
	if type(value) == "number" then
		return math.floor(value)
	end
	if type(value) == "string" then
		return ordinalOf(value) or resolveFromSeaData(value)
	end
	if type(value) == "table" then
		return resolveSeaNumber(lookup(value, { "number", "index", "order", "sea", "seaId", "id", "name" })) or resolveFromSeaData(lookup(value, { "id", "name" }))
	end
	return nil
end

local function levelRange(record)
	local minLevel = lookup(record, { "minLevel", "min_level", "levelMin", "level.min", "levelRange.min", "range.min", "requiredLevel" })
	local maxLevel = lookup(record, { "maxLevel", "max_level", "levelMax", "level.max", "levelRange.max", "range.max" })
	local level = lookup(record, { "level", "Level", "recommendedLevel", "npcLevel" })
	if type(level) == "string" then
		local first, second = string.match(level, "(%d+)%s*[-%sto]+%s*(%d+)")
		if first then
			minLevel = tonumber(first)
			maxLevel = tonumber(second or first)
		else
			local single = string.match(level, "%d+")
			if single then
				level = tonumber(single)
			end
		end
	end
	if type(level) == "number" then
		if minLevel == nil then
			minLevel = level
		end
		if maxLevel == nil then
			maxLevel = level
		end
	end
	if type(minLevel) == "string" then
		minLevel = tonumber(string.match(minLevel, "%d+"))
	end
	if type(maxLevel) == "string" then
		maxLevel = tonumber(string.match(maxLevel, "%d+"))
	end
	if type(minLevel) == "number" and type(maxLevel) == "number" and minLevel > maxLevel then
		minLevel, maxLevel = maxLevel, minLevel
	end
	return minLevel, maxLevel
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
			local recordSea = resolveSeaNumber(lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "world", "region" }))
			local wanted = resolveSeaNumber(filters.sea)
			if recordSea == nil or wanted == nil or recordSea ~= wanted then
				keep = false
			end
		end
		if keep and filters.level ~= nil then
			local minLevel, maxLevel = levelRange(record)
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

function NPCDatabase.new(context)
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

function NPCDatabase.GetAll(context)
	return NPCDatabase.new(context):GetAll()
end

function NPCDatabase.Get(id, context)
	return NPCDatabase.new(context):Get(id)
end

function NPCDatabase.Search(query, context)
	return NPCDatabase.new(context):Search(query)
end

function NPCDatabase.Filter(filters, context)
	return NPCDatabase.new(context):Filter(filters)
end

function NPCDatabase.ResolveSea(value)
	return resolveSeaNumber(value)
end

function NPCDatabase.LevelRange(record)
	return levelRange(record)
end

return NPCDatabase
