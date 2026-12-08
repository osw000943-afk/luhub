local SearchBar = {}
SearchBar.__index = SearchBar

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end

local FALLBACK_COLORS = {
	SecondarySurface = { 44, 44, 66 },
	Accent = { 138, 92, 245 },
	Text = { 240, 240, 255 },
	SecondaryText = { 158, 158, 186 },
}

local function fallbackColor(name)
	local rgb = FALLBACK_COLORS[name] or FALLBACK_COLORS.Surface or FALLBACK_COLORS.SecondarySurface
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

local function connect(signal, callback)
	if type(signal) ~= "table" or type(signal.Connect) ~= "function" then
		return nil
	end
	local ok, connection = pcall(signal.Connect, signal, callback)
	if ok and type(connection) == "table" and type(connection.Disconnect) == "function" then
		return connection
	end
	return nil
end

function SearchBar.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(context, opts)
	local root = create("Frame")
	assign(root, "Name", opts.name or "SearchBar")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 36))
	assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Background"), 1)
	assign(root, "Parent", parent)

	local box = create("TextBox")
	assign(box, "Name", "Input")
	assign(box, "Size", UDim2.new(1, -32, 1, 0))
	assign(box, "Position", UDim2.new(0, 0, 0, 0))
	assign(box, "Text", "")
	assign(box, "PlaceholderText", opts.placeholder or "Search...")
	assign(box, "PlaceholderColor3", theme:Get("SecondaryText"))
	assign(box, "TextColor3", theme:Get("Text"))
	assign(box, "TextSize", opts.textSize or 14)
	paint(box, theme:Get("SecondarySurface"), opts.transparency or 0.1)
	assign(box, "Parent", root)

	local clearButton = create("TextButton")
	assign(clearButton, "Name", "Clear")
	assign(clearButton, "Size", UDim2.new(0, 28, 0, 28))
	assign(clearButton, "Position", UDim2.new(1, -28, 0.5, 0))
	assign(clearButton, "Text", "X")
	assign(clearButton, "TextColor3", theme:Get("SecondaryText"))
	assign(clearButton, "TextSize", 11)
	paint(clearButton, theme:Get("SecondarySurface"), 0.5)
	assign(clearButton, "Parent", root)

	local object = setmetatable({}, SearchBar)
	object.text = ""
	object.instance = root
	object.onChange = type(opts.onChange) == "function" and opts.onChange or nil
	local connections = {}
	local destroyed = false
	local suppress = false

	local function notify(text)
		if type(object.onChange) == "function" then
			object.onChange(text)
		end
	end

	function object:GetText()
		return object.text
	end

	function object:SetText(text)
		if destroyed then
			return
		end
		local value = text == nil and "" or tostring(text)
		if value == object.text then
			assign(box, "Text", value)
			return
		end
		object.text = value
		suppress = true
		assign(box, "Text", value)
		suppress = false
		notify(value)
	end

	function object:SetCallback(fn)
		object.onChange = type(fn) == "function" and fn or nil
	end

	function object:Clear()
		if destroyed then
			return
		end
		object:SetText("")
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
		if type(root) == "table" and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	function object:GetInstance()
		return root
	end

	local changed = connect(read(box, "Changed"), function(property, value)
		if destroyed or suppress then
			return
		end
		if property ~= nil and property ~= "Text" then
			return
		end
		local text = read(box, "Text", "")
		if type(value) == "string" and property == "Text" then
			text = value
			assign(box, "Text", value)
		end
		if type(text) ~= "string" then
			text = tostring(text or "")
		end
		if text == object.text then
			return
		end
		object.text = text
		notify(text)
	end)
	if changed ~= nil then
		table.insert(connections, changed)
	end

	local clearClick = connect(read(clearButton, "MouseButton1Click"), function()
		object:Clear()
	end)
	if clearClick ~= nil then
		table.insert(connections, clearClick)
	end

	if opts.text ~= nil then
		object:SetText(opts.text)
	end
	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "SearchBar", root)
	end
	return object
end

return SearchBar
