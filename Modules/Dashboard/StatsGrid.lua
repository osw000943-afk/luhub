local StatsGrid = {}

local NA = "N/A"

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

local function displayValue(value)
	if value == nil or value == false or value == "" then
		return NA
	end
	if type(value) == "table" then
		return NA
	end
	return tostring(value)
end

local function formatNumber(value)
	if type(value) ~= "number" or value ~= value then
		return NA
	end
	return string.format("%d", math.floor(value))
end

local function formatDuration(seconds)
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

local function setTile(tile, title, body)
	callMethod(tile, "SetTitle", title)
	callMethod(tile, "SetBody", body)
	callMethod(tile, "SetText", title .. ": " .. body)
	callMethod(tile, "SetValue", body)
end

function StatsGrid.new(context, parent, opts)
	opts = opts or {}
	local objects = {}
	local tiles = {}
	local function remember(object)
		if object ~= nil then
			table.insert(objects, object)
		end
		return object
	end

	local section = remember(makeComponent(context, "Section", parent, {
		title = "Statistics",
		Title = "Statistics",
	}))
	local definitions = {
		{ key = "beli", title = "Beli" },
		{ key = "fragments", title = "Fragments" },
		{ key = "bounty", title = "Bounty" },
		{ key = "honor", title = "Honor" },
		{ key = "bountyHonor", title = "Bounty / Honor" },
		{ key = "fps", title = "FPS" },
		{ key = "ping", title = "Ping" },
		{ key = "duration", title = "Session" },
	}
	for _, definition in ipairs(definitions) do
		local tile = remember(makeComponent(context, "StatTile", parent, {
			title = definition.title,
			Title = definition.title,
			label = definition.title,
			Label = definition.title,
			text = definition.title .. ": " .. NA,
			Text = definition.title .. ": " .. NA,
		}))
		tiles[definition.key] = tile
		setTile(tile, definition.title, NA)
	end

	local self = {}
	self.snapshot = nil
	self.performance = nil
	self.session = nil

	function self:SetData(snapshot)
		self.snapshot = type(snapshot) == "table" and snapshot or nil
		local source = self.snapshot
		local beli = lookup(source, { "beli", "Beli", "money", "Money", "cash", "currency.beli", "stats.beli", "data.beli" })
		local fragments = lookup(source, { "fragments", "Fragments", "stats.fragments", "data.fragments" })
		local bounty = lookup(source, { "bounty", "Bounty", "stats.bounty", "pvp.bounty" })
		local honor = lookup(source, { "honor", "Honor", "stats.honor", "pvp.honor" })
		setTile(tiles.beli, "Beli", formatNumber(beli))
		setTile(tiles.fragments, "Fragments", formatNumber(fragments))
		setTile(tiles.bounty, "Bounty", formatNumber(bounty))
		setTile(tiles.honor, "Honor", formatNumber(honor))
		if type(bounty) == "number" and type(honor) == "number" then
			setTile(tiles.bountyHonor, "Bounty / Honor", formatNumber(bounty) .. " / " .. formatNumber(honor))
		else
			setTile(tiles.bountyHonor, "Bounty / Honor", NA)
		end
	end

	function self:SetPerf(performance)
		self.performance = type(performance) == "table" and performance or nil
		local source = self.performance
		local fps = lookup(source, { "fps", "FPS", "framesPerSecond", "performance.fps" })
		local ping = lookup(source, { "ping", "Ping", "latency", "ms", "performance.ping" })
		setTile(tiles.fps, "FPS", formatNumber(fps))
		setTile(tiles.ping, "Ping", type(ping) == "number" and (formatNumber(ping) .. " ms") or NA)
	end

	function self:SetSession(session)
		self.session = type(session) == "table" and session or nil
		local duration = nil
		if self.session ~= nil then
			duration = lookup(self.session, { "duration", "elapsed", "durationSeconds", "session.duration" })
			if duration == nil and type(self.session.startedAt) == "number" then
				local ok, current = pcall(function()
					return os.time()
				end)
				if ok then
					duration = math.max(0, current - self.session.startedAt)
				end
			end
		end
		setTile(tiles.duration, "Session", formatDuration(duration))
	end

	function self:SetValue(key, value)
		local tile = tiles[key]
		if tile ~= nil then
			setTile(tile, key, displayValue(value))
		end
	end

	function self:GetInstance()
		return section
	end

	function self:GetStatus()
		return {
			tiles = #definitions,
			hasSnapshot = self.snapshot ~= nil,
			hasPerformance = self.performance ~= nil,
			hasSession = self.session ~= nil,
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			callMethod(objects[index], "Destroy")
		end
		objects = {}
		tiles = {}
		self.snapshot = nil
		self.performance = nil
		self.session = nil
	end

	return self
end

function StatsGrid.FormatDuration(seconds)
	return formatDuration(seconds)
end

return StatsGrid
