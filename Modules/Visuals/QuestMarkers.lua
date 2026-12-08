local QuestMarkers = {}

local function getChild(node, key)
	if node == nil then
		return nil
	end
	if type(node) == "table" then
		return node[key]
	end
	return nil
end

local function findNode(name, depth)
	local node = script
	for _ = 1, depth or 8 do
		if node == nil then
			break
		end
		local found = getChild(node, name)
		if found ~= nil then
			return found
		end
		node = getChild(node, "Parent")
	end
	return nil
end

local function requireNode(node)
	if node == nil then
		return nil
	end
	local ok, result = pcall(require, node)
	if ok then
		return result
	end
	return nil
end

local function requireData(name)
	local folder = findNode("Data", 8)
	return requireNode(getChild(folder, name))
end

local QuestData = requireData("QuestData")
local DataUtils = requireData("DataUtils")

local function call(object, method, ...)
	if object == nil or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return { xScale = xScale, xOffset = xOffset, yScale = yScale, yOffset = yOffset }
end

local function makeInstance(className, props, parent)
	local constructor = type(Instance) == "table" and Instance.new or nil
	if type(constructor) ~= "function" then
		return nil
	end
	local ok, instance = pcall(constructor, className)
	if not ok or instance == nil then
		return nil
	end
	for key, value in pairs(props or {}) do
		if value ~= nil then
			pcall(function()
				instance[key] = value
			end)
		end
	end
	if parent ~= nil then
		pcall(function()
			instance.Parent = parent
		end)
	end
	return instance
end

local function isContext(value)
	return type(value) == "table" and (type(value.ui) == "table" or type(value.services) == "table" or type(value.config) == "table")
end

local function isConfig(value)
	if type(value) ~= "table" or isContext(value) then
		return false
	end
	for _, key in ipairs({ "context", "theme", "size", "position", "color", "transparency", "textScale", "visible", "visuals", "data" }) do
		if value[key] ~= nil then
			return true
		end
	end
	return false
end

local function themeColor(context, name, fallback)
	if type(name) == "table" then
		return name
	end
	if type(name) == "string" then
		local theme = context and context.ui and context.ui.theme
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local POSITIONS = {
	TopLeft = { udim2(0, 16, 0, 16), { x = 0, y = 0 } },
	TopRight = { udim2(1, -436, 0, 16), { x = 0, y = 0 } },
	BottomLeft = { udim2(0, 16, 1, -296), { x = 0, y = 1 } },
	BottomRight = { udim2(1, -436, 1, -296), { x = 0, y = 1 } },
	Center = { udim2(0.5, -220, 0.5, -140), { x = 0.5, y = 0.5 } },
}

local function positionFor(value)
	if type(value) == "table" and value.xScale ~= nil then
		return value, { x = 0, y = 0 }
	end
	return POSITIONS[value] or POSITIONS.TopLeft
end

local function display(value)
	if value == nil or value == "" then
		return "N/A"
	end
	if type(value) == "table" then
		return display(value.name or value.id or value.text)
	end
	return tostring(value)
end

local function recordsFrom(data)
	if type(data) ~= "table" then
		return {}
	end
	local source = data.entries or data.quests or data.records or (data[1] ~= nil and data or nil)
	if type(source) ~= "table" then
		return {}
	end
	if type(DataUtils) == "table" and type(DataUtils.All) == "function" then
		local ok, list = pcall(DataUtils.All, DataUtils, source)
		if ok and type(list) == "table" then
			return list
		end
	end
	local result = {}
	for key, record in pairs(source) do
		if type(record) == "table" then
			local copy = {}
			for field, child in pairs(record) do
				copy[field] = child
			end
			if copy.id == nil and type(key) == "string" then
				copy.id = key
			end
			table.insert(result, copy)
		end
	end
	return result
end

local function formatLines(data)
	local lines = { "Quest Markers - informational only / unverified" }
	if type(data) == "table" then
		table.insert(lines, "Source: " .. display(data.source))
		table.insert(lines, "Last updated: " .. display(data.lastUpdated))
	end
	for _, record in ipairs(recordsFrom(data)) do
		local name = display(record.name or record.title or record.id)
		local level = display(record.level or record.levelRequired or record.lvl)
		local npc = display(record.npc or record.giver or record.npcName)
		local location = display(record.location or record.zone or record.island)
		local status = record.verified == true and "verified" or "unverified"
		table.insert(lines, string.format("%s (%s) | level: %s | NPC: %s | location: %s | %s", name, display(record.id), level, npc, location, status))
	end
	if #lines == 3 then
		table.insert(lines, "No quest records available")
	end
	return lines
end

function QuestMarkers.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.config = {}
	self.data = QuestData
	self.root = nil
	self.labels = {}
	self.lines = {}
	self.shown = true
	self.destroyed = false

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif isConfig(value) then
			self.config = value
			self.context = value.context or self.context
			self.data = value.data or self.data
		elseif value ~= nil and self.parent == nil then
			self.parent = value
		end
	end

	local function value(key, fallback)
		if self.config[key] ~= nil then
			return self.config[key]
		end
		if type(self.config.visuals) == "table" and self.config.visuals[key] ~= nil then
			return self.config.visuals[key]
		end
		return call(self.context and self.context.config, "Get", "visuals." .. key, fallback)
	end

	local function build()
		if self.root ~= nil then
			return true
		end
		self.root = makeInstance("Frame", {
			Name = "QuestMarkers",
			Size = udim2(0, 420, 0, 280),
			BackgroundTransparency = 0.35,
			Visible = false,
		}, self.parent)
		if self.root == nil then
			return false
		end
		self:Update()
		return true
	end

	function self:SetData(data)
		self.data = data
		self:Update()
		return self.data
	end

	function self:SetConfig(config)
		if type(config) == "table" then
			self.config = config
			self.context = config.context or self.context
			self.data = config.data or self.data
		end
		self:Update()
		return self.config
	end

	function self:GetLines()
		return table.move(self.lines, 1, #self.lines, 1, {})
	end

	function self:GetText()
		return table.concat(self:GetLines(), "\n")
	end

	function self:GetInstance()
		return self.root
	end

	function self:Show()
		self.shown = true
		build()
		self:Update()
		return true
	end

	function self:Hide()
		self.shown = false
		if self.root ~= nil then
			pcall(function()
				self.root.Visible = false
			end)
		end
		return true
	end

	function self:Destroy()
		self:Hide()
		for _, label in ipairs(self.labels) do
			if label ~= nil then
				pcall(function()
					label:Destroy()
				end)
			end
		end
		if self.root ~= nil then
			pcall(function()
				self.root:Destroy()
			end)
		end
		self.labels = {}
		self.root = nil
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "QuestMarkers",
			shown = self.shown,
			destroyed = self.destroyed,
			lines = #self.lines,
			records = #recordsFrom(self.data),
		}
	end

	function self:Update()
		build()
		self.lines = formatLines(self.data)
		while #self.labels < #self.lines do
			local label = makeInstance("TextLabel", {
				Name = "QuestLine" .. tostring(#self.labels + 1),
				Size = udim2(1, -12, 0, 22),
				Position = udim2(0, 6, 0, (#self.labels) * 24),
				BackgroundTransparency = 1,
				Text = "",
			}, self.root)
			table.insert(self.labels, label)
		end
		local scale = tonumber(value("size", 1)) or 1
		local textScale = tonumber(value("textScale", 1)) or 1
		local transparency = tonumber(value("transparency", 0.1)) or 0.1
		local color = themeColor(self.context, value("color", "Accent"))
		local position, anchor = positionFor(value("position", "TopLeft"))
		if self.root ~= nil then
			pcall(function()
				self.root.Position = position
				self.root.AnchorPoint = anchor
				self.root.Size = udim2(0, 420 * scale, 0, 280 * scale)
				self.root.BackgroundTransparency = math.max(0, math.min(1, transparency))
				if color ~= nil then
					self.root.BackgroundColor3 = color
				end
				self.root.Visible = self.shown and value("visible", true) ~= false
			end)
		end
		for index, label in ipairs(self.labels) do
			if label ~= nil then
				pcall(function()
					label.Text = self.lines[index] or ""
					label.TextSize = 12 * textScale
					label.TextTransparency = math.max(0, math.min(1, transparency * 0.5))
					label.Size = udim2(1, -12, 0, 22 * scale)
					label.Position = udim2(0, 6, 0, (index - 1) * 24 * scale)
					if color ~= nil then
						label.TextColor3 = color
					end
					label.Visible = index <= #self.lines
				end)
			end
		end
		return self.lines
	end

	return self
end

QuestMarkers.Create = QuestMarkers.new
QuestMarkers.FormatLines = formatLines

return QuestMarkers
