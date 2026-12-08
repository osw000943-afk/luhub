local AnimationManager = {}

local function configGet(context, path, fallback)
	local config = context and context.config
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return fallback
	end
	local ok, value = pcall(config.Get, config, path)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

local function getProp(instance, property)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance[property]
	end)
	if ok then
		return value
	end
	return nil
end

local function setProp(instance, property, value)
	if instance == nil then
		return false
	end
	return pcall(function()
		instance[property] = value
	end)
end

local function clamp01(value)
	return math.max(0, math.min(1, value))
end

local function lerpValue(from, to, alpha)
	if type(from) == "number" and type(to) == "number" then
		return from + (to - from) * alpha
	end
	if type(from) == "table" and type(to) == "table" and type(from.Lerp) == "function" then
		local ok, value = pcall(from.Lerp, from, to, alpha)
		if ok then
			return value
		end
	end
	if type(from) == "table" and type(to) == "table" then
		local result = {}
		for key, value in pairs(to) do
			if type(value) == "number" and type(from[key]) == "number" then
				result[key] = from[key] + (value - from[key]) * alpha
			else
				result[key] = value
			end
		end
		for key, value in pairs(from) do
			if result[key] == nil then
				result[key] = value
			end
		end
		return result
	end
	return to
end

local function getClock()
	if type(os) == "table" and type(os.clock) == "function" then
		return os.clock
	end
	if type(tick) == "function" then
		return tick
	end
	return nil
end

local function transparencyProperty(instance)
	for _, name in ipairs({ "ImageTransparency", "TextTransparency", "BackgroundTransparency", "Transparency" }) do
		local value = getProp(instance, name)
		if type(value) == "number" then
			return name
		end
	end
	return nil
end

function AnimationManager.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.tweens = {}
	self.destroyed = false

	local function finish(record)
		if not record.active then
			return
		end
		record.active = false
		if self.tweens[record.instance] == record then
			self.tweens[record.instance] = nil
		end
		if type(record.onDone) == "function" then
			pcall(record.onDone)
		end
	end

	local function stopRecord(record)
		if not record then
			return
		end
		record.active = false
		if self.tweens[record.instance] == record then
			self.tweens[record.instance] = nil
		end
		if record.connection and type(record.connection.Disconnect) == "function" then
			pcall(record.connection.Disconnect)
		end
		if record.tween and type(record.tween.Cancel) == "function" then
			pcall(record.tween.Cancel)
		end
		if record.thread and type(task) == "table" and type(task.cancel) == "function" then
			pcall(task.cancel, record.thread)
		end
		record.connection = nil
		record.tween = nil
		record.thread = nil
	end

	function self:Cancel(instance)
		if instance == nil then
			return false
		end
		local record = self.tweens[instance]
		if not record then
			return false
		end
		stopRecord(record)
		return true
	end

	function self:Tween(instance, properties, duration, onDone)
		if self.destroyed or type(instance) ~= "table" or type(properties) ~= "table" then
			return false
		end
		self:Cancel(instance)
		duration = tonumber(duration) or 0.2
		if duration < 0 then
			duration = 0
		end
		local speed = tonumber(configGet(context, "ui.animationSpeed", 1)) or 1
		if speed <= 0 then
			for property, value in pairs(properties) do
				setProp(instance, property, value)
			end
			if type(onDone) == "function" then
				pcall(onDone)
			end
			return true
		end
		duration = duration / speed

		local record = {
			instance = instance,
			active = true,
			onDone = onDone,
		}
		self.tweens[instance] = record

		local services = context.services or {}
		local tweenService = services.TweenService
		local canUseTweenService = type(tweenService) == "table"
			and type(tweenService.Create) == "function"
			and type(TweenInfo) == "table"
			and type(TweenInfo.new) == "function"
		if canUseTweenService then
			local okInfo, tweenInfo = pcall(TweenInfo.new, duration)
			if okInfo and tweenInfo ~= nil then
				local okTween, tween = pcall(tweenService.Create, tweenService, instance, tweenInfo, properties)
				if okTween and type(tween) == "table" then
					record.tween = tween
					if type(tween.Completed) == "table" and type(tween.Completed.Connect) == "function" then
						local okConnect, connection = pcall(tween.Completed.Connect, tween.Completed, function()
							finish(record)
						end)
						if okConnect and connection ~= nil then
							record.connection = connection
						end
					end
					if type(tween.Play) == "function" then
						pcall(tween.Play, tween)
					else
						finish(record)
					end
					return true
				end
			end
		end

		local fromValues = {}
		for property, value in pairs(properties) do
			fromValues[property] = getProp(instance, property)
		end

		local clock = getClock()
		local hasTask = type(task) == "table" and type(task.spawn) == "function" and type(task.wait) == "function"
		if not clock or not hasTask then
			for property, value in pairs(properties) do
				setProp(instance, property, value)
			end
			finish(record)
			return true
		end

		local started = clock()
		local thread = task.spawn(function()
			local iterations = 0
			while record.active do
				iterations += 1
				local elapsed = clock() - started
				local alpha = duration <= 0 and 1 or clamp01(elapsed / duration)
				if iterations > 600 then
					alpha = 1
				end
				for property, target in pairs(properties) do
					local from = fromValues[property]
					setProp(instance, property, alpha >= 1 and target or lerpValue(from, target, alpha))
				end
				if alpha >= 1 then
					break
				end
				task.wait()
			end
			finish(record)
		end)
		record.thread = thread
		return true
	end

	function self:FadeIn(instance, duration)
		local property = transparencyProperty(instance)
		if not property then
			return false
		end
		setProp(instance, property, 1)
		return self:Tween(instance, { [property] = 0 }, duration)
	end

	function self:FadeOut(instance, duration)
		local property = transparencyProperty(instance)
		if not property then
			return false
		end
		setProp(instance, property, 0)
		return self:Tween(instance, { [property] = 1 }, duration)
	end

	function self:Slide(instance, from, to, duration, onDone)
		if type(instance) ~= "table" then
			return false
		end
		if from ~= nil then
			setProp(instance, "Position", from)
		end
		return self:Tween(instance, { Position = to }, duration, onDone)
	end

	function self:Destroy()
		self.destroyed = true
		for instance, record in pairs(self.tweens) do
			stopRecord(record)
			self.tweens[instance] = nil
		end
		self.context = nil
	end

	return self
end

return AnimationManager
