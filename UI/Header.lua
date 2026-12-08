local Header = {}

local function configGet(context, path, fallback)
	local config = context and context.config
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return fallback
	end
	local ok, value = pcall(config.Get, config, path)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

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

local function connectButton(button, callback)
	local connections = {}
	for _, name in ipairs({ "MouseButton1Click", "MouseButton1Down", "Activated" }) do
		local signal = button and button[name]
		if signal ~= nil and type(signal.Connect) == "function" then
			local ok, connection = pcall(signal.Connect, signal, function()
				pcall(callback)
			end)
			if ok and connection ~= nil then
				table.insert(connections, connection)
			end
			break
		end
	end
	return connections
end

local function setAssetStatus(context, name, status, detail)
	local ui = context and context.ui
	if type(ui) ~= "table" then
		return
	end
	ui.assetStatus = ui.assetStatus or {}
	ui.assetStatus[name] = { status = status, detail = detail }
end

function Header.new(window, context)
	context = context or {}
	local self = {}
	self.window = window
	self.context = context
	self.minimizeCallbacks = {}
	self.closeCallbacks = {}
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

	local surface = themeColor(context, "Surface", rgb(0.1, 0.07, 0.16))
	local text = themeColor(context, "Text", rgb(0.95, 0.94, 0.98))
	local secondary = themeColor(context, "SecondaryText", rgb(0.59, 0.56, 0.67))
	local accent = themeColor(context, "Accent", rgb(0.55, 0.31, 0.9))

	self.frame = track(create("Frame"))
	if self.frame then
		setProp(self.frame, "Name", "Header")
		setProp(self.frame, "Size", udim2(1, 0, 0, 56))
		setProp(self.frame, "BackgroundColor3", surface)
		setProp(self.frame, "BackgroundTransparency", 0)
		local corner = track(create("UICorner"))
		if corner then
			setProp(corner, "CornerRadius", udim(0, 10))
			corner.Parent = self.frame
		end
	end

	local assets = configGet(context, "assets", {})
	if type(assets) ~= "table" then
		assets = {}
	end
	local menu = assets.menu
	local useMenuImage = assets.useMenuImage ~= false
	if type(menu) == "string" and menu ~= "" and useMenuImage then
		self.logo = track(create("ImageLabel"))
		if self.logo then
			setProp(self.logo, "Name", "Logo")
			setProp(self.logo, "Image", menu)
			setProp(self.logo, "Size", udim2(0, 36, 0, 36))
			setProp(self.logo, "Position", udim2(0, 12, 0.5, -18))
			setProp(self.logo, "BackgroundTransparency", 1)
			setProp(self.logo, "Parent", self.frame)
			self.logoFallback = track(create("TextLabel"))
			if self.logoFallback then
				setProp(self.logoFallback, "Name", "LogoFallback")
				setProp(self.logoFallback, "Text", "LUHUB")
				setProp(self.logoFallback, "Size", udim2(0, 92, 0, 36))
				setProp(self.logoFallback, "Position", udim2(0, 12, 0.5, -18))
				setProp(self.logoFallback, "BackgroundTransparency", 1)
				setProp(self.logoFallback, "Font", font("GothamBold"))
				setProp(self.logoFallback, "TextColor3", accent)
				setProp(self.logoFallback, "Visible", false)
				setProp(self.logoFallback, "Parent", self.frame)
			end
			local loadedSignal = self.logo.ImageLoaded
			if loadedSignal and type(loadedSignal.Connect) == "function" then
				local ok, connection = pcall(loadedSignal.Connect, loadedSignal, function()
					setAssetStatus(context, "menu", "loaded")
				end)
				if ok and connection then
					table.insert(self.connections, connection)
				end
			end
			local failedSignal = self.logo.ImageFailed
			if failedSignal and type(failedSignal.Connect) == "function" then
				local ok, connection = pcall(failedSignal.Connect, failedSignal, function(message)
					setProp(self.logo, "Visible", false)
					setProp(self.logoFallback, "Visible", self.logoFallback ~= nil)
					setAssetStatus(context, "menu", "failed", tostring(message or "Roblox could not load the configured image"))
					local logger = context.logger
					if type(logger) == "table" and type(logger.Warn) == "function" then
						logger:Warn("menu asset failed to load; using text fallback", { asset = "menu", detail = tostring(message) })
					end
				end)
				if ok and connection then
					table.insert(self.connections, connection)
				end
			end
			setAssetStatus(context, "menu", "loading")
		end
	else
		self.logo = track(create("TextLabel"))
		if self.logo then
			setProp(self.logo, "Name", "Logo")
			setProp(self.logo, "Text", "LUHUB")
			setProp(self.logo, "Size", udim2(0, 92, 0, 36))
			setProp(self.logo, "Position", udim2(0, 12, 0.5, -18))
			setProp(self.logo, "BackgroundTransparency", 1)
			setProp(self.logo, "Font", font("GothamBold"))
			setProp(self.logo, "TextColor3", accent)
			local okAlignment, leftAlignment = pcall(function()
				return Enum.TextXAlignment.Left
			end)
			if okAlignment then
				setProp(self.logo, "TextXAlignment", leftAlignment)
			end
			setProp(self.logo, "Parent", self.frame)
		end
		setAssetStatus(context, "menu", type(menu) == "string" and menu ~= "" and not useMenuImage and "disabled" or "unconfigured")
	end

	self.titleLabel = track(create("TextLabel"))
	if self.titleLabel then
		self.title = tostring(configGet(context, "app.name", "Luhub"))
		setProp(self.titleLabel, "Name", "Title")
		setProp(self.titleLabel, "Text", self.title)
		setProp(self.titleLabel, "Size", udim2(1, -260, 0, 26))
		setProp(self.titleLabel, "Position", udim2(0, 116, 0, 10))
		setProp(self.titleLabel, "BackgroundTransparency", 1)
		setProp(self.titleLabel, "Font", font("GothamBold"))
		setProp(self.titleLabel, "TextColor3", text)
		local okTitleAlignment, titleAlignment = pcall(function()
			return Enum.TextXAlignment.Left
		end)
		if okTitleAlignment then
			setProp(self.titleLabel, "TextXAlignment", titleAlignment)
		end
		setProp(self.titleLabel, "Parent", self.frame)
	end

	self.versionLabel = track(create("TextLabel"))
	if self.versionLabel then
		self.version = tostring(configGet(context, "app.version", context.version or "6.0.1"))
		setProp(self.versionLabel, "Name", "Version")
		setProp(self.versionLabel, "Text", "v" .. self.version)
		setProp(self.versionLabel, "Size", udim2(0, 70, 0, 20))
		setProp(self.versionLabel, "Position", udim2(0, 116, 0, 30))
		setProp(self.versionLabel, "BackgroundTransparency", 1)
		setProp(self.versionLabel, "Font", font("Gotham"))
		setProp(self.versionLabel, "TextColor3", secondary)
		local okVersionAlignment, versionAlignment = pcall(function()
			return Enum.TextXAlignment.Left
		end)
		if okVersionAlignment then
			setProp(self.versionLabel, "TextXAlignment", versionAlignment)
		end
		setProp(self.versionLabel, "Parent", self.frame)
	end

	self.minimizeButton = track(create("TextButton"))
	if self.minimizeButton then
		setProp(self.minimizeButton, "Name", "Minimize")
		setProp(self.minimizeButton, "Text", "-")
		setProp(self.minimizeButton, "Size", udim2(0, 34, 0, 30))
		setProp(self.minimizeButton, "Position", udim2(1, -82, 0.5, -15))
		setProp(self.minimizeButton, "BackgroundColor3", themeColor(context, "SecondarySurface", rgb(0.15, 0.11, 0.22)))
		setProp(self.minimizeButton, "TextColor3", text)
		setProp(self.minimizeButton, "BorderSizePixel", 0)
		setProp(self.minimizeButton, "Parent", self.frame)
		for _, connection in ipairs(connectButton(self.minimizeButton, function()
			for _, callback in ipairs(table.move(self.minimizeCallbacks, 1, #self.minimizeCallbacks, 1, {})) do
				pcall(callback)
			end
		end)) do
			table.insert(self.connections, connection)
		end
	end

	self.closeButton = track(create("TextButton"))
	if self.closeButton then
		setProp(self.closeButton, "Name", "Close")
		setProp(self.closeButton, "Text", "x")
		setProp(self.closeButton, "Size", udim2(0, 34, 0, 30))
		setProp(self.closeButton, "Position", udim2(1, -42, 0.5, -15))
		setProp(self.closeButton, "BackgroundColor3", themeColor(context, "SecondarySurface", rgb(0.15, 0.11, 0.22)))
		setProp(self.closeButton, "TextColor3", text)
		setProp(self.closeButton, "BorderSizePixel", 0)
		setProp(self.closeButton, "Parent", self.frame)
		for _, connection in ipairs(connectButton(self.closeButton, function()
			for _, callback in ipairs(table.move(self.closeCallbacks, 1, #self.closeCallbacks, 1, {})) do
				pcall(callback)
			end
		end)) do
			table.insert(self.connections, connection)
		end
	end

	function self:GetFrame()
		return self.frame
	end

	function self:SetTitle(value)
		self.title = tostring(value)
		if self.titleLabel then
			setProp(self.titleLabel, "Text", self.title)
		end
		return self.title
	end

	function self:SetVersion(value)
		self.version = tostring(value)
		if self.versionLabel then
			setProp(self.versionLabel, "Text", "v" .. self.version)
		end
		return self.version
	end

	function self:OnMinimize(callback)
		if type(callback) == "function" then
			table.insert(self.minimizeCallbacks, callback)
		end
		return self
	end

	function self:OnClose(callback)
		if type(callback) == "function" then
			table.insert(self.closeCallbacks, callback)
		end
		return self
	end

	function self:Destroy()
		self.destroyed = true
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect)
			end
		end
		self.connections = {}
		self.minimizeCallbacks = {}
		self.closeCallbacks = {}
		self.context = nil
		self.window = nil
	end

	return self
end

return Header
