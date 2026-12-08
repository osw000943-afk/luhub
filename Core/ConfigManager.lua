local ConfigManager = {}

local DEFAULT_DEBOUNCE = 0.5

local function splitPath(path)
	if type(path) ~= "string" or path == "" then
		return {}
	end
	local parts = {}
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	return parts
end

local function getPath(source, path)
	local node = source
	for _, key in ipairs(splitPath(path)) do
		if type(node) ~= "table" then
			return nil
		end
		node = node[key]
	end
	return node
end

local function setPath(source, path, value)
	local parts = splitPath(path)
	if #parts == 0 then
		return false
	end
	local node = source
	for index = 1, #parts - 1 do
		local key = parts[index]
		if type(node[key]) ~= "table" then
			node[key] = {}
		end
		node = node[key]
	end
	node[parts[#parts]] = value
	return true
end

local function deletePath(source, path)
	local parts = splitPath(path)
	if #parts == 0 then
		return false
	end
	local node = source
	for index = 1, #parts - 1 do
		node = node and node[parts[index]]
		if type(node) ~= "table" then
			return false
		end
	end
	node[parts[#parts]] = nil
	return true
end

local function deepCopy(value, seen)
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
		result[deepCopy(key, seen)] = deepCopy(child, seen)
	end
	return result
end

local function deepMerge(target, source)
	for key, value in pairs(source) do
		if type(value) == "table" and type(target[key]) == "table" then
			deepMerge(target[key], value)
		elseif type(value) == "table" then
			target[key] = deepCopy(value)
		elseif target[key] == nil then
			target[key] = value
		end
	end
	return target
end

local function valueType(value)
	if typeof then
		local kind = typeof(value)
		if kind ~= nil then
			return kind
		end
	end
	return type(value)
end

function ConfigManager.MemoryStorage()
	local store = { value = nil }
	return {
		Read = function()
			return store.value
		end,
		Write = function(payload)
			store.value = payload
			return true
		end,
		Clear = function()
			store.value = nil
		end,
	}
end

function ConfigManager.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.http = options.http
	self.storage = options.storage or ConfigManager.MemoryStorage()
	self.defaults = deepCopy(options.defaults or {})
	self.schema = options.schema or {}
	self.version = options.version or self.defaults.version or 1
	self.migrations = options.migrations or {}
	self.debounce = options.debounce or DEFAULT_DEBOUNCE
	self.strict = options.strict == true
	self.data = deepCopy(self.defaults)
	self.data.version = self.version
	self.listeners = {}
	self.pending = false
	self.pendingThread = nil
	self.lastError = nil
	self.loaded = false

	local function log(level, message, detail)
		if self.logger and self.logger[level] then
			self.logger[level](self.logger, message, detail)
		end
	end

	local function notify(path, value)
		for listenerPath, callbacks in pairs(self.listeners) do
			if listenerPath == path or listenerPath == "*" or (listenerPath ~= "*" and string.sub(path, 1, #listenerPath + 1) == listenerPath .. ".") then
				for index = #callbacks, 1, -1 do
					local callback = callbacks[index]
					if callback == nil then
						table.remove(callbacks, index)
					else
						pcall(callback, value, path)
					end
				end
			end
		end
	end

	function self:Validate(data)
		local errors = {}
		if type(self.schema) == "function" then
			local ok, err = self.schema(data)
			if not ok then
				table.insert(errors, tostring(err))
			end
		else
			for path, rule in pairs(self.schema) do
				local value = getPath(data, path)
				local expected = rule.type
				if value == nil then
					if rule.required then
						table.insert(errors, path .. ": missing required value")
					end
				elseif expected and valueType(value) ~= expected then
					table.insert(errors, string.format("%s: expected %s, got %s", path, expected, valueType(value)))
				else
					if type(value) == "number" and rule.min ~= nil and value < rule.min then
						table.insert(errors, string.format("%s: below minimum %s", path, tostring(rule.min)))
					end
					if type(value) == "number" and rule.max ~= nil and value > rule.max then
						table.insert(errors, string.format("%s: above maximum %s", path, tostring(rule.max)))
					end
					if rule.enum and not table.find(rule.enum, value) then
						table.insert(errors, path .. ": value is not in enum")
					end
					if type(rule.validate) == "function" then
						local ok, err = pcall(rule.validate, value)
						if not ok or err == false then
							table.insert(errors, path .. ": custom validation failed")
						end
					end
				end
			end
		end
		return #errors == 0, errors
	end

	local function normalise(data)
		if type(data) ~= "table" then
			return nil, "config root must be a table"
		end
		if type(data.config) == "table" then
			deepMerge(data, data.config)
			data.config = nil
		end
		if type(data.settings) == "table" then
			deepMerge(data, data.settings)
			data.settings = nil
		end
		if type(data.version) ~= "number" then
			data.version = 1
		end
		local current = data.version
		for _ = 1, 50 do
			if current >= self.version then
				break
			end
			local migration = self.migrations[current]
			if type(migration) ~= "function" then
				data.version = self.version
				break
			end
			local ok, migrated = pcall(migration, data)
			if not ok then
				return nil, "migration from v" .. tostring(current) .. " failed: " .. tostring(migrated)
			end
			if type(migrated) == "table" then
				data = migrated
			end
			current += 1
			data.version = current
		end
		data.version = self.version
		deepMerge(data, self.defaults)
		local ok, errors = self:Validate(data)
		if not ok then
			if self.strict then
				return nil, table.concat(errors, "; ")
			end
			for _, message in ipairs(errors) do
				log("Warn", "config validation: " .. message)
			end
		end
		return data
	end

	local function decode(payload)
		if payload == nil or payload == "" then
			return nil, nil
		end
		if type(payload) == "table" then
			return deepCopy(payload)
		end
		if type(payload) ~= "string" then
			return nil, "unsupported payload type"
		end
		if not self.http or type(self.http.JSONDecode) ~= "function" then
			return nil, "HttpService is required to decode JSON"
		end
		local ok, result = pcall(function()
			return self.http:JSONDecode(payload)
		end)
		if not ok then
			return nil, "invalid JSON: " .. tostring(result)
		end
		if type(result) ~= "table" then
			return nil, "JSON root must be an object"
		end
		return result
	end

	function self:Load()
		local payload
		local ok, err = pcall(function()
			return self.storage:Read()
		end)
		if not ok then
			self.lastError = "storage read failed: " .. tostring(err)
			log("Warn", self.lastError)
			self.data = deepCopy(self.defaults)
			self.data.version = self.version
			self.loaded = true
			return false, self.lastError
		end
		payload = err
		local decoded, decodeError = decode(payload)
		if decodeError then
			self.lastError = decodeError
			log("Warn", "config recovery: " .. decodeError)
			self.data = deepCopy(self.defaults)
			self.data.version = self.version
			self.loaded = true
			self:SaveNow()
			return false, decodeError
		end
		if decoded == nil then
			self.data = deepCopy(self.defaults)
			self.data.version = self.version
			self.loaded = true
			return true
		end
		local normalised, normaliseError = normalise(decoded)
		if not normalised then
			self.lastError = normaliseError
			log("Warn", "config recovery: " .. normaliseError)
			self.data = deepCopy(self.defaults)
			self.data.version = self.version
			self.loaded = true
			return false, normaliseError
		end
		self.data = normalised
		self.loaded = true
		self.lastError = nil
		log("Info", string.format("config loaded (v%d)", self.data.version))
		return true
	end

	function self:SaveNow()
		if not self.http or type(self.http.JSONEncode) ~= "function" then
			self.lastError = "HttpService is required to encode JSON"
			return false, self.lastError
		end
		local ok, payload = pcall(function()
			return self.http:JSONEncode(self.data)
		end)
		if not ok then
			self.lastError = "JSON encode failed: " .. tostring(payload)
			return false, self.lastError
		end
		local writeOk, writeErr = pcall(function()
			return self.storage:Write(payload)
		end)
		if not writeOk or writeErr == false then
			self.lastError = "storage write failed: " .. tostring(writeErr)
			return false, self.lastError
		end
		self.pending = false
		self.pendingThread = nil
		self.lastError = nil
		return true
	end

	function self:Save()
		self.pending = true
		if self.pendingThread and type(task) == "table" and type(task.cancel) == "function" then
			pcall(task.cancel, self.pendingThread)
		end
		if type(task) ~= "table" or type(task.delay) ~= "function" then
			return self:SaveNow()
		end
		self.pendingThread = task.delay(self.debounce, function()
			if self.pending then
				self:SaveNow()
			end
		end)
		return true
	end

	function self:Flush()
		if self.pending then
			return self:SaveNow()
		end
		return true
	end

	function self:Get(path, fallback)
		if path == nil or path == "" then
			return deepCopy(self.data)
		end
		local value = getPath(self.data, path)
		if value == nil then
			return fallback
		end
		if type(value) == "table" then
			return deepCopy(value)
		end
		return value
	end

	function self:Set(path, value, options)
		if type(path) ~= "string" or path == "" then
			return false, "invalid path"
		end
		options = options or {}
		local old = getPath(self.data, path)
		if old == value then
			return true
		end
		if not setPath(self.data, path, value) then
			return false, "invalid path"
		end
		if not options.silent then
			notify(path, value)
			self:Save()
		end
		return true
	end

	function self:Delete(path)
		if not deletePath(self.data, path) then
			return false, "invalid path"
		end
		notify(path, nil)
		self:Save()
		return true
	end

	function self:Reset()
		self.data = deepCopy(self.defaults)
		self.data.version = self.version
		self:SaveNow()
		notify("*", self.data)
		return true
	end

	function self:Export()
		if not self.http or type(self.http.JSONEncode) ~= "function" then
			return nil, "HttpService is required to export"
		end
		local ok, payload = pcall(function()
			return self.http:JSONEncode(self.data)
		end)
		if not ok then
			return nil, tostring(payload)
		end
		return payload
	end

	function self:Import(payload, options)
		options = options or {}
		local decoded, err = decode(payload)
		if err then
			return false, err
		end
		local normalised, normaliseError = normalise(decoded)
		if not normalised then
			return false, normaliseError
		end
		self.data = normalised
		notify("*", self.data)
		if options.save then
			self:SaveNow()
		end
		return true
	end

	function self:Subscribe(path, callback)
		if type(callback) ~= "function" then
			return nil, "callback is required"
		end
		self.listeners[path] = self.listeners[path] or {}
		table.insert(self.listeners[path], callback)
		return {
			Disconnect = function()
				local callbacks = self.listeners[path]
				if not callbacks then
					return
				end
				for index, entry in ipairs(callbacks) do
					if entry == callback then
						table.remove(callbacks, index)
						break
					end
				end
			end,
		}
	end

	function self:GetVersion()
		return self.data.version
	end

	function self:GetRaw()
		return deepCopy(self.data)
	end

	function self:GetLastError()
		return self.lastError
	end

	function self:Destroy()
		self:Flush()
		self.listeners = {}
		self.logger = nil
	end

	return self
end

return ConfigManager
