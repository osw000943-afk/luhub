local Dropdown = {}
Dropdown.__index = Dropdown

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end

local FALLBACK_COLORS = {
	Surface = { 30, 30, 46 },
	SecondarySurface = { 44, 44, 66 },
	Accent = { 138, 92, 245 },
	Text = { 240, 240, 255 },
	SecondaryText = { 158, 158, 186 },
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

local function normalizeItems(items)
	local result = {}
	if type(items) ~= "table" then
		return result
	end
	for _, item in ipairs(items) do
		if type(item) == "table" then
			local label = item.label or item.text or item.name or item.title
			local value = item.value
			if value == nil then
				value = label ~= nil and label or item
			end
			table.insert(result, {
				label = tostring(label ~= nil and label or value),
				value = value,
			})
		else
			table.insert(result, { label = tostring(item), value = item })
		end
	end
	return result
end

function Dropdown.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(context, opts)
	local root = create("Frame")
	assign(root, "Name", opts.name or "Dropdown")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 42))
	assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Background"), 1)
	assign(root, "Parent", parent)

	local button = create("TextButton")
	assign(button, "Name", "Selected")
	assign(button, "Size", UDim2.new(1, 0, 0, opts.height or 38))
	assign(button, "Position", UDim2.new(0, 0, 0, 0))
	assign(button, "TextColor3", theme:Get("Text"))
	assign(button, "TextSize", opts.textSize or 14)
	paint(button, theme:Get("SecondarySurface"), opts.transparency or 0.1)
	assign(button, "Parent", root)

	local list = create("Frame")
	assign(list, "Name", "List")
	assign(list, "Size", UDim2.new(1, 0, 0, opts.listHeight or 160))
	assign(list, "Position", UDim2.new(0, 0, 1, 4))
	paint(list, theme:Get("Surface"), 0.02)
	assign(list, "Visible", false)
	assign(list, "Parent", root)

	local object = setmetatable({}, Dropdown)
	object.items = {}
	object.value = opts.value
	object.instance = root
	object.placeholder = opts.placeholder or "Select..."
	local connections = {}
	local itemConnections = {}
	local itemButtons = {}
	local destroyed = false

	local function display()
		local text = object.placeholder
		for _, item in ipairs(object.items) do
			if item.value == object.value then
				text = item.label
				break
			end
		end
		if text == object.placeholder and object.value ~= nil then
			text = tostring(object.value)
		end
		assign(button, "Text", text)
		object.text = text
	end

	local function hideList()
		assign(list, "Visible", false)
	end

	local function notify(value)
		if type(object.onChange) == "function" then
			object.onChange(value)
		end
	end

	object.onChange = type(opts.onChange) == "function" and opts.onChange or nil

	function object:SetItems(items)
		if destroyed then
			return
		end
		for _, connection in ipairs(itemConnections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		table.clear(itemConnections)
		for index, itemButton in ipairs(itemButtons) do
			assign(itemButton, "Name", "OldItem_" .. index)
			assign(itemButton, "Parent", nil)
			if type(itemButton.Destroy) == "function" then
				pcall(itemButton.Destroy, itemButton)
			end
		end
		table.clear(itemButtons)
		if type(list.ClearAllChildren) == "function" then
			pcall(list.ClearAllChildren, list)
		end
		object.items = normalizeItems(items)
		for index, item in ipairs(object.items) do
			local itemButton = create("TextButton")
			assign(itemButton, "Name", "Item_" .. index)
			assign(itemButton, "Size", UDim2.new(1, -8, 0, opts.itemHeight or 32))
			assign(itemButton, "Position", UDim2.new(0, 4, 0, (index - 1) * (opts.itemHeight or 32) + 4))
			assign(itemButton, "Text", item.label)
			assign(itemButton, "TextColor3", theme:Get("Text"))
			assign(itemButton, "TextSize", (opts.textSize or 14) - 1)
			paint(itemButton, theme:Get("Surface"), 0.08)
			assign(itemButton, "Parent", list)
			table.insert(itemButtons, itemButton)
			local connection = connect(read(itemButton, "MouseButton1Click"), function()
				if destroyed then
					return
				end
				object:SetValue(item.value)
				hideList()
			end)
			if connection ~= nil then
				table.insert(itemConnections, connection)
			end
		end
		display()
	end

	function object:SetValue(value)
		if destroyed then
			return
		end
		if value == object.value then
			display()
			return
		end
		object.value = value
		display()
		hideList()
		notify(value)
	end

	function object:GetValue()
		return object.value
	end

	function object:SetCallback(fn)
		object.onChange = type(fn) == "function" and fn or nil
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
		for _, connection in ipairs(itemConnections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		table.clear(connections)
		table.clear(itemConnections)
		table.clear(itemButtons)
		if type(root) == "table" and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	function object:GetInstance()
		return root
	end

	local function toggleList()
		if destroyed then
			return
		end
		local visible = read(list, "Visible", false) == true
		assign(list, "Visible", not visible)
	end

	local buttonClick = connect(read(button, "MouseButton1Click"), toggleList)
	if buttonClick ~= nil then
		table.insert(connections, buttonClick)
	end
	local rootClick = connect(read(root, "MouseButton1Click"), toggleList)
	if rootClick ~= nil then
		table.insert(connections, rootClick)
	end

	object:SetItems(opts.items or {})
	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "Dropdown", root)
	end
	return object
end

return Dropdown
