local Crosshair = {}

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
	for _ = 1, depth or 6 do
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

local function requireSibling(name)
	return requireNode(findNode(name, 3))
end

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

local function readConfig(context, path, fallback)
	local value = call(context and context.config, "Get", path, fallback)
	return value == nil and fallback or value
end

local function themeColor(context, name, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(name) == "table" then
		return name
	end
	if type(name) == "string" then
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local function playerGui(context)
	local services = context and context.services
	local player = services and services.LocalPlayer
	if player == nil and services and type(services.Players) == "table" then
		local ok, value = pcall(function()
			return services.Players.LocalPlayer
		end)
		if ok then
			player = value
		end
	end
	if player == nil then
		return nil
	end
	local ok, gui = pcall(function()
		return player.PlayerGui
	end)
	return ok and gui or nil
end

function Crosshair.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.config = {}
	self.screenGui = nil
	self.container = nil
	self.lines = {}
	self.shown = true
	self.lifecycleEnabled = false
	self.configEnabled = nil
	self.destroyed = false
	self.size = 20
	self.colorName = "Accent"

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif type(value) == "table" and value.config == nil and value.ui == nil and value.services == nil then
			self.config = value
		elseif value ~= nil and self.parent == nil then
			self.parent = value
		end
	end

	local function build()
		if self.screenGui ~= nil then
			return true
		end
		local parent = self.parent or playerGui(self.context)
		self.screenGui = makeInstance("ScreenGui", {
			Name = "PvPCrosshair",
			Enabled = false,
			IgnoreGuiInset = true,
		}, parent)
		if self.screenGui == nil then
			return false
		end
		self.container = makeInstance("Frame", {
			Name = "Crosshair",
			Size = udim2(0, 80, 0, 80),
			Position = udim2(0.5, 0, 0.5, 0),
			AnchorPoint = { x = 0.5, y = 0.5 },
			BackgroundTransparency = 1,
		}, self.screenGui)
		for index = 1, 4 do
			local line = makeInstance("Frame", {
				Name = "Line" .. tostring(index),
				BackgroundColor3 = themeColor(self.context, self.colorName),
				BackgroundTransparency = 0,
			}, self.container)
			table.insert(self.lines, line)
		end
		self:ApplyConfig()
		return true
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		build()
		return true
	end

	function self:Enable()
		self.lifecycleEnabled = true
		build()
		self:Update()
		return true
	end

	function self:Disable()
		self.lifecycleEnabled = false
		self:Update()
		return true
	end

	function self:Destroy()
		self:Disable()
		self.shown = false
		for _, line in ipairs(self.lines) do
			if line ~= nil then
				pcall(function()
					line:Destroy()
				end)
			end
		end
		if self.container ~= nil then
			pcall(function()
				self.container:Destroy()
			end)
		end
		if self.screenGui ~= nil then
			pcall(function()
				self.screenGui:Destroy()
			end)
		end
		self.lines = {}
		self.container = nil
		self.screenGui = nil
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "Crosshair",
			enabled = self.lifecycleEnabled,
			destroyed = self.destroyed,
			visible = self.shown and self.lifecycleEnabled and self.configEnabled == true,
			size = self.size,
			color = self.colorName,
			lines = #self.lines,
		}
	end

	function self:GetInstance()
		return self.screenGui
	end

	function self:GetLines()
		return self.lines
	end

	function self:SetSize(size)
		local value = tonumber(size)
		if value ~= nil then
			self.size = math.max(1, math.min(200, value))
		end
		self:ApplyConfig()
		return self.size
	end

	function self:SetColor(color)
		self.colorName = color
		self:ApplyConfig()
		return self.colorName
	end

	function self:SetEnabled(enabled)
		self.configEnabled = enabled == true
		self:Update()
		return self.configEnabled
	end

	function self:Show()
		self.shown = true
		self:Update()
		return true
	end

	function self:Hide()
		self.shown = false
		self:Update()
		return true
	end

	function self:ApplyConfig()
		local size = tonumber(self.config.size) or tonumber(readConfig(self.context, "pvp.crosshairSize", self.size)) or self.size
		size = math.max(1, math.min(200, size))
		self.size = size
		self.colorName = self.config.color or readConfig(self.context, "pvp.crosshairColor", self.colorName) or self.colorName
		local color = themeColor(self.context, self.colorName)
		local thickness = math.max(1, math.floor(size / 8))
		local half = size / 2
		local horizontal = udim2(0, size, 0, thickness)
		local vertical = udim2(0, thickness, 0, size)
		local positions = {
			udim2(0.5, -half, 0.5, -thickness / 2),
			udim2(0.5, -half, 0.5, size / 2 - thickness / 2 - size),
			udim2(0.5, -thickness / 2, 0.5, -half),
			udim2(0.5, size / 2 - thickness / 2 - size, 0.5, -half),
		}
		for index, line in ipairs(self.lines) do
			if line ~= nil then
				pcall(function()
					line.Size = index <= 2 and horizontal or vertical
					line.Position = positions[index]
					if color ~= nil then
						line.BackgroundColor3 = color
					end
				end)
			end
		end
		if self.container ~= nil then
			pcall(function()
				self.container.Size = udim2(0, size + 12, 0, size + 12)
			end)
		end
		return true
	end

	function self:Update()
		if self.configEnabled == nil then
			self.configEnabled = readConfig(self.context, "pvp.showCrosshair", false) == true
		end
		self:ApplyConfig()
		local visible = self.shown and self.lifecycleEnabled and self.configEnabled == true
		if self.screenGui ~= nil then
			pcall(function()
				self.screenGui.Enabled = visible
			end)
		end
		if self.container ~= nil then
			pcall(function()
				self.container.Visible = visible
			end)
		end
		return visible
	end

	return self
end

Crosshair.Create = Crosshair.new

return Crosshair
