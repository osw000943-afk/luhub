local ScrollContainer = {}
ScrollContainer.__index = ScrollContainer

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end

local FALLBACK_COLORS = {
	Background = { 18, 18, 28 },
	Surface = { 30, 30, 46 },
	SecondarySurface = { 44, 44, 66 },
	Accent = { 138, 92, 245 },
}

local function fallbackColor(name)
	local rgb = FALLBACK_COLORS[name] or FALLBACK_COLORS.Surface
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function resolveTheme(opts)
	local context = opts and opts.context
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

function ScrollContainer.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(opts)
	local root = create("Frame")
	assign(root, "Name", opts.name or "ScrollContainer")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 1, 0))
	assign(root, "Position", opts.position or UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Background"), 1)
	assign(root, "ClipsDescendants", true)
	assign(root, "Parent", parent)

	local content = create("Frame")
	assign(content, "Name", "Content")
	assign(content, "Size", opts.contentSize or UDim2.new(1, 0, 0, opts.canvasHeight or 600))
	assign(content, "Position", UDim2.new(0, 0, 0, 0))
	paint(content, theme:Get("Background"), 1)
	assign(content, "Parent", root)

	local barWidth = opts.scrollBarWidth or 8
	local scrollBar = create("Frame")
	assign(scrollBar, "Name", "ScrollBar")
	assign(scrollBar, "Size", UDim2.new(0, barWidth, 1, -8))
	assign(scrollBar, "Position", UDim2.new(1, -barWidth, 0, 4))
	paint(scrollBar, theme:Get("Surface"), 0.35)
	assign(scrollBar, "Visible", false)
	assign(scrollBar, "Parent", root)

	local knob = create("TextButton")
	assign(knob, "Name", "Knob")
	assign(knob, "Size", UDim2.new(1, -2, 0, 40))
	assign(knob, "Position", UDim2.new(0, 1, 0, 0))
	assign(knob, "Text", "")
	paint(knob, theme:Get("Accent"), 0.1)
	assign(knob, "Parent", scrollBar)

	local self = setmetatable({}, ScrollContainer)
	self.context = context
	self.instance = root
	self.content = content
	self.scroll = 0
	self.canvasSize = type(opts.canvasSize) == "number" and opts.canvasSize or 0
	self.viewportSize = type(opts.viewportSize) == "number" and opts.viewportSize or (type(opts.viewportHeight) == "number" and opts.viewportHeight or 400)
	self.maxScroll = 0
	local connections = {}
	local destroyed = false

	local function applyScroll()
		if self.maxScroll <= 0 then
			self.scroll = 0
		end
		assign(content, "Position", UDim2.new(0, 0, 0, -self.scroll))
		local ratio = self.maxScroll > 0 and self.scroll / self.maxScroll or 0
		local viewport = self.viewportSize > 0 and self.viewportSize or 400
		local trackHeight = math.max(1, viewport - 8)
		local knobHeight = math.max(24, trackHeight * viewport / math.max(self.canvasSize, viewport))
		if knobHeight > trackHeight then
			knobHeight = trackHeight
		end
		local knobPosition = ratio * (trackHeight - knobHeight)
		assign(knob, "Size", UDim2.new(1, -2, 0, knobHeight))
		assign(knob, "Position", UDim2.new(0, 1, 0, knobPosition))
		assign(scrollBar, "Visible", self.maxScroll > 0)
	end

	function self:GetContent()
		return content
	end

	function self:UpdateCanvas()
		if destroyed then
			return
		end
		local canvas = self.canvasSize
		if type(opts.canvasSize) ~= "number" then
			local measured = axis(read(content, "AbsoluteSize"), "Y")
			if measured == nil then
				measured = axis(read(content, "Size"), "Y")
			end
			if measured ~= nil and measured > 0 then
				canvas = measured
			end
			local bottom = 0
			local ok, children = pcall(function()
				return content:GetChildren()
			end)
			if ok and type(children) == "table" then
				for _, child in ipairs(children) do
					local top = axis(read(child, "Position"), "Y") or 0
					local height = axis(read(child, "Size"), "Y") or 0
					bottom = math.max(bottom, top + height)
				end
			end
			if bottom > canvas then
				canvas = bottom
			end
		end
		self.canvasSize = canvas
		if type(opts.viewportSize) ~= "number" and type(opts.viewportHeight) ~= "number" then
			local viewport = axis(read(root, "AbsoluteSize"), "Y")
			if viewport == nil or viewport <= 0 then
				viewport = axis(read(root, "Size"), "Y")
			end
			if viewport ~= nil and viewport > 0 then
				self.viewportSize = viewport
			end
		end
		self.maxScroll = math.max(0, self.canvasSize - self.viewportSize)
		if self.scroll > self.maxScroll then
			self.scroll = self.maxScroll
		elseif self.scroll < 0 then
			self.scroll = 0
		end
		applyScroll()
	end

	function self:ScrollTo(value)
		if destroyed then
			return
		end
		local target = type(value) == "number" and value or 0
		if target >= 0 and target <= 1 then
			target = target * self.maxScroll
		end
		if target < 0 then
			target = 0
		elseif target > self.maxScroll then
			target = self.maxScroll
		end
		self.scroll = target
		applyScroll()
	end

	function self:GetScroll()
		return self.scroll
	end

	function self:Destroy()
		if destroyed then
			return
		end
		destroyed = true
		for _, connection in ipairs(connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		table.clear(connections)
		if root ~= nil and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	function self:GetInstance()
		return root
	end

	local function handleInput(input)
		if destroyed or input == nil then
			return
		end
		local inputType = input.UserInputType
		local wheel = inputType == "MouseWheel"
		local okEnum, mouseWheel = pcall(function()
			return Enum.UserInputType.MouseWheel
		end)
		if okEnum and inputType == mouseWheel then
			wheel = true
		end
		if not wheel then
			return
		end
		local position = input.Position
		local delta = read(position, "Z")
		if type(delta) ~= "number" then
			delta = read(read(input, "Delta"), "Z")
		end
		if type(delta) ~= "number" or delta == 0 then
			return
		end
		local steps = math.abs(delta) <= 1 and delta or delta / 120
		local step = type(opts.wheelStep) == "number" and opts.wheelStep or 60
		self:ScrollTo(self.scroll - steps * step)
	end

	local userInputService = context and context.services and context.services.UserInputService
	local serviceConnection = connect(read(userInputService, "InputChanged"), handleInput)
	if serviceConnection ~= nil then
		table.insert(connections, serviceConnection)
	end
	local rootConnection = connect(read(root, "InputChanged"), handleInput)
	if rootConnection ~= nil then
		table.insert(connections, rootConnection)
	end
	local contentChanged = connect(read(content, "Changed"), function(property)
		if property == nil or property == "Size" then
			self:UpdateCanvas()
		end
	end)
	if contentChanged ~= nil then
		table.insert(connections, contentChanged)
	end
	local rootChanged = connect(read(root, "Changed"), function(property)
		if property == nil or property == "Size" then
			self:UpdateCanvas()
		end
	end)
	if rootChanged ~= nil then
		table.insert(connections, rootChanged)
	end
	local barClick = connect(read(scrollBar, "MouseButton1Click"), function(position)
		if destroyed then
			return
		end
		local y = axis(position, "Y")
		if y == nil then
			return
		end
		local trackHeight = math.max(1, self.viewportSize - 8)
		self:ScrollTo(math.max(0, math.min(1, y / trackHeight)))
	end)
	if barClick ~= nil then
		table.insert(connections, barClick)
	end

	self:UpdateCanvas()
	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "ScrollContainer", root)
	end
	return self
end

return ScrollContainer
