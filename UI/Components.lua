local Components = {}
Components.__index = Components

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end
local Toggle = require(script.Parent.Toggle)
local Slider = require(script.Parent.Slider)
local Dropdown = require(script.Parent.Dropdown)
local SearchBar = require(script.Parent.SearchBar)

local FALLBACK_COLORS = {
	Background = { 18, 18, 28 },
	Surface = { 30, 30, 46 },
	SecondarySurface = { 44, 44, 66 },
	Accent = { 138, 92, 245 },
	AccentHighlight = { 180, 145, 255 },
	Text = { 240, 240, 255 },
	SecondaryText = { 158, 158, 186 },
	Success = { 72, 200, 132 },
	Error = { 234, 84, 102 },
	Border = { 70, 70, 104 },
}

local function fallbackColor(name)
	local rgb = FALLBACK_COLORS[name] or FALLBACK_COLORS.Surface
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function resolveTheme(context, opts)
	local theme = opts and opts.theme
	if theme == nil and context and context.ui then
		theme = context.ui.theme
	end
	if theme == nil and context then
		theme = context.theme
	end
	if theme == nil and type(Theme) == "table" and type(Theme.new) == "function" then
		local ok, created = pcall(Theme.new, context)
		if ok and created ~= nil then
			theme = created
		end
	end
	if type(theme) == "table" and type(theme.Get) == "function" then
		return {
			Get = function(_, name)
				local ok, color = pcall(theme.Get, theme, name)
				if ok and color ~= nil then
					return color
				end
				return fallbackColor(name)
			end,
		}
	end
	if type(theme) == "table" then
		return {
			Get = function(_, name)
				local color = theme[name]
				if color ~= nil then
					return color
				end
				return fallbackColor(name)
			end,
		}
	end
	return {
		Get = function(_, name)
			return fallbackColor(name)
		end,
	}
end

local function create(className)
	local ok, instance = pcall(Instance.new, className)
	if ok and instance ~= nil then
		return instance
	end
	return nil
end

local function assign(instance, property, value)
	if instance == nil then
		return
	end
	pcall(function()
		instance[property] = value
	end)
end

local function read(instance, property, fallback)
	if instance == nil then
		return fallback
	end
	local ok, value = pcall(function()
		return instance[property]
	end)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

local function paint(instance, color, transparency)
	assign(instance, "BackgroundColor3", color)
	assign(instance, "BackgroundTransparency", transparency)
	assign(instance, "Transparency", transparency)
end

local function corner(instance, radius)
	if instance == nil then
		return nil
	end
	local element = create("UICorner")
	if element == nil then
		return nil
	end
	assign(element, "CornerRadius", UDim2.new(0, radius, 0, radius))
	assign(element, "Parent", instance)
	return element
end

local function listLayout(instance, padding)
	if instance == nil then
		return nil
	end
	local element = create("UIListLayout")
	if element == nil then
		return nil
	end
	local ok, spacing = pcall(UDim.new, 0, padding)
	if ok then
		assign(element, "Padding", spacing)
	end
	assign(element, "Parent", instance)
	return element
end

local function connect(signal, callback)
	if signal == nil or type(signal.Connect) ~= "function" then
		return nil
	end
	local ok, connection = pcall(signal.Connect, signal, callback)
	if ok and connection ~= nil and type(connection.Disconnect) == "function" then
		return connection
	end
	return nil
end

local function track(context, name, instance)
	local cleanup = context and context.cleanup
	if instance ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, name, instance)
	end
end

local function colorOf(theme, value, fallbackKey)
	if type(value) == "string" then
		return theme:Get(value)
	end
	if value ~= nil then
		return value
	end
	return theme:Get(fallbackKey)
end

local function baseObject(context, name, root, textTarget)
	local object = { instance = root, text = "", visible = true }
	local connections = {}
	local destroyed = false

	function object:SetText(text)
		if destroyed then
			return
		end
		object.text = text == nil and "" or tostring(text)
		assign(textTarget or root, "Text", object.text)
	end

	function object:SetVisible(visible)
		if destroyed then
			return
		end
		object.visible = visible == true
		assign(root, "Visible", object.visible)
	end

	function object:GetInstance()
		return root
	end

	function object:_connect(signal, callback)
		local connection = connect(signal, callback)
		if connection ~= nil then
			table.insert(connections, connection)
		end
		return connection
	end

	function object:Destroy()
		if destroyed then
			return
		end
		destroyed = true
		for _, connection in ipairs(connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		if root ~= nil and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	track(context, name, root)
	return object
end

function Components.new(context)
	local self = setmetatable({}, Components)
	self.context = context
	self.theme = resolveTheme(context, {})
	local theme = self.theme
	local layoutOffsets = setmetatable({}, { __mode = "k" })
	local function flowPosition(parent, height)
		local y = layoutOffsets[parent] or 0
		layoutOffsets[parent] = y + height + 8
		return UDim2.new(0, 8, 0, y + 8)
	end
	local function controlOptions(opts)
		local result = {}
		for key, value in pairs(opts or {}) do
			result[key] = value
		end
		result.context = result.context or context
		result.theme = result.theme or theme
		return result
	end

	function self:Label(parent, opts)
		opts = opts or {}
		local root = create("TextLabel")
		assign(root, "Name", opts.name or "Label")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 24))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 24))
		assign(root, "TextColor3", colorOf(theme, opts.textColor, "Text"))
		assign(root, "TextSize", opts.textSize or 14)
		assign(root, "TextXAlignment", opts.textXAlignment)
		if opts.font ~= nil then
			assign(root, "Font", opts.font)
		end
		paint(root, theme:Get("Background"), 1)
		assign(root, "Parent", parent)
		local object = baseObject(context, "Label", root, root)
		object:SetText(opts.text or opts.label or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Card(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "Card")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 120))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 120))
		paint(root, theme:Get("Surface"), opts.transparency or 0.06)
		corner(root, opts.cornerRadius or 12)
		assign(root, "Parent", parent)

		local accent = create("Frame")
		assign(accent, "Name", "Accent")
		assign(accent, "Size", UDim2.new(0, 4, 1, 0))
		assign(accent, "Position", UDim2.new(0, 0, 0, 0))
		paint(accent, colorOf(theme, opts.accent, "Accent"), 0)
		assign(accent, "Parent", root)

		local title = create("TextLabel")
		assign(title, "Name", "Title")
		assign(title, "Size", UDim2.new(1, -24, 0, 26))
		assign(title, "Position", UDim2.new(0, 16, 0, 10))
		assign(title, "TextColor3", theme:Get("Text"))
		assign(title, "TextSize", opts.titleSize or 16)
		paint(title, theme:Get("Background"), 1)
		assign(title, "Parent", root)

		local body = create("TextLabel")
		assign(body, "Name", "Body")
		assign(body, "Size", UDim2.new(1, -24, 1, -46))
		assign(body, "Position", UDim2.new(0, 16, 0, 40))
		assign(body, "TextColor3", theme:Get("SecondaryText"))
		assign(body, "TextSize", opts.bodySize or 13)
		paint(body, theme:Get("Background"), 1)
		assign(body, "Parent", root)

		local object = baseObject(context, "Card", root, body)
		object.title = opts.title or ""
		object.body = opts.body or opts.text or ""
		function object:SetTitle(text)
			object.title = tostring(text == nil and "" or text)
			assign(title, "Text", object.title)
		end
		function object:SetBody(text)
			object.body = tostring(text == nil and "" or text)
			assign(body, "Text", object.body)
		end
		function object:SetAccent(value)
			local chosen = colorOf(theme, value, "Accent")
			paint(accent, chosen, 0)
			object.accent = chosen
		end
		object:SetTitle(object.title)
		object:SetBody(object.body)
		object:SetAccent(opts.accent)
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Button(parent, opts)
		opts = opts or {}
		local root = create("TextButton")
		assign(root, "Name", opts.name or "Button")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 38))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 38))
		assign(root, "TextColor3", theme:Get("Text"))
		assign(root, "TextSize", opts.textSize or 14)
		corner(root, opts.cornerRadius or 10)
		assign(root, "Parent", parent)

		local object = baseObject(context, "Button", root, root)
		object.active = opts.active ~= false
		local callback = type(opts.callback) == "function" and opts.callback or opts.onClick
		if type(callback) == "function" then
			object.onClick = callback
		end

		function object:SetCallback(fn)
			callback = type(fn) == "function" and fn or nil
			object.onClick = callback
		end

		function object:SetActive(active)
			object.active = active == true
			assign(root, "Active", object.active)
			paint(root, object.active and theme:Get("Accent") or theme:Get("SecondarySurface"), object.active and 0.05 or 0.5)
		end

		object:_connect(read(root, "MouseButton1Click"), function()
			if object.active and type(callback) == "function" then
				callback()
			end
		end)
		object:SetText(opts.text or opts.label or "Button")
		object:SetActive(object.active)
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Progress(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "Progress")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 48))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 48))
		paint(root, theme:Get("Surface"), opts.transparency or 0.06)
		corner(root, opts.cornerRadius or 8)
		assign(root, "Parent", parent)

		local label = create("TextLabel")
		assign(label, "Name", "Label")
		assign(label, "Size", UDim2.new(1, -20, 0, 18))
		assign(label, "Position", UDim2.new(0, 10, 0, 4))
		assign(label, "TextColor3", theme:Get("Text"))
		assign(label, "TextSize", opts.textSize or 12)
		paint(label, theme:Get("Background"), 1)
		assign(label, "Parent", root)

		local percent = create("TextLabel")
		assign(percent, "Name", "Percent")
		assign(percent, "Size", UDim2.new(0, 48, 0, 18))
		assign(percent, "Position", UDim2.new(1, -54, 0, 4))
		assign(percent, "TextColor3", theme:Get("SecondaryText"))
		assign(percent, "TextSize", opts.textSize or 12)
		paint(percent, theme:Get("Background"), 1)
		assign(percent, "Parent", root)

		local barBackground = create("Frame")
		assign(barBackground, "Name", "BarBackground")
		assign(barBackground, "Size", UDim2.new(1, -20, 0, 10))
		assign(barBackground, "Position", UDim2.new(0, 10, 0, 28))
		paint(barBackground, theme:Get("SecondarySurface"), 0.2)
		corner(barBackground, 5)
		assign(barBackground, "Parent", root)

		local fill = create("Frame")
		assign(fill, "Name", "Fill")
		assign(fill, "Size", UDim2.new(0, 0, 1, 0))
		assign(fill, "Position", UDim2.new(0, 0, 0, 0))
		paint(fill, theme:Get("Accent"), 0)
		corner(fill, 5)
		assign(fill, "Parent", barBackground)

		local object = baseObject(context, "Progress", root, label)
		object.value = 0
		function object:SetValue(value)
			local number = type(value) == "number" and value or 0
			if number < 0 then
				number = 0
			elseif number > 1 then
				number = 1
			end
			object.value = number
			assign(fill, "Size", UDim2.new(number, 0, 1, 0))
			assign(percent, "Text", math.floor(number * 100) .. "%")
		end
		function object:SetLabel(text)
			object:SetText(text)
		end
		object:SetLabel(opts.label or opts.text or "")
		object:SetValue(opts.value or 0)
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Badge(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "Badge")
		assign(root, "Size", opts.size or UDim2.new(0, opts.width or 80, 0, opts.height or 24))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 24))
		paint(root, colorOf(theme, opts.color, "Accent"), opts.transparency or 0.1)
		corner(root, opts.cornerRadius or 8)
		assign(root, "Parent", parent)

		local textLabel = create("TextLabel")
		assign(textLabel, "Name", "Text")
		assign(textLabel, "Size", UDim2.new(1, 0, 1, 0))
		assign(textLabel, "TextColor3", theme:Get("Text"))
		assign(textLabel, "TextSize", opts.textSize or 11)
		paint(textLabel, theme:Get("Background"), 1)
		assign(textLabel, "Parent", root)

		local object = baseObject(context, "Badge", root, textLabel)
		object:SetText(opts.text or opts.label or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Section(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "Section")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 160))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 160))
		paint(root, theme:Get("Surface"), opts.transparency or 0.06)
		corner(root, opts.cornerRadius or 12)
		assign(root, "Parent", parent)

		local header = create("TextLabel")
		assign(header, "Name", "Header")
		assign(header, "Size", UDim2.new(1, -24, 0, 28))
		assign(header, "Position", UDim2.new(0, 12, 0, 8))
		assign(header, "TextColor3", theme:Get("Text"))
		assign(header, "TextSize", opts.textSize or 15)
		paint(header, theme:Get("Background"), 1)
		assign(header, "Parent", root)

		local body = create("Frame")
		assign(body, "Name", "Body")
		assign(body, "Size", UDim2.new(1, -24, 1, -42))
		assign(body, "Position", UDim2.new(0, 12, 0, 38))
		paint(body, theme:Get("Background"), 1)
		assign(body, "Parent", root)
		listLayout(body, opts.padding or 8)

		local object = baseObject(context, "Section", root, header)
		function object:SetBodyVisible(visible)
			assign(body, "Visible", visible == true)
		end
		object:SetText(opts.text or opts.label or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Divider(parent)
		local root = create("Frame")
		assign(root, "Name", "Divider")
		assign(root, "Size", UDim2.new(1, 0, 0, 1))
		assign(root, "Position", flowPosition(parent, 1))
		paint(root, theme:Get("Border"), 0.1)
		assign(root, "Parent", parent)
		local object = baseObject(context, "Divider", root, nil)
		object:SetVisible(true)
		return object
	end

	function self:IconLabel(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "IconLabel")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 32))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 32))
		paint(root, theme:Get("Background"), 1)
		assign(root, "Parent", parent)

		local icon = create("ImageLabel")
		assign(icon, "Name", "Icon")
		assign(icon, "Size", UDim2.new(0, opts.iconSize or 20, 0, opts.iconSize or 20))
		assign(icon, "Position", UDim2.new(0, 0, 0.5, 0))
		assign(icon, "AnchorPoint", Vector2.new(0, 0.5))
		assign(icon, "Image", opts.image or "")
		assign(icon, "ImageColor3", colorOf(theme, opts.iconColor, "Accent"))
		paint(icon, theme:Get("Background"), 1)
		assign(icon, "Parent", root)

		local textLabel = create("TextLabel")
		assign(textLabel, "Name", "Text")
		assign(textLabel, "Size", UDim2.new(1, -(opts.iconSize or 20) - 8, 1, 0))
		assign(textLabel, "Position", UDim2.new(0, (opts.iconSize or 20) + 8, 0, 0))
		assign(textLabel, "TextColor3", theme:Get("Text"))
		assign(textLabel, "TextSize", opts.textSize or 13)
		paint(textLabel, theme:Get("Background"), 1)
		assign(textLabel, "Parent", root)

		local object = baseObject(context, "IconLabel", root, textLabel)
		object:SetText(opts.text or opts.label or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:StatTile(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "StatTile")
		assign(root, "Size", opts.size or UDim2.new(0, opts.width or 140, 0, opts.height or 80))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 80))
		paint(root, theme:Get("Surface"), opts.transparency or 0.06)
		corner(root, opts.cornerRadius or 10)
		assign(root, "Parent", parent)

		local valueLabel = create("TextLabel")
		assign(valueLabel, "Name", "Value")
		assign(valueLabel, "Size", UDim2.new(1, -16, 0, 36))
		assign(valueLabel, "Position", UDim2.new(0, 8, 0, 8))
		assign(valueLabel, "TextColor3", colorOf(theme, opts.valueColor, "Accent"))
		assign(valueLabel, "TextSize", opts.valueSize or 22)
		paint(valueLabel, theme:Get("Background"), 1)
		assign(valueLabel, "Parent", root)

		local title = create("TextLabel")
		assign(title, "Name", "Title")
		assign(title, "Size", UDim2.new(1, -16, 0, 24))
		assign(title, "Position", UDim2.new(0, 8, 0, 44))
		assign(title, "TextColor3", theme:Get("SecondaryText"))
		assign(title, "TextSize", opts.textSize or 12)
		paint(title, theme:Get("Background"), 1)
		assign(title, "Parent", root)

		local object = baseObject(context, "StatTile", root, valueLabel)
		object.title = opts.title or opts.label or ""
		assign(title, "Text", object.title)
		object:SetText(opts.value or opts.text or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:TextBox(parent, opts)
		opts = opts or {}
		local root = create("TextBox")
		assign(root, "Name", opts.name or "TextBox")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 36))
		assign(root, "Position", opts.position or flowPosition(parent, opts.height or 36))
		assign(root, "TextColor3", theme:Get("Text"))
		assign(root, "TextSize", opts.textSize or 14)
		assign(root, "PlaceholderText", opts.placeholder or "")
		assign(root, "PlaceholderColor3", theme:Get("SecondaryText"))
		assign(root, "MultiLine", opts.multiLine == true)
		assign(root, "TextWrapped", opts.textWrapped == true)
		assign(root, "ClearTextOnFocus", opts.clearTextOnFocus ~= false)
		paint(root, theme:Get("SecondarySurface"), opts.transparency or 0.1)
		corner(root, opts.cornerRadius or 8)
		assign(root, "Parent", parent)

		local object = baseObject(context, "TextBox", root, root)
		object:SetText(opts.text or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Toggle(parent, opts)
		return Toggle.new(parent, controlOptions(opts))
	end

	function self:Slider(parent, opts)
		return Slider.new(parent, controlOptions(opts))
	end

	function self:Dropdown(parent, opts)
		return Dropdown.new(parent, controlOptions(opts))
	end

	function self:SearchBar(parent, opts)
		return SearchBar.new(parent, controlOptions(opts))
	end

	function self:EmptyState(parent, opts)
		opts = opts or {}
		local root = create("Frame")
		assign(root, "Name", opts.name or "EmptyState")
		assign(root, "Size", opts.size or UDim2.new(1, 0, 1, 0))
		assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
		paint(root, theme:Get("Background"), 1)
		assign(root, "Parent", parent)

		local icon = create("TextLabel")
		assign(icon, "Name", "Icon")
		assign(icon, "Size", UDim2.new(1, 0, 0, 44))
		assign(icon, "Position", UDim2.new(0, 0, 0.3, 0))
		assign(icon, "TextColor3", theme:Get("SecondaryText"))
		assign(icon, "TextSize", opts.iconSize or 32)
		paint(icon, theme:Get("Background"), 1)
		assign(icon, "Parent", root)
		assign(icon, "Text", opts.icon or "")

		local textLabel = create("TextLabel")
		assign(textLabel, "Name", "Text")
		assign(textLabel, "Size", UDim2.new(1, -32, 0, 48))
		assign(textLabel, "Position", UDim2.new(0, 16, 0.5, -24))
		assign(textLabel, "TextColor3", theme:Get("SecondaryText"))
		assign(textLabel, "TextSize", opts.textSize or 14)
		paint(textLabel, theme:Get("Background"), 1)
		assign(textLabel, "Parent", root)

		local object = baseObject(context, "EmptyState", root, textLabel)
		object:SetText(opts.text or opts.message or "")
		object:SetVisible(opts.visible ~= false)
		return object
	end

	function self:Destroy()
		self.context = nil
		self.theme = nil
	end

	for name, method in pairs(self) do
		if type(method) == "function" then
			local original = method
			self[name] = function(first, ...)
				if first == self then
					return original(self, ...)
				end
				return original(self, first, ...)
			end
		end
	end

	return self
end

return Components
