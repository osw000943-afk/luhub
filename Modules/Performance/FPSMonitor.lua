local FPSMonitor = {}

local DEFAULT_HISTORY = 120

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

function FPSMonitor.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.history = {}
	self.frameTime = nil
	self.fps = nil
	self.samples = 0
	self.destroyed = false
	self.historySize = DEFAULT_HISTORY

	local config = context and context.config
	if hasMethod(config, "Get") then
		local ok, value = pcall(config.Get, config, "performance.historySize", DEFAULT_HISTORY)
		if ok and type(value) == "number" then
			self.historySize = math.floor(value)
		end
	end
	if type(options.historySize) == "number" then
		self.historySize = math.floor(options.historySize)
	end
	if self.historySize < 1 then
		self.historySize = 1
	end

	function self:SetHistorySize(size)
		size = tonumber(size) or DEFAULT_HISTORY
		if size < 1 then
			size = 1
		end
		self.historySize = math.floor(size)
		while #self.history > self.historySize do
			table.remove(self.history, 1)
		end
		return self.historySize
	end

	function self:GetHistorySize()
		return self.historySize
	end

	function self:Sample(dt)
		if self.destroyed then
			return self.fps
		end
		if type(dt) ~= "number" or dt ~= dt or dt <= 0 then
			return self.fps
		end
		self.frameTime = dt
		table.insert(self.history, dt)
		while #self.history > self.historySize do
			table.remove(self.history, 1)
		end
		self.samples += 1
		local total = 0
		for _, value in ipairs(self.history) do
			total += value
		end
		self.fps = total > 0 and (#self.history / total) or nil
		return self.fps
	end

	function self:GetFPS()
		return self.fps
	end

	function self:GetFrameTime()
		return self.frameTime
	end

	function self:GetHistory()
		return table.move(self.history, 1, #self.history, 1, {})
	end

	function self:GetSamples()
		return self.samples
	end

	function self:GetStats()
		return {
			fps = self.fps,
			frameTime = self.frameTime,
			samples = self.samples,
			historySize = self.historySize,
			history = self:GetHistory(),
		}
	end

	function self:Reset()
		table.clear(self.history)
		self.frameTime = nil
		self.fps = nil
		self.samples = 0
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

return FPSMonitor
