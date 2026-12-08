local CustomCrosshair = {}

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
	for _, key in ipairs({ "context", "theme", "size", "position", "color", "transparency", "textScale", "visible", "visuals" }) do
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

local POSITIONS = {
	TopLeft = udim2(0, 60, 0, 60),
	TopRight = udim2(1, -60, 0, 60),
	BottomLeft = udim2(0, 60, 1, -60),
	BottomRight = udim2(1, -60, 1, -60),
	Center = udim2(0.5, 0, 0.5, 0),
}

function CustomCrosshair.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.config = {}
	self.screenGui = nil
	self.container = nil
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
		if self.screenGui ~= nil then
			return true
		end
		local parent = self.parent or playerGui(self.context)
		self.screenGui = makeInstance("ScreenGui", {
			Name = "CustomCrosshair",
			Enabled = false,
			IgnoreGuiInset = true,
		}, parent)
		if self.screenGui == nil then
			return false
		end
		self.container = makeInstance("Frame", {
			Name = "CrosshairContainer",
			Size = udim2(0, 80, 0, 80),
			BackgroundTransparency = 1,
		}, self.screenGui)
		for index = 1, 4 do
			table.insert(self.lines, makeInstance("Frame", {
				Name = "CrosshairLine" .. tostring(index),
				BackgroundTransparency = 0,
			}, self.container))
		end
		self:Update()
		return true
	end

	function self:SetConfig(config)
		if type(config) == "table" then
			self.config = config
			self.context = config.context or self.context
		end
		self:Update()
		return self.config
	end

	function self:GetInstance()
		return self.screenGui
	end

	function self:GetLines()
		return table.move(self.lines, 1, #self.lines, 1, {})
	end

	function self:Show()
		self.shown = true
		build()
		self:Update()
		return true
	end

	function self:Hide()
		self.shown = false
		if self.screenGui ~= nil then
			pcall(function()
				self.screenGui.Enabled = false
			end)
		end
		return true
	end

	function self:Destroy()
		self:Hide()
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
			name = "CustomCrosshair",
			shown = self.shown,
			destroyed = self.destroyed,
			size = tonumber(value("size", 1)) or 1,
			position = value("position", "Center"),
			lines = #self.lines,
		}
	end

	function self:Update()
		build()
		local scale = tonumber(value("size", 1)) or 1
		local base = 20 * scale
		local thickness = math.max(1, math.floor(base / 6))
		local transparency = tonumber(value("transparency", 0.1)) or 0.1
		local color = themeColor(self.context, value("color", "Accent"))
		local position = POSITIONS[value("position", "Center")] or POSITIONS.Center
		local visible = self.shown and value("visible", true) ~= false
		if self.container ~= nil then
			pcall(function()
				self.container.Position = position
				self.container.AnchorPoint = { x = 0.5, y = 0.5 }
				self.container.Size = udim2(0, base * 4, 0, base * 4)
			end)
		end
		local horizontal = udim2(0, base, 0, thickness)
		local vertical = udim2(0, thickness, 0, base)
		local offsets = {
			udim2(0.5, -base / 2, 0.5, -thickness / 2),
			udim2(0.5, -base / 2, 0.5, base / 2 - thickness / 2 - base),
			udim2(0.5, -thickness / 2, 0.5, -base / 2),
			udim2(0.5, base / 2 - thickness / 2 - base, 0.5, -base / 2),
		}
		for index, line in ipairs(self.lines) do
			if line ~= nil then
				pcall(function()
					line.Size = index <= 2 and horizontal or vertical
					line.Position = offsets[index]
					line.BackgroundTransparency = math.max(0, math.min(1, transparency))
					if color ~= nil then
						line.BackgroundColor3 = color
					end
				end)
			end
		end
		if self.screenGui ~= nil then
			pcall(function()
				self.screenGui.Enabled = visible
			end)
		end
		return visible
	end

	return self
end

CustomCrosshair.Create = CustomCrosshair.new

return CustomCrosshair
