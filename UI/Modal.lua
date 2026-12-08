local Modal = {}
Modal.__index = Modal

local okTheme, Theme = pcall(require, script.Parent.ThemeManager)
if not okTheme then
	Theme = nil
end

local FALLBACK_COLORS = {
	Background = { 18, 18, 28 },
	Surface = { 30, 30, 46 },
	SecondarySurface = { 44, 44, 66 },
	Accent = { 138, 92, 245 },
	Text = { 240, 240, 255 },
	SecondaryText = { 158, 158, 186 },
	Error = { 234, 84, 102 },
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

local function animate(context, method, instance, duration)
	local animation = context and context.ui and context.ui.animation
	if instance == nil or type(animation) ~= "table" or type(animation[method]) ~= "function" then
		return
	end
	pcall(animation[method], animation, instance, duration)
end

function Modal.new(parent, opts)
	opts = opts or {}
	local context = opts.context
	local theme = resolveTheme(context, opts)
	local root = create("Frame")
	assign(root, "Name", opts.name or "Modal")
	assign(root, "Size", opts.size or UDim2.new(1, 0, 1, 0))
	assign(root, "Position", UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Background"), opts.overlayTransparency or 0.55)
	assign(root, "Visible", false)
	assign(root, "ZIndex", 20)
	assign(root, "Parent", parent)

	local dialog = create("Frame")
	assign(dialog, "Name", "Dialog")
	assign(dialog, "Size", opts.dialogSize or UDim2.new(0, opts.width or 420, 0, opts.height or 240))
	assign(dialog, "Position", UDim2.new(0.5, 0, 0.5, 0))
	assign(dialog, "AnchorPoint", Vector2.new(0.5, 0.5))
	paint(dialog, theme:Get("Surface"), 0.02)
	assign(dialog, "ZIndex", 21)
	assign(dialog, "Parent", root)

	local title = create("TextLabel")
	assign(title, "Name", "Title")
	assign(title, "Size", UDim2.new(1, -48, 0, 34))
	assign(title, "Position", UDim2.new(0, 24, 0, 20))
	assign(title, "TextColor3", theme:Get("Text"))
	assign(title, "TextSize", opts.titleSize or 18)
	assign(title, "Text", opts.title or "")
	paint(title, theme:Get("Background"), 1)
	assign(title, "Parent", dialog)

	local message = create("TextLabel")
	assign(message, "Name", "Message")
	assign(message, "Size", UDim2.new(1, -48, 1, -130))
	assign(message, "Position", UDim2.new(0, 24, 0, 62))
	assign(message, "TextColor3", theme:Get("SecondaryText"))
	assign(message, "TextSize", opts.textSize or 14)
	assign(message, "Text", opts.message or "")
	paint(message, theme:Get("Background"), 1)
	assign(message, "Parent", dialog)

	local cancelButton = create("TextButton")
	assign(cancelButton, "Name", "Cancel")
	assign(cancelButton, "Size", UDim2.new(0, opts.buttonWidth or 140, 0, opts.buttonHeight or 38))
	assign(cancelButton, "Position", UDim2.new(1, -(opts.buttonWidth or 140) * 2 - 36, 1, -54))
	assign(cancelButton, "Text", opts.cancelText or "Cancel")
	assign(cancelButton, "TextColor3", theme:Get("Text"))
	assign(cancelButton, "TextSize", 14)
	paint(cancelButton, theme:Get("SecondarySurface"), 0.05)
	assign(cancelButton, "Parent", dialog)

	local confirmButton = create("TextButton")
	assign(confirmButton, "Name", "Confirm")
	assign(confirmButton, "Size", UDim2.new(0, opts.buttonWidth or 140, 0, opts.buttonHeight or 38))
	assign(confirmButton, "Position", UDim2.new(1, -(opts.buttonWidth or 140) - 24, 1, -54))
	assign(confirmButton, "Text", opts.confirmText or "Confirm")
	assign(confirmButton, "TextColor3", theme:Get("Text"))
	assign(confirmButton, "TextSize", 14)
	paint(confirmButton, opts.destructive and theme:Get("Error") or theme:Get("Accent"), 0.05)
	assign(confirmButton, "Parent", dialog)

	local object = setmetatable({}, Modal)
	object.visible = false
	object.destructive = opts.destructive == true
	object.instance = root
	object.onConfirm = type(opts.onConfirm) == "function" and opts.onConfirm or nil
	object.onCancel = type(opts.onCancel) == "function" and opts.onCancel or nil
	local connections = {}
	local destroyed = false

	function object:Show()
		if destroyed then
			return
		end
		object.visible = true
		assign(root, "Visible", true)
		animate(context, "FadeIn", dialog, opts.animationDuration or 0.15)
	end

	function object:Hide()
		if destroyed then
			return
		end
		object.visible = false
		assign(root, "Visible", false)
		animate(context, "FadeOut", dialog, opts.animationDuration or 0.15)
	end

	function object:IsVisible()
		return object.visible
	end

	function object:SetCallback(fn, cancelFn)
		object.onConfirm = type(fn) == "function" and fn or nil
		if type(cancelFn) == "function" then
			object.onCancel = cancelFn
		end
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

	local confirmClick = connect(read(confirmButton, "MouseButton1Click"), function()
		if destroyed then
			return
		end
		local callback = object.onConfirm
		object:Hide()
		if type(callback) == "function" then
			callback()
		end
	end)
	if confirmClick ~= nil then
		table.insert(connections, confirmClick)
	end

	local cancelClick = connect(read(cancelButton, "MouseButton1Click"), function()
		if destroyed then
			return
		end
		local callback = object.onCancel
		object:Hide()
		if type(callback) == "function" then
			callback()
		end
	end)
	if cancelClick ~= nil then
		table.insert(connections, cancelClick)
	end

	local cleanup = context and context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "Modal", root)
	end
	return object
end

return Modal
