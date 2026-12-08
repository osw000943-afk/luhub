local Slider = {}
Slider.__index = Slider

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
	if signal == nil or type(signal.Connect) ~= "function" then
		return nil
	end
	local ok, connection = pcall(signal.Connect, signal, callback)
	if ok and connection ~= nil and type(connection.Disconnect) == "function" then
		return connection
	end
	return nil
end

local function axis(value, name)
	if type(value) == "number" then
		return value
	end
	if value == nil then
		return nil
	end
	local ok, component = pcall(function()
		return value[name]
	end)
	if not ok then
		return nil
	end
	if type(component) == "number" then
		return component
	end
	local okOffset, offset = pcall(function()
		return component.Offset
	end)
	if okOffset and type(offset) == "number" then
		return offset
	end
	local okScale, scale = pcall(function()
		return component.Scale
	end)
	if okScale and type(scale) == "number" then
		return scale
	end
	return nil
end

function Slider.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(context, opts)
	local min = type(opts.min) == "number" and opts.min or 0
	local max = type(opts.max) == "number" and opts.max or 100
	if max < min then
		min, max = max, min
	end
	local step = type(opts.step) == "number" and math.abs(opts.step) or 1
	if step == 0 then
		step = 1
	end

	local root = create("Frame")
	assign(root, "Name", opts.name or "Slider")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 0, opts.height or 60))
	assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Surface"), opts.transparency or 0.06)
	assign(root, "Parent", parent)

	local label = create("TextLabel")
	assign(label, "Name", "Label")
	assign(label, "Size", UDim2.new(0.7, 0, 0, 22))
	assign(label, "Position", UDim2.new(0, 12, 0, 6))
	assign(label, "TextColor3", theme:Get("Text"))
	assign(label, "TextSize", opts.textSize or 14)
	assign(label, "Text", opts.label or "")
	paint(label, theme:Get("Background"), 1)
	assign(label, "Parent", root)

	local valueLabel = create("TextLabel")
	assign(valueLabel, "Name", "Value")
	assign(valueLabel, "Size", UDim2.new(0.25, 0, 0, 22))
	assign(valueLabel, "Position", UDim2.new(0.72, 0, 0, 6))
	assign(valueLabel, "TextColor3", theme:Get("Accent"))
	assign(valueLabel, "TextSize", opts.textSize or 14)
	paint(valueLabel, theme:Get("Background"), 1)
	assign(valueLabel, "Parent", root)

	local track = create("TextButton")
	assign(track, "Name", "Track")
	assign(track, "Size", UDim2.new(1, -24, 0, opts.trackHeight or 8))
	assign(track, "Position", UDim2.new(0, 12, 0, 38))
	assign(track, "Text", "")
	paint(track, theme:Get("SecondarySurface"), 0)
	assign(track, "Parent", root)

	local fill = create("Frame")
	assign(fill, "Name", "Fill")
	assign(fill, "Size", UDim2.new(0, 0, 1, 0))
	assign(fill, "Position", UDim2.new(0, 0, 0, 0))
	paint(fill, theme:Get("Accent"), 0)
	assign(fill, "Parent", track)

	local knob = create("Frame")
	assign(knob, "Name", "Knob")
	assign(knob, "Size", UDim2.new(0, opts.knobSize or 14, 0, opts.knobSize or 14))
	assign(knob, "Position", UDim2.new(0, 0, 0.5, -(opts.knobSize or 14) / 2))
	paint(knob, theme:Get("Text"), 0)
	assign(knob, "Parent", track)

	local object = setmetatable({}, Slider)
	object.min = min
	object.max = max
	object.step = step
	object.value = min
	object.enabled = opts.enabled ~= false
	object.onChange = type(opts.onChange) == "function" and opts.onChange or nil
	object.instance = root
	local connections = {}
	local destroyed = false

	local function snap(value)
		local number = type(value) == "number" and value or min
		if number ~= number then
			number = min
		end
		if number < min then
			number = min
		elseif number > max then
			number = max
		end
		if number == min or number == max then
			return number
		end
		local steps = math.floor((number - min) / step + 0.5)
		local snapped = min + steps * step
		if snapped < min then
			snapped = min
		elseif snapped > max then
			snapped = max
		end
		return math.floor(snapped * 1000000 + 0.5) / 1000000
	end

	local function refresh()
		local ratio = max > min and (object.value - min) / (max - min) or 0
		assign(fill, "Size", UDim2.new(ratio, 0, 1, 0))
		local knobSize = opts.knobSize or 14
		local width = axis(read(track, "AbsoluteSize"), "X") or opts.width or 200
		assign(knob, "Position", UDim2.new(ratio, -knobSize * ratio, 0.5, -knobSize / 2))
		assign(valueLabel, "Text", tostring(object.value))
		paint(track, object.enabled and theme:Get("SecondarySurface") or theme:Get("Surface"), 0)
		assign(track, "Active", object.enabled)
		if ratio > 0 and width > 0 then
			assign(knob, "Visible", true)
		end
	end

	local function notify()
		if type(object.onChange) == "function" then
			object.onChange(object.value)
		end
	end

	function object:SetValue(value)
		if destroyed then
			return
		end
		local nextValue = snap(value)
		if nextValue == object.value then
			refresh()
			return
		end
		object.value = nextValue
		refresh()
		notify()
	end

	function object:GetValue()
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
		refresh()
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

	function object:GetInstance()
		return root
	end

	local function applyPosition(position)
		if destroyed or not object.enabled then
			return
		end
		local ratio
		if type(position) == "number" then
			if position > 1 then
				ratio = max > min and (position - min) / (max - min) or 0
			else
				ratio = position
			end
		elseif position ~= nil then
			local x = axis(position, "X")
			if x == nil then
				return
			end
			local left = axis(read(track, "AbsolutePosition"), "X") or 0
			local width = axis(read(track, "AbsoluteSize"), "X") or opts.width or 200
			ratio = width > 0 and (x - left) / width or 0
		else
			return
		end
		if ratio < 0 then
			ratio = 0
		elseif ratio > 1 then
			ratio = 1
		end
		object:SetValue(min + ratio * (max - min))
	end

	local function handleInput(input, second)
		if destroyed then
			return
		end
		local position = read(input, "Position")
		if position ~= nil then
			applyPosition(position)
			return
		end
		if input ~= nil then
			applyPosition(input)
			return
		end
		if second ~= nil then
			applyPosition(second)
		end
	end

	local trackClick = connect(read(track, "MouseButton1Click"), function(position)
		handleInput(position)
	end)
	if trackClick ~= nil then
		table.insert(connections, trackClick)
	end
	local trackInput = connect(read(track, "InputChanged"), handleInput)
	if trackInput ~= nil then
		table.insert(connections, trackInput)
	end
	local rootClick = connect(read(root, "MouseButton1Click"), function(position)
		handleInput(position)
	end)
	if rootClick ~= nil then
		table.insert(connections, rootClick)
	end
	local rootInput = connect(read(root, "InputChanged"), handleInput)
	if rootInput ~= nil then
		table.insert(connections, rootInput)
	end

	if opts.value ~= nil then
		object.value = snap(opts.value)
	end
	refresh()
	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "Slider", root)
	end
	return object
end

return Slider
