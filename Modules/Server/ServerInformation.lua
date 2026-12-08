local ServerInformation = {}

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

local NA = "N/A"

local function readGameValue(key)
	local ok, value = pcall(function()
		if game == nil then
			return nil
		end
		return game[key]
	end)
	if ok and value ~= nil and value ~= "" then
		return value
	end
	return NA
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

function ServerInformation.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.data = {
		jobId = NA,
		placeId = NA,
		ping = NA,
		playerCount = NA,
		connectionStatus = NA,
	}

	function self:ResolvePlayer()
		return resolvePlayer(context, options)
	end

	function self:ReadPing()
		local player = self:ResolvePlayer()
		if not hasMethod(player, "GetNetworkPing") then
			return nil
		end
		local ok, value = pcall(player.GetNetworkPing, player)
		if ok and type(value) == "number" and value == value and value >= 0 then
			return value
		end
		return nil
	end

	function self:ReadPlayerCount()
		local services = context and context.services
		local players = services and services.Players
		if not hasMethod(players, "GetPlayers") then
			return nil
		end
		local ok, list = pcall(players.GetPlayers, players)
		if ok and type(list) == "table" then
			return #list
		end
		return nil
	end

	function self:Refresh()
		if self.destroyed then
			return self:GetData()
		end
		local ping = self:ReadPing()
		local playerCount = self:ReadPlayerCount()
		self.data.jobId = readGameValue("JobId")
		self.data.placeId = readGameValue("PlaceId")
		self.data.ping = ping or NA
		self.data.playerCount = playerCount or NA
		self.data.connectionStatus = ping ~= nil and "Connected" or NA
		return self:GetData()
	end

	function self:GetData()
		return {
			jobId = self.data.jobId,
			placeId = self.data.placeId,
			ping = self.data.ping,
			playerCount = self.data.playerCount,
			connectionStatus = self.data.connectionStatus,
		}
	end

	function self:GetDisplay()
		return {
			"Job ID: " .. tostring(self.data.jobId),
			"Place ID: " .. tostring(self.data.placeId),
			"Ping: " .. tostring(self.data.ping),
			"Players: " .. tostring(self.data.playerCount),
			"Connection: " .. tostring(self.data.connectionStatus),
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

return ServerInformation
