local Logger = {}

Logger.Level = {
	DEBUG = 1,
	INFO = 2,
	WARN = 3,
	ERROR = 4,
	CRITICAL = 5,
}

local LEVEL_NAMES = {
	[1] = "DEBUG",
	[2] = "INFO",
	[3] = "WARN",
	[4] = "ERROR",
	[5] = "CRITICAL",
}

local subscribers = {}

local function shallowCopy(source)
	local result = {}
	for key, value in pairs(source) do
		result[key] = value
	end
	return result
end

function Logger.Subscribe(callback)
	local entry = { callback = callback, active = true }
	table.insert(subscribers, entry)
	return {
		Disconnect = function()
			entry.active = false
		end,
		Connected = function()
			return entry.active
		end,
	}
end

function Logger.ClearSubscribers()
	table.clear(subscribers)
end

local function timestamp()
	local ok, value = pcall(function()
		return os.date("!%Y-%m-%dT%H:%M:%SZ", os.time())
	end)
	if ok and type(value) == "string" then
		return value
	end
	return tostring(os.time())
end

local function trace()
	local ok, value = pcall(debug.traceback, "", 4)
	if ok and type(value) == "string" then
		return value
	end
	return ""
end

function Logger.new(name, options)
	options = options or {}
	local self = {}
	self.name = name or "unknown"
	self.level = options.level or Logger.Level.INFO
	self.maxHistory = options.maxHistory or 500
	self.history = {}
	self.counts = { DEBUG = 0, INFO = 0, WARN = 0, ERROR = 0, CRITICAL = 0 }
	self.silent = options.silent == true

	function self:SetLevel(level)
		if type(level) == "string" then
			level = Logger.Level[string.upper(level)]
		end
		if type(level) == "number" and level >= 1 and level <= 5 then
			self.level = level
			return true
		end
		return false
	end

	function self:GetLevel()
		return self.level
	end

	function self:Log(level, message, data)
		if level < self.level then
			return nil
		end
		local name = LEVEL_NAMES[level] or "INFO"
		local okMessage, text = pcall(tostring, message)
		if not okMessage then
			text = "<unprintable message>"
		end
		local record = {
			timestamp = timestamp(),
			level = name,
			module = self.name,
			message = text,
			data = data,
			trace = level >= Logger.Level.ERROR and trace() or nil,
		}
		self.counts[name] = self.counts[name] + 1
		table.insert(self.history, record)
		while #self.history > self.maxHistory do
			table.remove(self.history, 1)
		end
		for index = #subscribers, 1, -1 do
			local entry = subscribers[index]
			if not entry.active then
				table.remove(subscribers, index)
			else
				pcall(entry.callback, record)
			end
		end
		if not self.silent and type(print) == "function" then
			pcall(print, string.format("[%s] [%s/%s] %s", record.timestamp, self.name, name, text))
		end
		return record
	end

	function self:Debug(message, data)
		return self:Log(Logger.Level.DEBUG, message, data)
	end

	function self:Info(message, data)
		return self:Log(Logger.Level.INFO, message, data)
	end

	function self:Warn(message, data)
		return self:Log(Logger.Level.WARN, message, data)
	end

	function self:Error(message, data)
		return self:Log(Logger.Level.ERROR, message, data)
	end

	function self:Critical(message, data)
		return self:Log(Logger.Level.CRITICAL, message, data)
	end

	function self:GetHistory()
		return table.move(self.history, 1, #self.history, 1, {})
	end

	function self:GetCounts()
		return shallowCopy(self.counts)
	end

	function self:Export()
		local lines = {
			string.format("# Luhub diagnostics export"),
			string.format("module=%s level=%s generated=%s", self.name, LEVEL_NAMES[self.level], timestamp()),
		}
		for key, value in pairs(self.counts) do
			table.insert(lines, string.format("count.%s=%d", key, value))
		end
		for index, record in ipairs(self.history) do
			table.insert(
				lines,
				string.format(
					"%03d | %s | %s | %s | %s",
					index,
					record.timestamp,
					record.module,
					record.level,
					record.message
				)
			)
			if record.data ~= nil then
				table.insert(lines, "      data=" .. tostring(record.data))
			end
			if record.trace and record.trace ~= "" then
				table.insert(lines, "      trace=" .. record.trace:gsub("\n", " | "))
			end
		end
		return table.concat(lines, "\n")
	end

	function self:Clear()
		table.clear(self.history)
		self.counts = { DEBUG = 0, INFO = 0, WARN = 0, ERROR = 0, CRITICAL = 0 }
	end

	function self:Destroy()
		self.silent = true
		self:Clear()
	end

	return self
end

return Logger
