local MemoryMonitor = {}

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function resolveArgs(first, second)
	local context = nil
	local options = {}
	if type(first) == "table" then
		if first.config or first.services or first.ui or first.events or first.logger or first.errors or first.cleanup or first.context then
			context = first
		else
			options = first
		end
	end
	if type(second) == "table" then
		options = second
	end
	if context == nil and type(options.context) == "table" then
		context = options.context
	end
	return context, options
end

function MemoryMonitor.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.memory = nil
	self.available = false
	self.destroyed = false

	function self:IsSupported()
		return type(collectgarbage) == "function"
	end

	function self:Sample()
		if self.destroyed then
			return nil, false
		end
		self.memory = nil
		self.available = false
		if type(collectgarbage) ~= "function" then
			return nil, false
		end
		local ok, kilobytes = pcall(collectgarbage, "count")
		if not ok or type(kilobytes) ~= "number" or kilobytes ~= kilobytes then
			return nil, false
		end
		self.memory = kilobytes
		self.available = true
		return kilobytes, true
	end

	function self:GetMemory()
		return self.memory, self.available
	end

	function self:GetMemoryKB()
		return self.memory, self.available
	end

	function self:IsAvailable()
		return self.available
	end

	function self:GetSnapshot()
		return { memory = self.memory, available = self.available }
	end

	function self:Reset()
		self.memory = nil
		self.available = false
		return true
	end

	function self:Destroy()
		self:Reset()
		self.destroyed = true
		self.context = nil
		return true
	end

	return self
end

return MemoryMonitor
