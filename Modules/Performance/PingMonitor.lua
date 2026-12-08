local PingMonitor = {}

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

function PingMonitor.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.optionPlayer = options.localPlayer or options.player or nil
	self.ping = nil
	self.available = false
	self.destroyed = false

	function self:ResolvePlayer()
		if self.optionPlayer ~= nil then
			return self.optionPlayer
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
			if ok and player ~= nil then
				return player
			end
		end
		return nil
	end

	function self:Sample()
		if self.destroyed then
			return nil, false
		end
		self.ping = nil
		self.available = false
		local player = self:ResolvePlayer()
		if not hasMethod(player, "GetNetworkPing") then
			return nil, false
		end
		local ok, value = pcall(player.GetNetworkPing, player)
		if not ok or type(value) ~= "number" or value ~= value or value < 0 then
			return nil, false
		end
		self.ping = value
		self.available = true
		return value, true
	end

	function self:GetPing()
		return self.ping, self.available
	end

	function self:IsAvailable()
		return self.available
	end

	function self:GetSnapshot()
		return { ping = self.ping, available = self.available }
	end

	function self:Reset()
		self.ping = nil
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

return PingMonitor
