local SessionStats = {}

local NA = "N/A"

local FIELDS = {
	{ key = "level", paths = { "level", "Level", "stats.level", "player.level" } },
	{ key = "exp", paths = { "exp", "Exp", "experience", "stats.exp" } },
	{ key = "beli", paths = { "beli", "Beli", "money", "Money", "stats.beli" } },
	{ key = "fragments", paths = { "fragments", "Fragments", "stats.fragments" } },
	{ key = "bounty", paths = { "bounty", "Bounty", "stats.bounty", "pvp.bounty" } },
	{ key = "honor", paths = { "honor", "Honor", "stats.honor", "pvp.honor" } },
}

local function currentTime()
	local ok, value = pcall(function()
		return os.time()
	end)
	if ok and type(value) == "number" then
		return value
	end
	return 0
end

local function shallowCopy(value)
	if type(value) ~= "table" then
		return nil
	end
	local result = {}
	for key, child in pairs(value) do
		result[key] = child
	end
	return result
end

local function callMethod(object, method, ...)
	if type(object) ~= "table" or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function makeComponent(context, kind, parent, opts)
	local ui = type(context) == "table" and context.ui or nil
	if type(ui) ~= "table" or type(ui.components) ~= "table" or parent == nil then
		return nil
	end
	local factory = ui.components[kind]
	if type(factory) ~= "function" then
		return nil
	end
	local ok, object = pcall(factory, parent, opts)
	if not ok or object == nil then
		return nil
	end
	return object
end

local function getKey(source, key)
	if type(source) ~= "table" then
		return nil
	end
	local direct = source[key]
	if direct ~= nil then
		return direct
	end
	for candidate, value in pairs(source) do
		if type(candidate) == "string" and string.lower(candidate) == string.lower(key) then
			return value
		end
	end
	return nil
end

local function getPath(source, path)
	local node = source
	for part in string.gmatch(path, "[^%.]+") do
		node = getKey(node, part)
		if node == nil then
			return nil
		end
	end
	return node
end

local function lookup(source, paths)
	for _, path in ipairs(paths) do
		local value = getPath(source, path)
		if value ~= nil and value ~= false and value ~= "" then
			return value
		end
	end
	return nil
end

function SessionStats.FormatDuration(seconds)
	if type(seconds) ~= "number" or seconds < 0 or seconds ~= seconds then
		return NA
	end
	local total = math.floor(seconds)
	local hours = math.floor(total / 3600)
	local minutes = math.floor((total % 3600) / 60)
	local remainder = total % 60
	if hours > 0 then
		return string.format("%d:%02d:%02d", hours, minutes, remainder)
	end
	return string.format("%d:%02d", minutes, remainder)
end

function SessionStats.Snapshot(context)
	if type(context) == "table" then
		local state = context.state
		if type(state) == "table" and type(state.Get) == "function" then
			for _, path in ipairs({ "playerData", "player.data", "player", "playerData.snapshot", "dashboard.snapshot" }) do
				local ok, value = pcall(state.Get, state, path)
				if ok and type(value) == "table" then
					return value
				end
			end
		end
		local modules = context.modules
		if type(modules) == "table" and type(modules.PlayerData) == "table" then
			local playerData = modules.PlayerData
			for _, method in ipairs({ "GetSnapshot", "GetData", "Snapshot" }) do
				if type(playerData[method]) == "function" then
					local ok, value = pcall(playerData[method], playerData)
					if ok and type(value) == "table" then
						return value
					end
				end
			end
		end
	end
	return nil
end

function SessionStats.new(context, parent, opts)
	opts = opts or {}
	local self = {}
	self.context = context
	self.startedAt = currentTime()
	self.startSnapshot = nil
	self.currentSnapshot = nil
	self.deltas = {}
	self.captures = 0
	self.label = makeComponent(context, "Label", parent, {
		text = "Session: " .. NA,
		Text = "Session: " .. NA,
	})

	local function computeDeltas()
		self.deltas = {}
		if type(self.startSnapshot) ~= "table" or type(self.currentSnapshot) ~= "table" then
			return
		end
		for _, field in ipairs(FIELDS) do
			local startValue = lookup(self.startSnapshot, field.paths)
			local currentValue = lookup(self.currentSnapshot, field.paths)
			if type(startValue) == "number" and type(currentValue) == "number" then
				self.deltas[field.key] = currentValue - startValue
			end
		end
	end

	local function render()
		if self.label == nil then
			return
		end
		local duration = currentTime() - self.startedAt
		local text = "Session: " .. SessionStats.FormatDuration(duration)
		if self.startSnapshot == nil then
			text ..= " | data " .. NA
		end
		callMethod(self.label, "SetText", text)
	end

	function self:Start(snapshot)
		self.startedAt = currentTime()
		self.startSnapshot = shallowCopy(snapshot or SessionStats.Snapshot(context))
		self.currentSnapshot = shallowCopy(self.startSnapshot)
		self.captures = self.startSnapshot ~= nil and 1 or 0
		computeDeltas()
		render()
		return self.startSnapshot
	end

	function self:Capture(snapshot)
		local candidate = shallowCopy(snapshot or SessionStats.Snapshot(context))
		if candidate == nil then
			return self.currentSnapshot
		end
		if self.startSnapshot == nil then
			self.startSnapshot = shallowCopy(candidate)
		end
		self.currentSnapshot = candidate
		self.captures += 1
		computeDeltas()
		render()
		return self.currentSnapshot
	end

	function self:Record(snapshot)
		return self:Capture(snapshot)
	end

	function self:GetDuration()
		return math.max(0, currentTime() - self.startedAt)
	end

	function self:GetDeltas()
		local result = {}
		for key, value in pairs(self.deltas) do
			result[key] = value
		end
		return result
	end

	function self:GetSnapshot()
		return {
			startedAt = self.startedAt,
			duration = self:GetDuration(),
			start = shallowCopy(self.startSnapshot),
			current = shallowCopy(self.currentSnapshot),
			deltas = self:GetDeltas(),
			available = self.startSnapshot ~= nil and self.currentSnapshot ~= nil,
			captures = self.captures,
		}
	end

	function self:GetSession()
		return self:GetSnapshot()
	end

	function self:Refresh()
		return self:Capture(SessionStats.Snapshot(context))
	end

	function self:GetStatus()
		return {
			startedAt = self.startedAt,
			captures = self.captures,
			available = self.startSnapshot ~= nil,
			duration = self:GetDuration(),
		}
	end

	function self:Destroy()
		callMethod(self.label, "Destroy")
		self.label = nil
		self.startSnapshot = nil
		self.currentSnapshot = nil
		self.deltas = {}
	end

	self:Start(SessionStats.Snapshot(context))
	return self
end

return SessionStats
