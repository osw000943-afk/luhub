local PlayerData = {
	version = 1,
	lastUpdated = "2026-12-08",
	source = "Local Roblox client state only; no game data is inferred or fetched",
	entries = {},
}

local MODULE_NAME = "PlayerData"

local STAT_FIELDS = {
	"level",
	"exp",
	"max_exp",
	"beli",
	"fragments",
	"bounty",
	"honor",
	"race",
	"melee",
	"sword",
	"gun",
	"fruit",
	"weapon",
}

local STAT_ALIASES = {
	level = "level",
	lvl = "level",
	experiencelevel = "level",
	exp = "exp",
	experience = "exp",
	xp = "exp",
	maxexp = "max_exp",
	expmax = "max_exp",
	expneeded = "max_exp",
	exptonext = "max_exp",
	maxexperience = "max_exp",
	experienceneeded = "max_exp",
	nextlevelexp = "max_exp",
	beli = "beli",
	money = "beli",
	cash = "beli",
	fragments = "fragments",
	fragment = "fragments",
	bounty = "bounty",
	honor = "honor",
	honour = "honor",
	race = "race",
	melee = "melee",
	meleelevel = "melee",
	sword = "sword",
	swordlevel = "sword",
	gun = "gun",
	gunlevel = "gun",
	fruit = "fruit",
	fruitlevel = "fruit",
	weapon = "weapon",
}

local FIELD_ALIASES = {
	name = "name",
	playername = "name",
	username = "name",
	displayname = "displayName",
	display = "displayName",
	placeid = "placeId",
	jobid = "jobId",
	health = "health",
	hp = "health",
	healthcurrent = "healthCurrent",
	currenthp = "healthCurrent",
	healthmax = "healthMax",
	maxhp = "healthMax",
	tools = "tools",
	toolnames = "tools",
	inventorytools = "tools",
	expprogress = "expProgress",
	progress = "expProgress",
	sessionstart = "sessionStart",
	sessiontime = "sessionTime",
	availability = "availability",
	stats = "stats",
	identity = "identity",
	location = "location",
}

local function normaliseKey(value)
	if type(value) ~= "string" then
		return ""
	end
	local key = string.lower(value)
	key = string.gsub(key, "[%s_%-%.]", "")
	return key
end

local function clamp01(value)
	return math.max(0, math.min(1, value))
end

local function safeRead(instance, property)
	if instance == nil then
		return nil, false
	end
	local ok, value = pcall(function()
		return instance[property]
	end)
	if not ok or value == nil then
		return nil, false
	end
	return value, true
end

local function safeChildren(container)
	if container == nil then
		return {}
	end
	local ok, children = pcall(function()
		if type(container.GetChildren) == "function" then
			return container:GetChildren()
		end
		return nil
	end)
	if not ok or type(children) ~= "table" then
		return {}
	end
	return children
end

local function findChild(container, name)
	for _, child in ipairs(safeChildren(container)) do
		if safeRead(child, "Name") == name then
			return child
		end
	end
	return nil
end

local function getService(context, name)
	local services = type(context) == "table" and context.services or nil
	if type(services) == "table" and services[name] then
		return services[name]
	end
	local ok, service = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return service
	end
	return nil
end

local function getLocalPlayer(context)
	local services = type(context) == "table" and context.services or nil
	if type(services) == "table" and services.LocalPlayer then
		return services.LocalPlayer
	end
	local players = type(services) == "table" and services.Players or nil
	if not players then
		players = getService(context, "Players")
	end
	if not players then
		return nil
	end
	local ok, player = pcall(function()
		return players.LocalPlayer
	end)
	if ok then
		return player
	end
	return nil
end

local function readPlaceAndJob()
	local placeId
	local jobId
	local okPlace, valuePlace = pcall(function()
		return game.PlaceId
	end)
	if okPlace and valuePlace ~= nil then
		placeId = valuePlace
	end
	local okJob, valueJob = pcall(function()
		return game.JobId
	end)
	if okJob and valueJob ~= nil then
		jobId = valueJob
	end
	return placeId, jobId
end

local function scanStats(container, values, sources)
	for _, child in ipairs(safeChildren(container)) do
		local name = safeRead(child, "Name")
		local canonical = STAT_ALIASES[normaliseKey(name)]
		if canonical and values[canonical] == nil then
			local value = safeRead(child, "Value")
			if value ~= nil then
				values[canonical] = value
				sources[canonical] = name
			end
		end
	end
end

local function readToolNames(character)
	local names = {}
	for _, child in ipairs(safeChildren(character)) do
		local ok, isTool = pcall(function()
			if type(child.IsA) == "function" then
				return child:IsA("Tool")
			end
			return child.ClassName == "Tool"
		end)
		if ok and isTool == true then
			local name = safeRead(child, "Name")
			if type(name) == "string" then
				table.insert(names, name)
			end
		end
	end
	table.sort(names)
	return names
end

function PlayerData.new(context)
	context = type(context) == "table" and context or {}
	local self = {}
	self.context = context
	self.destroyed = false
	self.subscribers = {}
	self.player = nil
	self.character = nil
	self.humanoid = nil
	self.healthConnection = nil
	self.characterConnection = nil
	self.snapshot = nil

	local sessionStart = os.time()
	local sessionClockStart = 0
	local okClock, initialClock = pcall(function()
		return os.clock()
	end)
	if okClock and type(initialClock) == "number" then
		sessionClockStart = initialClock
	end

	local moduleEvents = nil
	if type(context.events) == "table" and type(context.events.ForModule) == "function" then
		local ok, value = pcall(function()
			return context.events:ForModule(MODULE_NAME)
		end)
		if ok and type(value) == "table" then
			moduleEvents = value
		end
	end

	local function connect(signal, callback)
		if not moduleEvents or signal == nil then
			return nil
		end
		local ok, connection = pcall(function()
			return moduleEvents:Connect(signal, callback)
		end)
		if ok and type(connection) == "table" and type(connection.Disconnect) == "function" then
			return connection
		end
		return nil
	end

	local bindHealth

	bindHealth = function()
		if not self.humanoid or self.healthConnection then
			return
		end
		local signal = safeRead(self.humanoid, "HealthChanged")
		if not signal then
			signal = safeRead(self.humanoid, "MaxHealthChanged")
		end
		self.healthConnection = connect(signal, function()
			self:Refresh()
		end)
	end

	local function resolveTargets()
		self.player = getLocalPlayer(context)
		if not self.player then
			self.character = nil
			self.humanoid = nil
			return
		end
		self.character = safeRead(self.player, "Character") or nil
		self.humanoid = findChild(self.character, "Humanoid")
		if not self.characterConnection then
			self.characterConnection = connect(safeRead(self.player, "CharacterAdded"), function(character)
				self.character = character
				self.humanoid = findChild(character, "Humanoid")
				bindHealth()
				self:Refresh()
			end)
		end
		bindHealth()
	end

	local function teardown()
		self.destroyed = true
		for _, entry in ipairs(self.subscribers) do
			entry.active = false
		end
		self.subscribers = {}
		if moduleEvents then
			pcall(function()
				moduleEvents:DisconnectAll()
			end)
		end
		self.healthConnection = nil
		self.characterConnection = nil
	end

	if type(context.cleanup) == "table" and type(context.cleanup.Track) == "function" then
		pcall(function()
			context.cleanup:Track(MODULE_NAME, teardown)
		end)
	end

	function self:Refresh()
		if self.destroyed then
			return self.snapshot
		end
		resolveTargets()

		local availability = {}
		local stats = {}
		local values = {}
		local sources = {}
		local leaderstats = self.player and findChild(self.player, "leaderstats") or nil
		local statsFolder = self.player and findChild(self.player, "Stats") or nil
		availability.player = self.player ~= nil
		availability.character = self.character ~= nil
		availability.humanoid = self.humanoid ~= nil
		availability.leaderstats = leaderstats ~= nil
		availability.stats = statsFolder ~= nil
		scanStats(leaderstats, values, sources)
		scanStats(statsFolder, values, sources)

		for _, key in ipairs(STAT_FIELDS) do
			local value = values[key]
			stats[key] = value
			availability[key] = value ~= nil
		end

		local name = safeRead(self.player, "Name")
		local displayName = safeRead(self.player, "DisplayName")
		if type(name) ~= "string" then
			name = nil
		end
		if type(displayName) ~= "string" then
			displayName = nil
		end
		availability.name = name ~= nil
		availability.displayName = displayName ~= nil

		local placeId, jobId = readPlaceAndJob()
		availability.placeId = placeId ~= nil
		availability.jobId = jobId ~= nil

		local health = safeRead(self.humanoid, "Health")
		local maxHealth = safeRead(self.humanoid, "MaxHealth")
		if type(health) ~= "number" then
			health = nil
		end
		if type(maxHealth) ~= "number" then
			maxHealth = nil
		end
		availability.health = health ~= nil
		availability.healthMax = maxHealth ~= nil
		local healthRatio = nil
		if health and maxHealth and maxHealth > 0 then
			healthRatio = clamp01(health / maxHealth)
		end
		availability.healthRatio = healthRatio ~= nil

		local toolNames = readToolNames(self.character)
		availability.tools = self.character ~= nil

		local expProgress = nil
		if type(stats.exp) == "number" and type(stats.max_exp) == "number" then
			expProgress = { current = stats.exp, max = stats.max_exp, ratio = nil }
			if stats.max_exp > 0 then
				expProgress.ratio = clamp01(stats.exp / stats.max_exp)
			end
		end
		availability.expProgress = expProgress ~= nil

		local sessionTime = 0
		local currentClock, now = pcall(function()
			return os.clock()
		end)
		if currentClock and type(now) == "number" then
			sessionTime = math.max(0, now - sessionClockStart)
		end
		availability.sessionStart = true
		availability.sessionTime = true

		local snapshot = {
			version = 1,
			timestamp = os.time(),
			sessionStart = sessionStart,
			sessionTime = sessionTime,
			name = name,
			displayName = displayName,
			placeId = placeId,
			jobId = jobId,
			identity = { name = name, displayName = displayName },
			location = { placeId = placeId, jobId = jobId },
			stats = stats,
			statSources = sources,
			health = { current = health, max = maxHealth, ratio = healthRatio },
			healthCurrent = health,
			healthMax = maxHealth,
			tools = { names = toolNames, count = #toolNames },
			expProgress = expProgress,
			availability = availability,
		}
		for _, key in ipairs(STAT_FIELDS) do
			snapshot[key] = stats[key]
		end
		self.snapshot = snapshot

		for index = #self.subscribers, 1, -1 do
			local entry = self.subscribers[index]
			if not entry.active then
				table.remove(self.subscribers, index)
			else
				pcall(entry.callback, snapshot)
			end
		end
		return snapshot
	end

	function self:GetSnapshot()
		if self.snapshot then
			return self.snapshot
		end
		return self:Refresh()
	end

	function self:GetField(key)
		local snapshot = self:GetSnapshot()
		if type(key) ~= "string" then
			return nil
		end
		if string.find(key, "%.") then
			local node = snapshot
			for part in string.gmatch(key, "[^%.]+") do
				if type(node) ~= "table" then
					return nil
				end
				node = node[part]
			end
			return node
		end
		local normalised = normaliseKey(key)
		local canonical = STAT_ALIASES[normalised]
		if canonical then
			return snapshot.stats[canonical]
		end
		canonical = FIELD_ALIASES[normalised]
		if canonical then
			return snapshot[canonical]
		end
		return nil
	end

	function self:GetAvailability()
		local snapshot = self:GetSnapshot()
		local result = {}
		for key, value in pairs(snapshot.availability) do
			result[key] = value
		end
		return result
	end

	function self:Subscribe(fn)
		if type(fn) ~= "function" or self.destroyed then
			return nil, "callback must be a function"
		end
		local entry = { callback = fn, active = true }
		table.insert(self.subscribers, entry)
		return {
			Connected = function()
				return entry.active and not self.destroyed
			end,
			Disconnect = function()
				if not entry.active then
					return false
				end
				entry.active = false
				for index, item in ipairs(self.subscribers) do
					if item == entry then
						table.remove(self.subscribers, index)
						break
					end
				end
				return true
			end,
		}
	end

	function self:Destroy()
		if self.destroyed then
			return true
		end
		teardown()
		if type(context.cleanup) == "table" and type(context.cleanup.CleanupModule) == "function" then
			pcall(function()
				context.cleanup:CleanupModule(MODULE_NAME)
			end)
		end
		self.snapshot = nil
		return true
	end

	self:Refresh()
	return self
end

return PlayerData
