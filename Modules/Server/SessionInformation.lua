local SessionInformation = {}

local NA = "N/A"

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

local function resolvePlayer(context, options)
	if options.player ~= nil then
		return options.player
	end
	local services = context and context.services
	if services and services.LocalPlayer ~= nil then
		return services.LocalPlayer
	end
	local players = services and services.Players
	if players ~= nil then
		local ok, player = pcall(function()
			return players.LocalPlayer
		end)
		if ok then
			return player
		end
	end
	return nil
end

local function formatDuration(seconds)
	if type(seconds) ~= "number" then
		return NA
	end
	local value = math.max(0, math.floor(seconds))
	local hours = math.floor(value / 3600)
	local minutes = math.floor((value % 3600) / 60)
	local remainder = value % 60
	if hours > 0 then
		return string.format("%02d:%02d:%02d", hours, minutes, remainder)
	end
	return string.format("%02d:%02d", minutes, remainder)
end

function SessionInformation.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.startTime = options.startTime or nil
	if self.startTime == nil then
		local ok, now = pcall(os.time)
		if ok and type(now) == "number" then
			self.startTime = now
		end
	end

	function self:SetStartTime(value)
		if type(value) == "number" then
			self.startTime = value
			return true
		end
		return false
	end

	function self:GetDuration()
		if type(self.startTime) ~= "number" then
			return nil
		end
		local ok, now = pcall(os.time)
		if not ok or type(now) ~= "number" then
			return nil
		end
		return math.max(0, now - self.startTime)
	end

	function self:ResolvePlayer()
		return resolvePlayer(context, options)
	end

	function self:ReadPlayerField(field)
		local player = self:ResolvePlayer()
		if player == nil then
			return NA
		end
		local ok, value = pcall(function()
			return player[field]
		end)
		if ok and value ~= nil and value ~= "" then
			return value
		end
		return NA
	end

	function self:Refresh()
		if self.destroyed then
			return self:GetData()
		end
		local duration = self:GetDuration()
		self.data = {
			duration = duration or NA,
			durationText = formatDuration(duration),
			playerName = self:ReadPlayerField("Name"),
			displayName = self:ReadPlayerField("DisplayName"),
			userId = self:ReadPlayerField("UserId"),
			sessionStarted = type(self.startTime) == "number" and self.startTime or NA,
		}
		return self:GetData()
	end

	function self:GetData()
		if type(self.data) ~= "table" then
			self:Refresh()
			return self.data
		end
		return {
			duration = self.data.duration,
			durationText = self.data.durationText,
			playerName = self.data.playerName,
			displayName = self.data.displayName,
			userId = self.data.userId,
			sessionStarted = self.data.sessionStarted,
		}
	end

	function self:GetDisplay()
		local data = self:GetData()
		return {
			"Session Time: " .. tostring(data.durationText),
			"Player: " .. tostring(data.playerName),
			"Display Name: " .. tostring(data.displayName),
			"User ID: " .. tostring(data.userId),
		}
	end

	function self:Destroy()
		self.destroyed = true
		self.context = nil
		return true
	end

	self:Refresh()
	return self
end

SessionInformation.formatDuration = formatDuration

return SessionInformation
