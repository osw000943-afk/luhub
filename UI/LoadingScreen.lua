local LoadingScreen = {}
LoadingScreen.__index = LoadingScreen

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

local function animate(context, method, instance, duration)
	local animation = context and context.ui and context.ui.animation
	if instance == nil or type(animation) ~= "table" or type(animation[method]) ~= "function" then
		return
	end
	pcall(animation[method], animation, instance, duration)
end

function LoadingScreen.new(context, parent)
	context = context or {}
	local opts = context.ui and context.ui.loadingOptions or {}
	local theme = resolveTheme(context, opts)
	local root = create("Frame")
	assign(root, "Name", "LoadingScreen")
	assign(root, "Size", UDim2.new(1, 0, 1, 0))
	assign(root, "Position", UDim2.new(0, 0, 0, 0))
	paint(root, theme:Get("Background"), 0.02)
	assign(root, "ZIndex", 30)
	assign(root, "Visible", opts.visible ~= false)
	assign(root, "Parent", parent)

	local panel = create("Frame")
	assign(panel, "Name", "Panel")
	assign(panel, "Size", opts.panelSize or UDim2.new(0, opts.width or 460, 0, opts.height or 200))
	assign(panel, "Position", UDim2.new(0.5, 0, 0.5, 0))
	assign(panel, "AnchorPoint", Vector2.new(0.5, 0.5))
	paint(panel, theme:Get("Surface"), 0.02)
	assign(panel, "Parent", root)

	local title = create("TextLabel")
	assign(title, "Name", "Title")
	assign(title, "Size", UDim2.new(1, -40, 0, 32))
	assign(title, "Position", UDim2.new(0, 20, 0, 20))
	assign(title, "TextColor3", theme:Get("Text"))
	assign(title, "TextSize", 20)
	assign(title, "Text", opts.title or "Loading")
	paint(title, theme:Get("Background"), 1)
	assign(title, "Parent", panel)

	local message = create("TextLabel")
	assign(message, "Name", "Message")
	assign(message, "Size", UDim2.new(1, -40, 0, 30))
	assign(message, "Position", UDim2.new(0, 20, 0, 58))
	assign(message, "TextColor3", theme:Get("SecondaryText"))
	assign(message, "TextSize", 14)
	assign(message, "Text", opts.message or "")
	paint(message, theme:Get("Background"), 1)
	assign(message, "Parent", panel)

	local percent = create("TextLabel")
	assign(percent, "Name", "Percent")
	assign(percent, "Size", UDim2.new(0, 60, 0, 24))
	assign(percent, "Position", UDim2.new(1, -76, 0, 96))
	assign(percent, "TextColor3", theme:Get("SecondaryText"))
	assign(percent, "TextSize", 13)
	paint(percent, theme:Get("Background"), 1)
	assign(percent, "Parent", panel)

	local barBackground = create("Frame")
	assign(barBackground, "Name", "BarBackground")
	assign(barBackground, "Size", UDim2.new(1, -40, 0, 12))
	assign(barBackground, "Position", UDim2.new(0, 20, 0, 100))
	paint(barBackground, theme:Get("SecondarySurface"), 0.1)
	assign(barBackground, "Parent", panel)

	local fill = create("Frame")
	assign(fill, "Name", "Fill")
	assign(fill, "Size", UDim2.new(0, 0, 1, 0))
	assign(fill, "Position", UDim2.new(0, 0, 0, 0))
	paint(fill, theme:Get("Accent"), 0)
	assign(fill, "Parent", barBackground)

	local self = setmetatable({}, LoadingScreen)
	self.context = context
	self.instance = root
	self.progress = 0
	self.message = opts.message or ""
	self.visible = opts.visible ~= false
	local destroyed = false

	function self:SetProgress(value)
		if destroyed then
			return
		end
		local number = type(value) == "number" and value or 0
		if number < 0 then
			number = 0
		elseif number > 1 then
			number = 1
		end
		self.progress = number
		assign(fill, "Size", UDim2.new(number, 0, 1, 0))
		assign(percent, "Text", math.floor(number * 100) .. "%")
	end

	function self:SetMessage(text)
		if destroyed then
			return
		end
		self.message = text == nil and "" or tostring(text)
		assign(message, "Text", self.message)
	end

	function self:Hide()
		if destroyed then
			return
		end
		self.visible = false
		assign(root, "Visible", false)
		animate(context, "FadeOut", panel, opts.animationDuration or 0.2)
	end

	function self:Show()
		if destroyed then
			return
		end
		self.visible = true
		assign(root, "Visible", true)
		animate(context, "FadeIn", panel, opts.animationDuration or 0.2)
	end

	function self:IsVisible()
		return self.visible
	end

	function self:Destroy()
		if destroyed then
			return
		end
		destroyed = true
		if type(root) == "table" and type(root.Destroy) == "function" then
			pcall(root.Destroy, root)
		end
	end

	function self:GetInstance()
		return root
	end

	self:SetProgress(opts.progress or 0)
	self:SetMessage(self.message)
	local cleanup = context.cleanup
	if root ~= nil and type(cleanup) == "table" and type(cleanup.TrackInstance) == "function" then
		pcall(cleanup.TrackInstance, cleanup, "LoadingScreen", root)
	end
	return self
end

return LoadingScreen
