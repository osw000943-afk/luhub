local Toggle = {}
Toggle.__index = Toggle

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

local function paint(instance, color, transparency)
	assign(instance, "BackgroundColor3", color)
	assign(instance, "BackgroundTransparency", transparency)
	assign(instance, "Transparency", transparency)
end

local function read(instance, property)
	if instance == nil then
		return nil
	end
	local ok, value = pcall(function()
		return instance[property]
	end)
	if ok then
		return value
	end
	return nil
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

function Toggle.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(context, opts)
	local root = create("Frame")
	assign(root, "Name", opts.name or "Toggle")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 56))
	assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Surface"), opts.transparency or 0.06)
	assign(root, "Parent", parent)

	local label = create("TextLabel")
	assign(label, "Name", "Label")
	assign(label, "Size", UDim2.new(1, -76, 0, 22))
	assign(label, "Position", UDim2.new(0, 12, 0, 8))
	assign(label, "TextColor3", theme:Get("Text"))
	assign(label, "TextSize", opts.textSize or 14)
	assign(label, "Text", opts.label or "")
	paint(label, theme:Get("Background"), 1)
	assign(label, "Parent", root)

	local description = create("TextLabel")
	assign(description, "Name", "Description")
	assign(description, "Size", UDim2.new(1, -76, 0, 20))
	assign(description, "Position", UDim2.new(0, 12, 0, 30))
	assign(description, "TextColor3", theme:Get("SecondaryText"))
	assign(description, "TextSize", (opts.textSize or 14) - 2)
	assign(description, "Text", opts.description or "")
	paint(description, theme:Get("Background"), 1)
	assign(description, "Parent", root)

	local switch = create("TextButton")
	assign(switch, "Name", "Switch")
	assign(switch, "Size", UDim2.new(0, opts.switchWidth or 52, 0, opts.switchHeight or 26))
	assign(switch, "Position", UDim2.new(1, -(opts.switchWidth or 52) - 12, 0.5, -(opts.switchHeight or 26) / 2))
	assign(switch, "Text", "")
	paint(switch, theme:Get("SecondarySurface"), 0)
	assign(switch, "Parent", root)

	local knob = create("Frame")
	assign(knob, "Name", "Knob")
	assign(knob, "Size", UDim2.new(0, (opts.switchHeight or 26) - 8, 0, (opts.switchHeight or 26) - 8))
	assign(knob, "Position", UDim2.new(0, 4, 0, 4))
	paint(knob, theme:Get("Text"), 0)
	assign(knob, "Parent", switch)

	local object = setmetatable({}, Toggle)
	object.value = opts.value == true
	object.enabled = opts.enabled ~= false
	object.onChange = type(opts.onChange) == "function" and opts.onChange or nil
	object.instance = root
	local connections = {}
	local destroyed = false

	local function refresh()
		paint(switch, object.value and theme:Get("Accent") or theme:Get("SecondarySurface"), 0)
		local offset = object.value and (opts.switchWidth or 52) - (opts.switchHeight or 26) or 4
		assign(knob, "Position", UDim2.new(0, offset, 0, 4))
		assign(switch, "Active", object.enabled)
	end

	local function notify()
		if type(object.onChange) == "function" then
			object.onChange(object.value)
		end
	end

	function object:SetState(value)
		if destroyed then
			return
		end
		local nextValue = value == true
		if nextValue == object.value then
			return
		end
		object.value = nextValue
		refresh()
		notify()
	end

	function object:GetState()
		return object.value
	end

	function object:SetCallback(fn)
		object.onChange = type(fn) == "function" and fn or nil
	end

	function object:SetEnabled(enabled)
		if destroyed then
			return
		end
		object.enabled = enabled == true
		assign(switch, "Active", object.enabled)
		assign(root, "Active", object.enabled)
		paint(root, theme:Get("Surface"), object.enabled and (opts.transparency or 0.06) or 0.5)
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

	local function clicked()
		if destroyed or not object.enabled then
			return
		end
		object:SetState(not object.value)
	end

	local switchClick = connect(read(switch, "MouseButton1Click"), clicked)
	if switchClick ~= nil then
		table.insert(connections, switchClick)
	end
	local rootClick = connect(read(root, "MouseButton1Click"), clicked)
	if rootClick ~= nil then
		table.insert(connections, rootClick)
	end

	refresh()
	object:SetEnabled(object.enabled)
	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "Toggle", root)
	end
	return object
end

return Toggle
