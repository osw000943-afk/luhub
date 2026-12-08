local ErrorHandler = {}

function ErrorHandler.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.events = options.events
	self.errors = {}
	self.count = 0
	self.limit = options.limit or 200
	self.listeners = {}

	local function notify(record)
		for index = #self.listeners, 1, -1 do
			local callback = self.listeners[index]
			if callback then
				pcall(callback, record)
			end
		end
	end

	function self:Report(err, moduleName, context)
		local ok, trace = pcall(debug.traceback, "", 3)
		if not ok then
			trace = ""
		end
		local record = {
			id = self.count + 1,
			timestamp = os.time(),
			module = moduleName or "unknown",
			message = tostring(err),
			context = context,
			trace = trace,
		}
		self.count += 1
		table.insert(self.errors, record)
		while #self.errors > self.limit do
			table.remove(self.errors, 1)
		end
		if self.logger then
			self.logger:Error(string.format("[%s] %s", record.module, record.message), context)
		end
		if self.events and type(self.events.ErrorReported) == "table" then
			pcall(self.events.ErrorReported.Fire, self.events.ErrorReported, record)
		end
		notify(record)
		return record
	end

	function self:Capture(callback, moduleName, context, ...)
		local args = table.pack(...)
		local results = table.pack(pcall(callback, table.unpack(args, 1, args.n)))
		if not results[1] then
			self:Report(results[2], moduleName, context)
			return false, results[2]
		end
		return true, table.unpack(results, 2, results.n)
	end

	function self:Wrap(callback, moduleName, context)
		return function(...)
			return self:Capture(callback, moduleName, context, ...)
		end
	end

	function self:GetErrors()
		return table.move(self.errors, 1, #self.errors, 1, {})
	end

	function self:GetCount()
		return self.count
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil, "callback is required"
		end
		table.insert(self.listeners, callback)
		return {
			Disconnect = function()
				for index, entry in ipairs(self.listeners) do
					if entry == callback then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	function self:Export()
		local lines = { "# Luhub error report", "count=" .. tostring(self.count) }
		for _, record in ipairs(self.errors) do
			table.insert(
				lines,
				string.format("%d | %s | %s | %s", record.id, os.date("!%Y-%m-%dT%H:%M:%SZ", record.timestamp), record.module, record.message)
			)
			if record.trace and record.trace ~= "" then
				table.insert(lines, "  " .. record.trace:gsub("\n", " | "))
			end
		end
		return table.concat(lines, "\n")
	end

	function self:Clear()
		table.clear(self.errors)
	end

	function self:Destroy()
		self.listeners = {}
		self.logger = nil
	end

	return self
end

return ErrorHandler
