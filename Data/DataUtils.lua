local DataUtils = {
	version = 1,
	lastUpdated = "2026-12-08",
	source = "Luhub v6 internal helper; no external game data",
	entries = {},
}

local function recordsToArray(records)
	if type(records) ~= "table" then
		return {}
	end
	local result = {}
	if type(records[1]) == "table" then
		for _, record in ipairs(records) do
			table.insert(result, record)
		end
		return result
	end
	local keys = {}
	for key, record in pairs(records) do
		if type(record) == "table" then
			table.insert(keys, key)
		end
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	for _, key in ipairs(keys) do
		table.insert(result, records[key])
	end
	return result
end

function DataUtils.Index(entries, key)
	key = key or "id"
	local index = {}
	local isArray = type(entries) == "table" and type(entries[1]) == "table"
	for _, record in ipairs(recordsToArray(entries)) do
		local id = record[key]
		if type(id) ~= "string" and type(id) ~= "number" then
			id = record.id
		end
		if type(id) == "string" or type(id) == "number" then
			index[id] = record
		end
	end
	if type(entries) == "table" and not isArray then
		for mapKey, record in pairs(entries) do
			if type(record) == "table" and (type(mapKey) == "string" or type(mapKey) == "number") and index[mapKey] == nil then
				index[mapKey] = record
			end
		end
	end
	return index
end

function DataUtils.All(records)
	return recordsToArray(records)
end

local function matches(record, predicate)
	if type(predicate) == "function" then
		local ok, result = pcall(predicate, record)
		return ok and result == true
	end
	if type(predicate) == "table" then
		for key, value in pairs(predicate) do
			if record[key] ~= value then
				return false
			end
		end
		return true
	end
	return false
end

function DataUtils.Find(records, predicate)
	for _, record in ipairs(recordsToArray(records)) do
		if matches(record, predicate) then
			return record
		end
	end
	return nil
end

function DataUtils.Filter(records, predicate)
	local result = {}
	for _, record in ipairs(recordsToArray(records)) do
		if matches(record, predicate) then
			table.insert(result, record)
		end
	end
	return result
end

function DataUtils.Search(records, query, fields)
	local needle = type(query) == "string" and string.lower(query) or ""
	if needle == "" then
		return {}
	end
	local searchFields = {}
	if type(fields) == "string" then
		table.insert(searchFields, fields)
	elseif type(fields) == "table" then
		for _, field in ipairs(fields) do
			table.insert(searchFields, field)
		end
	end
	local result = {}
	for _, record in ipairs(recordsToArray(records)) do
		local found = false
		if #searchFields == 0 then
			for _, value in pairs(record) do
				if type(value) == "string" and string.find(string.lower(value), needle, 1, true) then
					found = true
					break
				end
			end
		else
			for _, field in ipairs(searchFields) do
				local value = record[field]
				if type(value) == "string" or type(value) == "number" then
					if string.find(string.lower(tostring(value)), needle, 1, true) then
						found = true
						break
					end
				end
			end
		end
		if found then
			table.insert(result, record)
		end
	end
	return result
end

function DataUtils.Sort(records, field)
	field = field or "id"
	local result = recordsToArray(records)
	table.sort(result, function(a, b)
		local left, right = a[field], b[field]
		local leftId = tostring(a.id or "")
		local rightId = tostring(b.id or "")
		if left == nil and right == nil then
			return leftId < rightId
		end
		if left == nil then
			return false
		end
		if right == nil then
			return true
		end
		if type(left) == "number" and type(right) == "number" then
			if left == right then
				return leftId < rightId
			end
			return left < right
		end
		local leftText, rightText = tostring(left), tostring(right)
		if leftText == rightText then
			return leftId < rightId
		end
		return leftText < rightText
	end)
	return result
end

return DataUtils
