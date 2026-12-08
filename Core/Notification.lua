local Notification = {}

Notification.Types = { Success = "Success", Info = "Info", Warning = "Warning", Error = "Error" }

function Notification.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.events = options.events
	self.duration = options.duration or 4
	self.maxQueue = options.maxQueue or 8
	self.queue = {}
	self.handlers = {}
	self.nextId = 0
	self.timers = {}
	self.deduplicate = options.deduplicate ~= false

	local function fire(signalName, ...)
		local signal = self.events and self.events[signalName]
		if signal and type(signal.Fire) == "function" then
			pcall(signal.Fire, signal, ...)
		end
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil, "callback is required"
		end
		table.insert(self.handlers, callback)
		return {
			Disconnect = function()
				for index, handler in ipairs(self.handlers) do
					if handler == callback then
						table.remove(self.handlers, index)
						break
					end
				end
			end,
		}
	end

	function self:Show(kind, title, message, duration)
		kind = kind or "Info"
		if not Notification.Types[kind] then
			kind = "Info"
		end
		local key = kind .. "|" .. tostring(title) .. "|" .. tostring(message)
		if self.deduplicate then
			for _, item in ipairs(self.queue) do
				if item.key == key and item.active then
					return item.id, false
				end
			end
		end
		self.nextId += 1
		local item = {
			id = self.nextId,
			kind = kind,
			title = tostring(title or ""),
			message = tostring(message or ""),
			duration = duration or self.duration,
			key = key,
			active = true,
			timestamp = os.time(),
		}
		table.insert(self.queue, item)
		while #self.queue > self.maxQueue do
			self:Dismiss(self.queue[1].id)
		end
		for _, handler in ipairs(self.handlers) do
			pcall(handler, "Show", item)
		end
		fire("NotificationShown", item)
		if item.duration > 0 and type(task) == "table" and type(task.delay) == "function" then
			self.timers[item.id] = task.delay(item.duration, function()
				self:Dismiss(item.id)
			end)
		end
		return item.id, true
	end

	function self:Success(title, message, duration)
		return self:Show("Success", title, message, duration)
	end

	function self:Info(title, message, duration)
		return self:Show("Info", title, message, duration)
	end

	function self:Warn(title, message, duration)
		return self:Show("Warning", title, message, duration)
	end

	function self:Error(title, message, duration)
		return self:Show("Error", title, message, duration)
	end

	function self:Dismiss(id)
		for index, item in ipairs(self.queue) do
			if item.id == id then
				item.active = false
				table.remove(self.queue, index)
				local timer = self.timers[id]
				if timer and type(task) == "table" and type(task.cancel) == "function" then
					pcall(task.cancel, timer)
				end
				self.timers[id] = nil
				for _, handler in ipairs(self.handlers) do
					pcall(handler, "Dismiss", item)
				end
				fire("NotificationDismissed", item)
				return true
			end
		end
		return false
	end

	function self:GetQueue()
		return table.move(self.queue, 1, #self.queue, 1, {})
	end

	function self:Count()
		return #self.queue
	end

	function self:ClearAll()
		local ids = {}
		for _, item in ipairs(self.queue) do
			table.insert(ids, item.id)
		end
		for _, id in ipairs(ids) do
			self:Dismiss(id)
		end
		return true
	end

	function self:Destroy()
		self:ClearAll()
		self.handlers = {}
		self.logger = nil
	end

	return self
end

return Notification
