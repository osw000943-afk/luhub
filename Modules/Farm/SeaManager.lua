local NPCDatabase = require(script.Parent.NPCDatabase)

local SeaManager = {}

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
		copy.number = NPCDatabase.ResolveSea(lookup(copy, { "number", "index", "order", "sea", "id", "name" }))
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
		local left = type(a.number) == "number" and a.number or 99
		local right = type(b.number) == "number" and b.number or 99
		if left == right then
			return tostring(a.id) < tostring(b.id)
		end
		return left < right
	end)
	return result
end

function SeaManager.Resolve(seaRef)
	return NPCDatabase.ResolveSea(seaRef)
end

function SeaManager.new(context)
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

	function self:Get(seaRef)
		local number = SeaManager.Resolve(seaRef)
		if number == nil then
			return nil
		end
		for _, record in ipairs(self.records) do
			if record.number == number then
				return shallowCopy(record)
			end
		end
		if type(seaRef) == "table" then
			return shallowCopy(seaRef)
		end
		return nil
	end

	function self:Resolve(seaRef)
		return SeaManager.Resolve(seaRef)
	end

	function self:GetName(seaRef)
		local record = self:Get(seaRef)
		if record ~= nil then
			local name = lookup(record, { "name", "Name", "title", "label", "id" })
			if name ~= nil then
				return tostring(name)
			end
		end
		local number = SeaManager.Resolve(seaRef)
		if type(number) == "number" then
			return "Sea " .. tostring(number)
		end
		return nil
	end

	function self:GetCurrent()
		if type(context) == "table" then
			local config = context.config
			if type(config) == "table" and type(config.Get) == "function" then
				for _, path in ipairs({ "farm.sea", "sea.current", "farm.currentSea" }) do
					local ok, value = pcall(config.Get, config, path)
					if ok and value ~= nil and value ~= false then
						local number = SeaManager.Resolve(value)
						if number ~= nil then
							return number
						end
					end
				end
			end
			local state = context.state
			if type(state) == "table" and type(state.Get) == "function" then
				for _, path in ipairs({ "sea.current", "farm.sea", "player.sea" }) do
					local ok, value = pcall(state.Get, state, path)
					if ok and value ~= nil and value ~= false then
						local number = SeaManager.Resolve(value)
						if number ~= nil then
							return number
						end
					end
				end
			end
		end
		return nil
	end

	function self:SetCurrent(seaRef)
		local number = SeaManager.Resolve(seaRef)
		if number == nil then
			return false, "unknown sea"
		end
		local config = type(context) == "table" and context.config or nil
		if type(config) ~= "table" or type(config.Set) ~= "function" then
			return false, "config unavailable"
		end
		if type(context.state) == "table" and type(context.state.Set) == "function" then
			pcall(context.state.Set, context.state, "sea.current", number, "SeaManager")
		end
		return pcall(config.Set, config, "farm.sea", number)
	end

	function self:GetLevelRange(seaRef)
		local record = self:Get(seaRef)
		if record == nil then
			return nil, nil
		end
		local minLevel = lookup(record, { "minLevel", "min_level", "levelMin", "levelRange.min", "range.min" })
		local maxLevel = lookup(record, { "maxLevel", "max_level", "levelMax", "levelRange.max", "range.max" })
		if type(minLevel) == "string" then
			minLevel = tonumber(string.match(minLevel, "%d+"))
		end
		if type(maxLevel) == "string" then
			maxLevel = tonumber(string.match(maxLevel, "%d+"))
		end
		return minLevel, maxLevel
	end

	function self:IsUnlocked(seaRef, playerLevel)
		local record = self:Get(seaRef)
		if record == nil then
			return nil
		end
		local required = lookup(record, { "requiredLevel", "unlockLevel", "minLevel", "unlock.level" })
		if type(required) == "string" then
			required = tonumber(string.match(required, "%d+"))
		end
		if type(required) ~= "number" then
			return nil
		end
		if type(playerLevel) ~= "number" then
			return nil
		end
		return playerLevel >= required
	end

	function self:Filter(records, seaRef)
		local wanted = SeaManager.Resolve(seaRef)
		if wanted == nil then
			return records
		end
		local result = {}
		for _, record in ipairs(records or {}) do
			local recordSea = SeaManager.Resolve(lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "world", "region" }))
			if recordSea == wanted then
				table.insert(result, record)
			end
		end
		return result
	end

	function self:GetItems(includeAll)
		local items = {}
		if includeAll then
			table.insert(items, "All Seas")
		end
		for _, record in ipairs(self.records) do
			local name = self:GetName(record)
			if name ~= nil and not table.find(items, name) then
				table.insert(items, name)
			end
		end
		return items
	end

	function self:Count()
		return #self.records
	end

	function self:GetStatus()
		return {
			records = #self.records,
			current = self:GetCurrent(),
			available = sourceData ~= nil,
			version = type(sourceData) == "table" and sourceData.version or nil,
		}
	end

	return self
end

function SeaManager.GetAll(context)
	return SeaManager.new(context):GetAll()
end

function SeaManager.Get(seaRef, context)
	return SeaManager.new(context):Get(seaRef)
end

function SeaManager.GetName(seaRef, context)
	return SeaManager.new(context):GetName(seaRef)
end

function SeaManager.Items(includeAll, context)
	return SeaManager.new(context):GetItems(includeAll)
end

return SeaManager
