local Toast = {}
Toast.__index = Toast

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end

local FALLBACK_COLORS = {
	Surface = { 30, 30, 46 },
	Accent = { 138, 92, 245 },
	AccentHighlight = { 180, 145, 255 },
	Text = { 240, 240, 255 },
	SecondaryText = { 158, 158, 186 },
	Success = { 72, 200, 132 },
	Error = { 234, 84, 102 },
}

local function fallbackColor(name)
	local rgb = FALLBACK_COLORS[name] or FALLBACK_COLORS.Accent
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function resolveTheme(context)
	local theme = context and context.ui and context.ui.theme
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

local function animate(context, method, instance, duration)
	local animation = context and context.ui and context.ui.animation
	if instance == nil or type(animation) ~= "table" or type(animation[method]) ~= "function" then
		return
	end
	pcall(animation[method], animation, instance, duration)
end

local function parseItem(...)
	local args = table.pack(...)
	if type(args[1]) == "table" then
		return args[1]
	end
	return {
		id = args[1],
		kind = args[2],
		title = args[3],
		message = args[4],
		duration = args[5],
	}
end

function Toast.new(context, parent)
	context = context or {}
	local self = setmetatable({}, Toast)
	local theme = resolveTheme(context)
	local root = create("Frame")
	assign(root, "Name", "Toasts")
	assign(root, "Size", UDim2.new(0, 320, 1, 0))
	assign(root, "Position", UDim2.new(1, -328, 0, 0))
	paint(root, theme:Get("Background"), 1)
	assign(root, "Parent", parent)

	self.context = context
	self.parent = parent
	self.instance = root
	self.items = {}
	self.order = {}
	self.nextId = 0
	local connections = {}
	local destroyed = false

	local function relayout()
		for index, id in ipairs(self.order) do
			local record = self.items[id]
			if record ~= nil and record.frame ~= nil then
				assign(record.frame, "Position", UDim2.new(1, -12, 0, 12 + (index - 1) * (record.height + 8)))
				assign(record.frame, "LayoutOrder", index)
			end
		end
	end

	local function removeItem(id)
		local record = self.items[id]
		if record == nil then
			return false
		end
		self.items[id] = nil
		for index, value in ipairs(self.order) do
			if value == id then
				table.remove(self.order, index)
				break
			end
		end
		for _, connection in ipairs(record.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		if type(record.frame) == "table" and type(record.frame.Destroy) == "function" then
			pcall(record.frame.Destroy, record.frame)
		end
		relayout()
		return true
	end

	local function render(item)
		if destroyed or type(item) ~= "table" then
			return nil
		end
		local id = item.id
		if id == nil then
			self.nextId += 1
			id = self.nextId
		end
		if self.items[id] ~= nil then
			return self.items[id].frame
		end
		local height = type(item.height) == "number" and item.height or 72
		local kind = item.kind or "Info"
		local colorKey = "Accent"
		if kind == "Success" then
			colorKey = "Success"
		elseif kind == "Error" then
			colorKey = "Error"
		elseif kind == "Warning" then
			colorKey = "AccentHighlight"
		end
		local frame = create("Frame")
		assign(frame, "Name", "Toast_" .. tostring(id))
		assign(frame, "Size", UDim2.new(0, 300, 0, height))
		assign(frame, "Position", UDim2.new(1, -12, 0, 12))
		paint(frame, theme:Get("Surface"), 0.05)
		assign(frame, "Parent", root)

		local indicator = create("Frame")
		assign(indicator, "Name", "Indicator")
		assign(indicator, "Size", UDim2.new(0, 4, 1, 0))
		assign(indicator, "Position", UDim2.new(0, 0, 0, 0))
		paint(indicator, theme:Get(colorKey), 0)
		assign(indicator, "Parent", frame)

		local titleLabel = create("TextLabel")
		assign(titleLabel, "Name", "Title")
		assign(titleLabel, "Size", UDim2.new(1, -48, 0, 24))
		assign(titleLabel, "Position", UDim2.new(0, 12, 0, 8))
		assign(titleLabel, "TextColor3", theme:Get("Text"))
		assign(titleLabel, "TextSize", 14)
		assign(titleLabel, "Text", tostring(item.title or ""))
		paint(titleLabel, theme:Get("Background"), 1)
		assign(titleLabel, "Parent", frame)

		local messageLabel = create("TextLabel")
		assign(messageLabel, "Name", "Message")
		assign(messageLabel, "Size", UDim2.new(1, -48, 0, 28))
		assign(messageLabel, "Position", UDim2.new(0, 12, 0, 34))
		assign(messageLabel, "TextColor3", theme:Get("SecondaryText"))
		assign(messageLabel, "TextSize", 12)
		assign(messageLabel, "Text", tostring(item.message or ""))
		paint(messageLabel, theme:Get("Background"), 1)
		assign(messageLabel, "Parent", frame)

		local close = create("TextButton")
		assign(close, "Name", "Close")
		assign(close, "Size", UDim2.new(0, 28, 0, 28))
		assign(close, "Position", UDim2.new(1, -32, 0, 10))
		assign(close, "Text", "X")
		assign(close, "TextColor3", theme:Get("SecondaryText"))
		assign(close, "TextSize", 12)
		paint(close, theme:Get("SecondarySurface"), 0.3)
		assign(close, "Parent", frame)

		local record = { id = id, frame = frame, height = height, connections = {} }
		self.items[id] = record
		table.insert(self.order, id)
		local closeConnection = connect(read(close, "MouseButton1Click"), function()
			if destroyed then
				return
			end
			self:Dismiss(id)
		end)
		if closeConnection ~= nil then
			table.insert(record.connections, closeConnection)
		end
		relayout()
		animate(context, "FadeIn", frame, 0.15)
		return frame
	end

	local function handleShown(...)
		local item = parseItem(...)
		render(item)
	end

	local function handleDismissed(...)
		local item = parseItem(...)
		if item.id ~= nil then
			removeItem(item.id)
		end
	end

	local signals = context.signals
	local shownConnection = connect(read(signals, "NotificationShown"), handleShown)
	if shownConnection ~= nil then
		table.insert(connections, shownConnection)
	end
	local dismissedConnection = connect(read(signals, "NotificationDismissed"), handleDismissed)
	if dismissedConnection ~= nil then
		table.insert(connections, dismissedConnection)
	end

	function self:Show(kind, title, message, duration)
		if destroyed then
			return nil
		end
		local notifications = context.notifications
		if type(notifications) == "table" and type(notifications.Show) == "function" then
			local ok, id = pcall(notifications.Show, notifications, kind, title, message, duration)
			if ok and id ~= nil then
				if self.items[id] == nil then
					render({ id = id, kind = kind, title = title, message = message, duration = duration })
				end
				return id
			end
		end
		self.nextId += 1
		local id = self.nextId
		render({ id = id, kind = kind, title = title, message = message, duration = duration })
		return id
	end

	function self:Dismiss(id)
		if destroyed then
			return false
		end
		local removed = removeItem(id)
		local notifications = context.notifications
		if id ~= nil and type(notifications) == "table" and type(notifications.Dismiss) == "function" then
			pcall(notifications.Dismiss, notifications, id)
		end
		return removed
	end

	function self:Clear()
		if destroyed then
			return
		end
		local ids = {}
		for id in pairs(self.items) do
			table.insert(ids, id)
		end
		local notifications = context.notifications
		for _, id in ipairs(ids) do
			removeItem(id)
			if type(notifications) == "table" and type(notifications.Dismiss) == "function" then
				pcall(notifications.Dismiss, notifications, id)
			end
		end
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
		for id in pairs(self.items) do
			removeItem(id)
		end
		if type(root) == "table" and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	function self:GetInstance()
		return root
	end

	local cleanup = context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "Toast", root)
	end
	return self
end

return Toast
