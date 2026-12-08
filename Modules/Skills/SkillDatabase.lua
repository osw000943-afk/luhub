local SkillDatabase = {}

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
	for _ = 1, depth or 8 do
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

local function requireData(name)
	local folder = findNode("Data", 8)
	return requireNode(getChild(folder, name))
end

local SkillData = requireData("SkillData")
local DataUtils = requireData("DataUtils")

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

local function copy(value, seen)
	seen = seen or {}
	if type(value) ~= "table" then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, child in pairs(value) do
		result[copy(key, seen)] = copy(child, seen)
	end
	return result
end

local function metadata(data)
	return {
		version = type(data) == "table" and data.version or nil,
		source = type(data) == "table" and data.source or "unknown",
		lastUpdated = type(data) == "table" and data.lastUpdated or "N/A",
	}
end

local function normalise(record, id, meta)
	if type(record) ~= "table" then
		return nil
	end
	local result = copy(record)
	result.id = result.id or result.Id or id
	result.name = result.name or result.Name or result.id
	result.verified = result.verified == true
	result.source = result.source or meta.source
	result.lastUpdated = result.lastUpdated or meta.lastUpdated
	result.category = result.category or result.type or result.skillType or result.class or "Uncategorised"
	return result
end

local function extract(data)
	local meta = metadata(data)
	local records = {}
	if type(data) ~= "table" then
		return records, meta
	end
	local source = data.entries or data.records or data.skills or (data[1] ~= nil and data or nil)
	if type(source) == "table" then
		local list = nil
		if type(DataUtils) == "table" and type(DataUtils.All) == "function" then
			local ok, result = pcall(DataUtils.All, DataUtils, source)
			if ok and type(result) == "table" then
				list = result
			end
		end
		if list ~= nil then
			for _, record in ipairs(list) do
				local normalised = normalise(record, nil, meta)
				if normalised ~= nil then
					table.insert(records, normalised)
				end
			end
		else
			for key, record in pairs(source) do
				local id = type(key) == "string" and key or record and (record.id or record.Id)
				local normalised = normalise(record, id, meta)
				if normalised ~= nil then
					table.insert(records, normalised)
				end
			end
		end
	end
	return records, meta
end

local function lower(value)
	return type(value) == "string" and value:lower() or ""
end

local function categoryValues(value)
	local result = {}
	if type(value) == "string" then
		table.insert(result, lower(value))
	elseif type(value) == "table" then
		if type(value[1]) == "string" then
			for _, item in ipairs(value) do
				table.insert(result, lower(item))
			end
		else
			for key, item in pairs(value) do
				if item == true then
					table.insert(result, lower(key))
				end
			end
		end
	end
	return result
end

local function matchesCategory(record, category)
	if category == nil or category == "" or category == "All" then
		return true
	end
	local wanted = lower(category)
	for _, value in ipairs(categoryValues(record.category)) do
		if value == wanted then
			return true
		end
	end
	for _, key in ipairs({ "type", "class", "skillType", "role" }) do
		if lower(record[key]) == wanted then
			return true
		end
	end
	return false
end

local function readFavorites(context)
	local set = {}
	local value = call(context and context.config, "Get", "skills.favorites", {})
	if type(value) ~= "table" then
		return set
	end
	for key, item in pairs(value) do
		if type(key) == "string" and item == true then
			set[key] = true
		elseif type(item) == "string" then
			set[item] = true
		elseif type(item) == "table" and type(item.id) == "string" then
			set[item.id] = true
		elseif type(item) == "table" and type(item.name) == "string" then
			set[lower(item.name)] = true
		end
	end
	return set
end

local function writeFavorites(context, set)
	local list = {}
	for id in pairs(set) do
		table.insert(list, id)
	end
	table.sort(list)
	return call(context and context.config, "Set", "skills.favorites", list)
end

local function searchRecords(records, query, fields)
	if query == nil or query == "" then
		return copy(records)
	end
	if type(DataUtils) == "table" and type(DataUtils.Search) == "function" then
		local ok, result = pcall(DataUtils.Search, DataUtils, records, query, fields)
		if ok and type(result) == "table" then
			return result
		end
	end
	local needle = lower(query)
	local result = {}
	for _, record in ipairs(records) do
		local matched = false
		for _, field in ipairs(fields or { "id", "name", "description", "category", "type", "source" }) do
			if string.find(lower(record[field]), needle, 1, true) then
				matched = true
				break
			end
		end
		if not matched then
			for _, value in pairs(record) do
				if type(value) == "string" and string.find(lower(value), needle, 1, true) then
					matched = true
					break
				end
			end
		end
		if matched then
			table.insert(result, record)
		end
	end
	return result
end

local function equalValues(a, b)
	if a == b then
		return true
	end
	if type(a) == "table" and type(b) == "table" then
		return copy(a) == copy(b)
	end
	return false
end

local function awakeningStatus(record)
	if type(record) == "table" then
		if type(record.awakening) == "table" then
			return record.awakening.status or record.awakening.name or record.awakening.stage or "N/A"
		end
		if record.awakening ~= nil then
			return tostring(record.awakening)
		end
		if type(record.awakened) == "boolean" then
			return record.awakened and "Awakened" or "Not awakened"
		end
		if record.requiresAwakening == true then
			return "Requires awakening"
		end
	end
	return "N/A"
end

function SkillDatabase.new(context)
	local self = {}
	self.context = context
	self.enabled = false
	self.destroyed = false
	self.records = {}
	self.meta = metadata(SkillData)
	self.records, self.meta = extract(SkillData)
	self.favoriteSet = readFavorites(context)

	function self:Init(nextContext)
		if nextContext ~= nil then
			self.context = nextContext
			self.favoriteSet = readFavorites(self.context)
		end
		return true
	end

	function self:Enable()
		self.enabled = true
		return true
	end

	function self:Disable()
		self.enabled = false
		return true
	end

	function self:Destroy()
		self:Disable()
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "SkillDatabase",
			enabled = self.enabled,
			destroyed = self.destroyed,
			count = #self.records,
			favorites = self:CountFavorites(),
			source = self.meta.source,
			lastUpdated = self.meta.lastUpdated,
		}
	end

	function self:GetMetadata()
		return copy(self.meta)
	end

	function self:All()
		return copy(self.records)
	end

	self.GetAll = self.All
	self.GetSkills = self.All
	self.GetRecords = self.All

	function self:Get(id)
		if id == nil then
			return nil
		end
		local wanted = lower(tostring(id))
		for _, record in ipairs(self.records) do
			if lower(record.id) == wanted or lower(record.name) == wanted then
				return copy(record)
			end
		end
		return nil
	end

	self.Find = self.Get

	function self:Filter(category)
		local result = {}
		for _, record in ipairs(self.records) do
			if matchesCategory(record, category) then
				table.insert(result, copy(record))
			end
		end
		return result
	end

	self.GetByCategory = self.Filter

	function self:GetCategories()
		local seen = {}
		local result = {}
		for _, record in ipairs(self.records) do
			for _, value in ipairs(categoryValues(record.category)) do
				if not seen[value] then
					seen[value] = true
					table.insert(result, value)
				end
			end
		end
		table.sort(result)
		if #result == 0 then
			table.insert(result, "All")
		end
		return result
	end

	function self:Search(query, fields)
		return searchRecords(self.records, query, fields)
	end

	function self:GetByWeapon(weaponId)
		local wanted = lower(tostring(weaponId))
		local result = {}
		for _, record in ipairs(self.records) do
			local weapon = record.weapon or record.weaponId or record.weaponType or record.requires
			local matched = false
			if type(weapon) == "table" then
				for _, value in pairs(weapon) do
					if lower(tostring(value)) == wanted then
						matched = true
						break
					end
				end
			elseif lower(tostring(weapon)) == wanted then
				matched = true
			end
			if matched then
				table.insert(result, copy(record))
			end
		end
		return result
	end

	function self:GetAwakened(value)
		local result = {}
		for _, record in ipairs(self.records) do
			if value == nil then
				table.insert(result, copy(record))
			elseif (record.awakened == true) == (value == true) then
				table.insert(result, copy(record))
			end
		end
		return result
	end

	function self:GetAwakeningStatus(record)
		return awakeningStatus(record)
	end

	function self:VerifiedFields(record)
		local result = { verified = record ~= nil and record.verified == true, cooldown = "N/A", damage = "N/A" }
		if result.verified then
			result.cooldown = record.cooldown or record.cooldownSeconds or "N/A"
			result.damage = record.damage or record.damageValue or "N/A"
		end
		return result
	end

	function self:GetFavorites()
		local result = {}
		for _, record in ipairs(self.records) do
			if self.favoriteSet[record.id] then
				table.insert(result, copy(record))
			end
		end
		return result
	end

	function self:CountFavorites()
		return #self:GetFavorites()
	end

	function self:IsFavorite(id)
		return self.favoriteSet[tostring(id)] == true
	end

	function self:SetFavorite(id, value)
		local key = tostring(id)
		if key == "" then
			return false
		end
		if value == true then
			self.favoriteSet[key] = true
		else
			self.favoriteSet[key] = nil
		end
		writeFavorites(self.context, self.favoriteSet)
		return value == true
	end

	function self:ToggleFavorite(id)
		return self:SetFavorite(id, not self:IsFavorite(id))
	end

	function self:RefreshFavorites()
		self.favoriteSet = readFavorites(self.context)
		return self:GetFavorites()
	end

	function self:Compare(a, b)
		local left = type(a) == "table" and a or self:Get(a)
		local right = type(b) == "table" and b or self:Get(b)
		local result = { a = left, b = right, fields = {}, differences = {} }
		for _, key in ipairs({ "damage", "cooldown", "keybind", "category", "type", "rarity", "source", "lastUpdated", "verified" }) do
			local valueA = left and left[key] or "N/A"
			local valueB = right and right[key] or "N/A"
			local entry = { field = key, a = valueA, b = valueB, differs = not equalValues(valueA, valueB) }
			table.insert(result.fields, entry)
			result[key] = entry
			if entry.differs then
				table.insert(result.differences, key)
			end
		end
		return result
	end

	self.GetComparison = self.Compare
	return self
end

SkillDatabase.Create = SkillDatabase.new
SkillDatabase.ReadFavorites = readFavorites
SkillDatabase.WriteFavorites = writeFavorites
SkillDatabase.AwakeningStatus = awakeningStatus

return SkillDatabase
