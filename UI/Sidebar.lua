local Sidebar = {}

local function create(className)
	if type(Instance) ~= "table" or type(Instance.new) ~= "function" then
		return nil
	end
	local ok, instance = pcall(Instance.new, className)
	if ok then
		return instance
	end
	return nil
end

local function rgb(r, g, b)
	if type(Color3) == "table" and type(Color3.new) == "function" then
		local ok, value = pcall(Color3.new, r, g, b)
		if ok then
			return value
		end
	end
	return { R = r, G = g, B = b }
end

local function themeColor(context, key, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(theme) == "table" and type(theme.Get) == "function" then
		local ok, value = pcall(theme.Get, theme, key)
		if ok and value ~= nil then
			return value
		end
	end
	return fallback
end

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return { X = { Scale = xScale, Offset = xOffset }, Y = { Scale = yScale, Offset = yOffset } }
end

local function udim(scale, offset)
	if type(UDim) == "table" and type(UDim.new) == "function" then
		local ok, value = pcall(UDim.new, scale, offset)
		if ok then
			return value
		end
	end
	return { Scale = scale, Offset = offset }
end

local function setProp(instance, property, value)
	if instance == nil then
		return false
	end
	return pcall(function()
		instance[property] = value
	end)
end

local function font(name)
	local ok, value = pcall(function()
		return Enum.Font[name]
	end)
	return ok and value or nil
end

local function connect(button, callback)
	for _, name in ipairs({ "MouseButton1Click", "MouseButton1Down", "Activated" }) do
		local signal = button and button[name]
		if signal ~= nil and type(signal.Connect) == "function" then
			local ok, connection = pcall(signal.Connect, signal, function()
				pcall(callback)
			end)
			if ok then
				return connection
			end
		end
	end
	return nil
end

function Sidebar.new(window, context)
	context = context or {}
	local self = {}
	self.window = window
	self.context = context
	self.items = {}
	self.order = {}
	self.active = nil
	self.connections = {}
	self.destroyed = false

	local function track(instance)
		if instance == nil then
			return instance
		end
		local cleanup = context.cleanup
		if type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
			pcall(cleanup.TrackInstance, cleanup, "UI", instance)
		end
		return instance
	end

	self.frame = track(create("ScrollingFrame")) or track(create("Frame"))
	if self.frame then
		setProp(self.frame, "Name", "Sidebar")
		setProp(self.frame, "Size", udim2(0, 200, 1, -56))
		setProp(self.frame, "Position", udim2(0, 0, 0, 56))
		setProp(self.frame, "BackgroundColor3", themeColor(context, "Surface", rgb(0.1, 0.07, 0.16)))
		setProp(self.frame, "BackgroundTransparency", 0)
		setProp(self.frame, "BorderSizePixel", 0)
		setProp(self.frame, "ScrollBarThickness", 4)
		setProp(self.frame, "ScrollBarImageTransparency", 0.4)
		local okDirection, scrollingDirection = pcall(function()
			return Enum.ScrollingDirection.Y
		end)
		if okDirection then
			setProp(self.frame, "ScrollingDirection", scrollingDirection)
		end
		setProp(self.frame, "CanvasSize", udim2(0, 0, 0, 0))
		local listPadding = track(create("UIPadding"))
		if listPadding then
			setProp(listPadding, "PaddingTop", udim(0, 2))
			setProp(listPadding, "PaddingLeft", udim(0, 2))
			setProp(listPadding, "PaddingRight", udim(0, 2))
			setProp(listPadding, "PaddingBottom", udim(0, 2))
			listPadding.Parent = self.frame
		end
		local corner = track(create("UICorner"))
		if corner then
			setProp(corner, "CornerRadius", udim(0, 10))
			corner.Parent = self.frame
		end
	end

	function self:SetEmbedded(embedded)
		if embedded then
			setProp(self.frame, "Position", udim2(0, 0, 0, 0))
			setProp(self.frame, "Size", udim2(1, 0, 1, 0))
		end
		return self
	end

	local function layout()
		table.sort(self.order, function(a, b)
			local orderA = self.items[a] and self.items[a].order or 0
			local orderB = self.items[b] and self.items[b].order or 0
			if orderA == orderB then
				return a < b
			end
			return orderA < orderB
		end)
		for index, id in ipairs(self.order) do
			local item = self.items[id]
			if item and item.button then
				setProp(item.button, "Position", udim2(0, 4, 0, (index - 1) * 42 + 4))
			end
		end
		setProp(self.frame, "CanvasSize", udim2(0, 0, 0, math.max(#self.order * 42 + 8, 0)))
	end

	function self:AddItem(opts)
		if self.destroyed or type(opts) ~= "table" then
			return nil
		end
		local id = opts.id
		if type(id) ~= "string" or id == "" then
			return nil
		end
		if self.items[id] then
			self.items[id].callback = opts.callback
			return self.items[id]
		end
		local item = {
			id = id,
			label = tostring(opts.label or id),
			icon = tostring(opts.icon or ""),
			order = tonumber(opts.order) or (#self.order + 1),
			callback = opts.callback,
			enabled = opts.enabled ~= false,
			connections = {},
		}
		item.button = track(create("TextButton"))
		if item.button then
			setProp(item.button, "Name", "Item_" .. id)
			setProp(item.button, "Text", item.icon ~= "" and (item.icon .. "  " .. item.label) or item.label)
			setProp(item.button, "Size", udim2(1, -12, 0, 36))
			setProp(item.button, "BackgroundColor3", themeColor(context, "SecondarySurface", rgb(0.15, 0.11, 0.22)))
			setProp(item.button, "TextColor3", themeColor(context, "Text", rgb(0.95, 0.94, 0.98)))
			setProp(item.button, "BorderSizePixel", 0)
			setProp(item.button, "Font", font("Gotham"))
			local okAlignment, leftAlignment = pcall(function()
				return Enum.TextXAlignment.Left
			end)
			if okAlignment then
				setProp(item.button, "TextXAlignment", leftAlignment)
			end
			setProp(item.button, "Parent", self.frame)
			item.indicator = track(create("Frame"))
			if item.indicator then
				setProp(item.indicator, "Name", "Indicator")
				setProp(item.indicator, "Size", udim2(0, 4, 1, 0))
				setProp(item.indicator, "Position", udim2(0, 0, 0, 0))
				setProp(item.indicator, "BackgroundColor3", themeColor(context, "Accent", rgb(0.55, 0.31, 0.9)))
				setProp(item.indicator, "BorderSizePixel", 0)
				setProp(item.indicator, "Visible", false)
				setProp(item.indicator, "Parent", item.button)
			end
			local connection = connect(item.button, function()
				if not item.enabled then
					return
				end
				self:SetActive(id)
				if type(item.callback) == "function" then
					pcall(item.callback, id, item)
				end
			end)
			if connection ~= nil then
				table.insert(item.connections, connection)
				table.insert(self.connections, connection)
			end
		end
		self.items[id] = item
		table.insert(self.order, id)
		layout()

		function item:GetInstance()
			return item.button
		end

		function item:SetActive(active)
			if item.indicator then
				setProp(item.indicator, "Visible", active == true)
			end
			return item
		end

		function item:SetEnabled(enabled)
			item.enabled = enabled ~= false
			if item.button then
				setProp(item.button, "Active", item.enabled)
			end
			return item
		end

		function item:Destroy()
			for _, entry in ipairs(item.connections) do
				if type(entry.Disconnect) == "function" then
					pcall(entry.Disconnect)
				end
			end
			item.connections = {}
		end

		return item
	end

	function self:SetActive(id)
		if self.destroyed then
			return false
		end
		if id ~= nil and not self.items[id] then
			return false
		end
		self.active = id
		for key, item in pairs(self.items) do
			if item.SetActive then
				item:SetActive(key == id)
			end
		end
		return true
	end

	function self:GetFrame()
		return self.frame
	end

	function self:Destroy()
		self.destroyed = true
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect)
			end
		end
		self.connections = {}
		for _, item in pairs(self.items) do
			if type(item.Destroy) == "function" then
				pcall(item.Destroy)
			end
		end
		self.items = {}
		self.order = {}
		self.context = nil
		self.window = nil
	end

	return self
end

return Sidebar
