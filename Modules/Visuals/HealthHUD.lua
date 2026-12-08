local HealthHUD = {}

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

local POSITIONS = {
	TopLeft = { udim2(0, 16, 0, 16), { x = 0, y = 0 } },
	TopRight = { udim2(1, -336, 0, 16), { x = 0, y = 0 } },
	BottomLeft = { udim2(0, 16, 1, -196), { x = 0, y = 1 } },
	BottomRight = { udim2(1, -336, 1, -196), { x = 0, y = 1 } },
	Center = { udim2(0.5, -160, 0.5, -90), { x = 0.5, y = 0.5 } },
}

local function positionFor(value)
	if type(value) == "table" and value.xScale ~= nil then
		return value, { x = 0, y = 0 }
	end
	return POSITIONS[value] or POSITIONS.TopLeft
end

function HealthHUD.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.config = {}
	self.root = nil
	self.labels = {}
	self.lines = {}
	self.snapshot = { health = 0, maxHealth = 0, percent = 0, available = false, source = "none" }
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
		if self.root ~= nil then
			return true
		end
		self.root = makeInstance("Frame", {
			Name = "HealthHUD",
			Size = udim2(0, 320, 0, 180),
			BackgroundTransparency = 0.35,
			Visible = false,
		}, self.parent)
		if self.root == nil then
			return false
		end
		for index = 1, 4 do
			local label = makeInstance("TextLabel", {
				Name = "HealthLine" .. tostring(index),
				Size = udim2(1, -12, 0, 32),
				Position = udim2(0, 6, 0, (index - 1) * 38),
				BackgroundTransparency = 1,
				Text = "",
			}, self.root)
			table.insert(self.labels, label)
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

	function self:SetSnapshot(snapshot)
		if type(snapshot) == "table" then
			self.snapshot = snapshot
		end
		self:Update()
		return self.snapshot
	end

	self.UpdateSnapshot = self.SetSnapshot

	function self:GetLines()
		return table.move(self.lines, 1, #self.lines, 1, {})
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
			name = "HealthHUD",
			shown = self.shown,
			destroyed = self.destroyed,
			lines = #self.lines,
		}
	end

	function self:Update()
		build()
		local health = tonumber(self.snapshot.health) or 0
		local maxHealth = tonumber(self.snapshot.maxHealth) or 0
		local percent = maxHealth > 0 and (health / maxHealth) * 100 or 0
		self.lines = {
			"Health: " .. tostring(math.floor(health)) .. " / " .. tostring(math.floor(maxHealth)),
			string.format("Percent: %.1f%%", percent),
			"Source: " .. tostring(self.snapshot.source or "none"),
			"Informational only - unverified",
		}
		local scale = tonumber(value("size", 1)) or 1
		local textScale = tonumber(value("textScale", 1)) or 1
		local transparency = tonumber(value("transparency", 0.1)) or 0.1
		local color = themeColor(self.context, value("color", "Accent"))
		local position, anchor = positionFor(value("position", "TopLeft"))
		if self.root ~= nil then
			pcall(function()
				self.root.Position = position
				self.root.AnchorPoint = anchor
				self.root.Size = udim2(0, 320 * scale, 0, 180 * scale)
				self.root.BackgroundTransparency = math.max(0, math.min(1, transparency))
				if color ~= nil then
					self.root.BackgroundColor3 = color
				end
				self.root.Visible = self.shown and value("visible", true) ~= false
			end)
		end
		for index, label in ipairs(self.labels) do
			local line = self.lines[index] or ""
			if label ~= nil then
				pcall(function()
					label.Text = line
					label.TextSize = 14 * textScale
					label.TextTransparency = math.max(0, math.min(1, transparency * 0.5))
					label.Size = udim2(1, -12, 0, 32 * scale)
					if color ~= nil then
						label.TextColor3 = color
					end
				end)
			end
		end
		return self.lines
	end

	return self
end

HealthHUD.Create = HealthHUD.new

return HealthHUD
