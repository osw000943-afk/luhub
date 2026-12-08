local Header = require(script.Parent.Header)
local Sidebar = require(script.Parent.Sidebar)

local Window = {}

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

local function getProp(instance, property)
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

local function enumValue(groupName, name)
	local ok, value = pcall(function()
		return Enum[groupName][name]
	end)
	return ok and value or nil
end

local function setAssetStatus(context, name, status, detail)
	local ui = context and context.ui
	if type(ui) ~= "table" then
		return
	end
	ui.assetStatus = ui.assetStatus or {}
	ui.assetStatus[name] = { status = status, detail = detail }
end

local function readPart(value, path, fallback)
	if value == nil then
		return fallback
	end
	local current = value
	for _, key in ipairs(path) do
		if type(current) ~= "table" and (type(current) ~= "userdata") then
			return fallback
		end
		local ok, nextValue = pcall(function()
			return current[key]
		end)
		if not ok or nextValue == nil then
			return fallback
		end
		current = nextValue
	end
	return type(current) == "number" and current or fallback
end

function Window.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.frames = {}
	self.connections = {}
	self.open = false
	self.minimized = false
	self.destroyed = false
	self.mounted = false
	self.contentFramesReady = false
	self.selectedTab = nil
	self.sidebarCollapsed = false
	self.drag = { active = false, candidate = false, pointer = nil, position = nil }
	self.width = 760
	self.height = 500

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

	local function connect(signal, callback)
		if signal == nil or type(signal.Connect) ~= "function" then
			return nil
		end
		local ok, connection = pcall(signal.Connect, signal, callback)
		if not ok or connection == nil then
			return nil
		end
		table.insert(self.connections, connection)
		local cleanup = context.cleanup
		if type(cleanup) == "table" and type(cleanup.TrackConnection) == "function" then
			pcall(cleanup.TrackConnection, cleanup, "UI", connection)
		end
		return connection
	end

	local function playAnimation(name, instance, ...)
		local animation = context.ui and context.ui.animation
		if type(animation) == "table" and type(animation[name]) == "function" then
			pcall(animation[name], animation, instance, ...)
		end
	end

	function self:UpdateLayout()
		if self.destroyed then
			return
		end
		local scale = 1
		local portrait = false
		local isMobile = false
		local mobile = context.ui and context.ui.mobile
		if type(mobile) == "table" then
			if type(mobile.GetScale) == "function" then
				local ok, value = pcall(mobile.GetScale, mobile)
				if ok then
					scale = tonumber(value) or 1
				end
			end
			if type(mobile.IsPortrait) == "function" then
				local ok, value = pcall(mobile.IsPortrait, mobile)
				portrait = ok and value == true
			end
			if type(mobile.IsMobile) == "function" then
				local ok, value = pcall(mobile.IsMobile, mobile)
				isMobile = ok and value == true
			end
		end
		scale = tonumber(scale) or 1
		if scale <= 0 then
			scale = 1
		end
		self.width = math.floor((portrait and 420 or (isMobile and 640 or 760)) * scale)
		self.height = math.floor((portrait and 600 or (isMobile and 420 or 500)) * scale)
		if type(mobile) == "table" then
			local viewportWidth = tonumber(mobile.width)
			local viewportHeight = tonumber(mobile.height)
			if viewportWidth and viewportWidth > 0 then
				local maxWidth = math.max(1, math.floor(viewportWidth - 24))
				self.width = math.min(math.max(self.width, math.min(340, maxWidth)), maxWidth)
			end
			if viewportHeight and viewportHeight > 0 then
				local maxHeight = math.max(1, math.floor(viewportHeight - 24))
				self.height = math.min(math.max(self.height, math.min(300, maxHeight)), maxHeight)
			end
		end
		local sidebarWidth = self.sidebarCollapsed and 0 or math.floor((portrait and 124 or (isMobile and 156 or 176)) * scale)
		local headerHeight = math.floor(56 * scale)
		local mainHeight = self.minimized and headerHeight or self.height

		setProp(self.mainFrame, "Size", udim2(0, self.width, 0, mainHeight))
		setProp(self.mainFrame, "Position", udim2(0.5, -self.width / 2, 0.5, -mainHeight / 2))
		if self.header then
			setProp(self.header:GetFrame(), "Size", udim2(1, 0, 0, headerHeight))
		end
		if self.sidebar then
			setProp(self.sidebar:GetFrame(), "Visible", not self.sidebarCollapsed and not self.minimized)
			setProp(self.sidebar:GetFrame(), "Size", udim2(0, sidebarWidth, 1, -headerHeight))
			setProp(self.sidebar:GetFrame(), "Position", udim2(0, 0, 0, headerHeight))
		end
		if self.header and type(self.header.GetSidebarButton) == "function" then
			setProp(self.header:GetSidebarButton(), "Visible", not portrait)
		end
		setProp(self.contentContainer, "Size", udim2(1, -sidebarWidth, 1, -headerHeight))
		setProp(self.contentContainer, "Position", udim2(0, sidebarWidth, 0, headerHeight))
		for _, frame in pairs(self.frames) do
			setProp(frame, "CanvasSize", udim2(0, 0, 1, 0))
			setProp(frame, "ScrollBarThickness", math.floor(6 * scale))
		end
	end

	function self:Mount(parent)
		if self.destroyed then
			return false, "window has been destroyed"
		end
		if parent == nil then
			local services = context.services
			local player = type(services) == "table" and services.LocalPlayer or nil
			if player ~= nil then
				local ok, playerGui = pcall(function()
					return player.PlayerGui
				end)
				if ok then
					parent = playerGui
				end
			end
		end
		if self.screenGui == nil then
			return false, "ScreenGui could not be created"
		end
		if parent == nil then
			return false, "PlayerGui parent is unavailable"
		end
		if self.mounted then
			if getProp(self.screenGui, "Parent") == parent then
				return true
			end
			return false, "ScreenGui is already mounted under a different parent"
		end
		local ok, err = pcall(function()
			self.screenGui.Parent = parent
		end)
		if not ok then
			return false, "could not mount ScreenGui: " .. tostring(err)
		end
		if getProp(self.screenGui, "Parent") ~= parent then
			return false, "ScreenGui parent assignment did not take effect"
		end
		self.mounted = true
		return true
	end

	function self:GetScreenGui()
		return self.screenGui
	end

	function self:GetHeaderFrame()
		return self.header and self.header:GetFrame() or nil
	end

	function self:SetStatus(value)
		if self.header and type(self.header.SetStatus) == "function" then
			return self.header:SetStatus(value)
		end
		return nil
	end

	function self:SetSidebarCollapsed(collapsed)
		if self.destroyed then
			return false
		end
		self.sidebarCollapsed = collapsed == true
		if self.header and type(self.header.SetSidebarCollapsed) == "function" then
			self.header:SetSidebarCollapsed(self.sidebarCollapsed)
		end
		self:UpdateLayout()
		return self.sidebarCollapsed
	end

	function self:ToggleSidebar()
		return self:SetSidebarCollapsed(not self.sidebarCollapsed)
	end

	function self:GetSidebarFrame()
		return self.sidebar and self.sidebar:GetFrame() or nil
	end

	function self:GetSidebar()
		return self.sidebar
	end

	function self:GetContentFrame(tabId)
		if self.destroyed then
			return nil
		end
		if type(tabId) ~= "string" or tabId == "" then
			return nil
		end
		if self.contentContainer == nil then
			return nil
		end
		local id = tabId
		local frame = self.frames[id]
		if not frame then
			frame = create("ScrollingFrame") or create("Frame")
			if frame == nil then
				return nil
			end
			track(frame)
			setProp(frame, "Name", "Content_" .. id)
			setProp(frame, "BackgroundTransparency", 1)
			setProp(frame, "Size", udim2(1, 0, 1, 0))
			setProp(frame, "Position", udim2(0, 0, 0, 0))
			setProp(frame, "CanvasSize", udim2(0, 0, 1, 0))
			setProp(frame, "ScrollBarThickness", 6)
			setProp(frame, "AutomaticCanvasSize", enumValue("AutomaticSize", "Y"))
			setProp(frame, "ScrollingDirection", enumValue("ScrollingDirection", "Y"))
			setProp(frame, "Visible", self.selectedTab == id)
			setProp(frame, "Parent", self.contentContainer)
			if getProp(frame, "Parent") ~= self.contentContainer then
				pcall(frame.Destroy, frame)
				return nil
			end
			self.frames[id] = frame
		end
		return frame
	end

	function self:GetContentFrames()
		return self.frames
	end

	function self:SelectContentFrame(tabId)
		if self.destroyed then
			return false
		end
		if type(tabId) ~= "string" or tabId == "" then
			return false
		end
		local frame = self.frames[tabId] or self:GetContentFrame(tabId)
		if frame == nil then
			return false
		end
		self.selectedTab = tabId
		for id, contentFrame in pairs(self.frames) do
			setProp(contentFrame, "Visible", id == tabId)
		end
		return true
	end

	function self:PrepareContentFrames(tabIds)
		if self.destroyed then
			return false, "window has been destroyed"
		end
		if type(tabIds) ~= "table" or #tabIds == 0 then
			return false, "tab ids are required to prepare content frames"
		end
		for _, tabId in ipairs(tabIds) do
			local frame = self:GetContentFrame(tabId)
			if frame == nil then
				return false, string.format("could not create content frame for tab %s", tostring(tabId))
			end
		end
		self.contentFramesReady = true
		return true
	end

	function self:IsReady()
		return not self.destroyed
			and self.mounted
			and self.contentFramesReady
			and self.screenGui ~= nil
			and self.mainFrame ~= nil
			and self.contentContainer ~= nil
	end

	function self:SetTitle(value)
		if self.header then
			self.header:SetTitle(value)
		end
		return self
	end

	function self:SetVersion(value)
		if self.header then
			self.header:SetVersion(value)
		end
		return self
	end

	function self:Open()
		if self.destroyed then
			return false
		end
		self.minimized = false
		self.open = true
		setProp(self.screenGui, "Enabled", true)
		setProp(self.mainFrame, "Visible", true)
		setProp(self.restoreButton, "Visible", false)
		setProp(self.contentContainer, "Visible", true)
		if self.sidebar then
			setProp(self.sidebar:GetFrame(), "Visible", true)
		end
		playAnimation("FadeIn", self.mainFrame, 0.2)
		return true
	end

	function self:Close()
		if self.destroyed then
			return false
		end
		self.open = false
		self.minimized = false
		setProp(self.screenGui, "Enabled", true)
		setProp(self.mainFrame, "Visible", false)
		setProp(self.restoreButton, "Text", "Open Luhub")
		setProp(self.restoreButton, "Visible", self.restoreButton ~= nil)
		playAnimation("FadeOut", self.mainFrame, 0.2)
		return true
	end

	function self:Minimize(state)
		if self.destroyed then
			return self.minimized
		end
		if type(state) == "boolean" then
			self.minimized = state
		else
			self.minimized = not self.minimized
		end
		if self.minimized then
			if self.restoreButton ~= nil then
				setProp(self.mainFrame, "Visible", false)
				setProp(self.restoreButton, "Text", "Luhub")
				setProp(self.restoreButton, "Visible", true)
			else
				setProp(self.contentContainer, "Visible", false)
				if self.sidebar then
					setProp(self.sidebar:GetFrame(), "Visible", false)
				end
			end
		else
			setProp(self.mainFrame, "Visible", true)
			setProp(self.restoreButton, "Visible", false)
			setProp(self.contentContainer, "Visible", true)
			if self.sidebar then
				setProp(self.sidebar:GetFrame(), "Visible", true)
			end
			setProp(self.screenGui, "Enabled", true)
			setProp(self.restoreButton, "Text", "Luhub")
			self.open = true
		end
		self:UpdateLayout()
		playAnimation(self.minimized and "FadeOut" or "FadeIn", self.mainFrame, 0.15)
		return self.minimized
	end

	function self:IsOpen()
		return self.open
	end

	function self:IsMinimized()
		return self.minimized
	end

	function self:Destroy()
		if self.destroyed then
			return
		end
		self.destroyed = true
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect)
			end
		end
		self.connections = {}
		if self.header then
			self.header:Destroy()
		end
		if self.sidebar then
			self.sidebar:Destroy()
		end
		if self.screenGui then
			pcall(function()
				self.screenGui:Destroy()
			end)
		end
		table.clear(self.frames)
		self.mounted = false
		self.contentFramesReady = false
		self.context = nil
	end

	self.screenGui = track(create("ScreenGui"))
	if self.screenGui then
		setProp(self.screenGui, "Name", "Luhub")
		setProp(self.screenGui, "ResetOnSpawn", false)
		setProp(self.screenGui, "IgnoreGuiInset", true)
		setProp(self.screenGui, "DisplayOrder", 10)
		local zIndexBehavior = enumValue("ZIndexBehavior", "Sibling")
		if zIndexBehavior ~= nil then
			setProp(self.screenGui, "ZIndexBehavior", zIndexBehavior)
		end
	end
	self.restoreButton = track(create("TextButton"))
	if self.restoreButton then
		setProp(self.restoreButton, "Name", "RestoreLuhub")
		setProp(self.restoreButton, "Text", "Luhub")
		setProp(self.restoreButton, "Size", udim2(0, 88, 0, 38))
		setProp(self.restoreButton, "Position", udim2(1, -104, 1, -56))
		setProp(self.restoreButton, "BackgroundColor3", themeColor(context, "Surface", rgb(0.1, 0.07, 0.16)))
		setProp(self.restoreButton, "TextColor3", themeColor(context, "Text", rgb(0.95, 0.94, 0.98)))
		setProp(self.restoreButton, "BorderSizePixel", 0)
		setProp(self.restoreButton, "AutoButtonColor", true)
		setProp(self.restoreButton, "Visible", false)
		setProp(self.restoreButton, "ZIndex", 20)
		setProp(self.restoreButton, "Parent", self.screenGui)
		local restoreCorner = track(create("UICorner"))
		if restoreCorner then
			setProp(restoreCorner, "CornerRadius", udim(0, 12))
			setProp(restoreCorner, "Parent", self.restoreButton)
		end
		connect(self.restoreButton.Activated, function()
			self:Minimize(false)
		end)
	end

	self.mainFrame = track(create("Frame"))
	if self.mainFrame then
		setProp(self.mainFrame, "Name", "MainWindow")
		setProp(self.mainFrame, "BackgroundColor3", themeColor(context, "Surface", rgb(0.1, 0.07, 0.16)))
		setProp(self.mainFrame, "BackgroundTransparency", 0)
		setProp(self.mainFrame, "Parent", self.screenGui)
		setProp(self.mainFrame, "ZIndex", 1)
		local corner = track(create("UICorner"))
		if corner then
			setProp(corner, "CornerRadius", udim(0, 16))
			corner.Parent = self.mainFrame
		end
	end

	local assets = configGet(context, "assets", {})
	if type(assets) ~= "table" then
		assets = {}
	end
	local assetManager = context.ui and context.ui.assetManager
	local useBackground = assets.useBackgroundImage ~= false
	local backgroundId
	if useBackground and type(assetManager) == "table" and type(assetManager.GetImage) == "function" then
		backgroundId = assetManager:GetImage("background")
	elseif useBackground and type(assets.background) == "string" and string.match(assets.background, "^rbxassetid://%d+$") then
		backgroundId = assets.background
	end
	self.backgroundImage = track(create("ImageLabel"))
	if self.backgroundImage then
		setProp(self.backgroundImage, "Name", "Background")
		setProp(self.backgroundImage, "Size", udim2(1, 0, 1, 0))
		setProp(self.backgroundImage, "Position", udim2(0, 0, 0, 0))
		setProp(self.backgroundImage, "BackgroundTransparency", 1)
		setProp(self.backgroundImage, "ImageTransparency", 0)
		setProp(self.backgroundImage, "Parent", self.mainFrame)
		setProp(self.backgroundImage, "ZIndex", 1)
		if useBackground and type(backgroundId) == "string" and backgroundId ~= "" then
			setAssetStatus(context, "background", "loading")
			setProp(self.backgroundImage, "Image", backgroundId)
			setProp(self.backgroundImage, "ScaleType", enumValue("ScaleType", "Crop"))
			local loadedSignal = getProp(self.backgroundImage, "ImageLoaded")
			if loadedSignal and type(loadedSignal.Connect) == "function" then
				connect(loadedSignal, function()
					if type(assetManager) == "table" and type(assetManager.SetDisplayStatus) == "function" then
						assetManager:SetDisplayStatus("background", "loaded")
					else
						setAssetStatus(context, "background", "loaded")
					end
				end)
			end
			local failedSignal = getProp(self.backgroundImage, "ImageFailed")
			if failedSignal and type(failedSignal.Connect) == "function" then
				connect(failedSignal, function(message)
					setProp(self.backgroundImage, "Image", "")
					setProp(self.backgroundImage, "ImageTransparency", 1)
					setProp(self.backgroundImage, "BackgroundColor3", themeColor(context, "Background", rgb(0.04, 0.03, 0.06)))
					setProp(self.backgroundImage, "BackgroundTransparency", 0)
					if type(assetManager) == "table" and type(assetManager.SetDisplayStatus) == "function" then
						assetManager:SetDisplayStatus("background", "failed", tostring(message or "Roblox could not load the configured image"))
					else
						setAssetStatus(context, "background", "failed", tostring(message or "Roblox could not load the configured image"))
					end
					local logger = context.logger
					if type(logger) == "table" and type(logger.Warn) == "function" then
						logger:Warn("background asset failed to load; using themed fallback", { asset = "background", detail = tostring(message) })
					end
				end)
			end
		else
			setProp(self.backgroundImage, "Image", "")
			setProp(self.backgroundImage, "ImageTransparency", 1)
			setProp(self.backgroundImage, "BackgroundColor3", themeColor(context, "Background", rgb(0.04, 0.03, 0.06)))
			setProp(self.backgroundImage, "BackgroundTransparency", 0)
			if useBackground and type(assetManager) == "table" and type(assetManager.GetStatus) == "function" then
				local status = assetManager:GetStatus("background")
				setAssetStatus(context, "background", status.status, status.detail)
			else
				setAssetStatus(context, "background", useBackground and "unconfigured" or "disabled")
			end
		end
	elseif useBackground and type(backgroundId) == "string" and backgroundId ~= "" then
		setAssetStatus(context, "background", "fallback", "ImageLabel could not be created")
	else
		setAssetStatus(context, "background", useBackground and "unconfigured" or "disabled")
	end

	local overlay = tonumber(configGet(context, "assets.backgroundOverlay", 0.55)) or 0.55
	overlay = math.max(0, math.min(0.95, overlay))
	self.overlayFrame = track(create("Frame"))
	if self.overlayFrame then
		setProp(self.overlayFrame, "Name", "Overlay")
		setProp(self.overlayFrame, "Size", udim2(1, 0, 1, 0))
		setProp(self.overlayFrame, "Position", udim2(0, 0, 0, 0))
		setProp(self.overlayFrame, "BackgroundColor3", themeColor(context, "Background", rgb(0.04, 0.03, 0.06)))
		setProp(self.overlayFrame, "BackgroundTransparency", 1 - overlay)
		setProp(self.overlayFrame, "Parent", self.mainFrame)
		setProp(self.overlayFrame, "ZIndex", 2)
	end

	self.contentContainer = track(create("Frame"))
	if self.contentContainer then
		setProp(self.contentContainer, "Name", "Content")
		setProp(self.contentContainer, "BackgroundTransparency", 1)
		setProp(self.contentContainer, "Parent", self.mainFrame)
		setProp(self.contentContainer, "ZIndex", 3)
	end

	self.header = Header.new(self, context)
	if self.header then
		setProp(self.header:GetFrame(), "Parent", self.mainFrame)
		setProp(self.header:GetFrame(), "ZIndex", 4)
		self.header:OnMinimize(function()
			self:Minimize()
		end)
		self.header:OnSidebarToggle(function()
			self:ToggleSidebar()
		end)
		self.header:OnClose(function()
			self:Close()
			local notifications = context.notifications
			if type(notifications) == "table" and type(notifications.Info) == "function" then
				pcall(notifications.Info, notifications, "Luhub hidden", "The interface is hidden.")
			end
			local candidates = {
				context.onClose,
				context.ui and context.ui.onClose,
				context.options and context.options.onClose,
			}
			for _, callback in ipairs(candidates) do
				if type(callback) == "function" then
					pcall(callback, self)
				end
			end
		end)
	end

	self.sidebar = Sidebar.new(self, context)
	if self.sidebar then
		setProp(self.sidebar:GetFrame(), "Parent", self.mainFrame)
	end

	self:UpdateLayout()

	local services = context.services
	local userInput = type(services) == "table" and services.UserInputService or nil
	local headerFrame = self:GetHeaderFrame()
	local headerHasInput = false
	if headerFrame ~= nil then
		local signal = headerFrame.InputBegan
		if signal ~= nil and type(signal.Connect) == "function" then
			connect(signal, function()
				self.drag.candidate = true
			end)
			headerHasInput = true
		end
	end

	local function pointerPosition(input)
		local ok, position = pcall(function()
			return input.Position
		end)
		if ok and position ~= nil and type(position.X) == "number" and type(position.Y) == "number" then
			return { X = position.X, Y = position.Y }
		end
		return nil
	end

	if userInput ~= nil then
		connect(userInput.InputBegan, function(input)
			if self.drag.active or self.destroyed then
				return
			end
			if headerHasInput and not self.drag.candidate then
				return
			end
			local pointer = pointerPosition(input)
			if pointer == nil then
				return
			end
			self.drag.active = true
			self.drag.candidate = false
			self.drag.pointer = pointer
			self.drag.position = getProp(self.mainFrame, "Position")
		end)
		connect(userInput.InputChanged, function(input)
			if not self.drag.active or self.destroyed then
				return
			end
			local pointer = pointerPosition(input)
			if pointer == nil or self.drag.pointer == nil then
				return
			end
			local base = self.drag.position
			local xScale = readPart(base, { "X", "Scale" }, 0)
			local yScale = readPart(base, { "Y", "Scale" }, 0)
			local xOffset = readPart(base, { "X", "Offset" }, 0) + (pointer.X - self.drag.pointer.X)
			local yOffset = readPart(base, { "Y", "Offset" }, 0) + (pointer.Y - self.drag.pointer.Y)
			setProp(self.mainFrame, "Position", udim2(xScale, xOffset, yScale, yOffset))
		end)
		connect(userInput.InputEnded, function()
			self.drag.active = false
			self.drag.candidate = false
			self.drag.pointer = nil
		end)
	end

	local mobile = context.ui and context.ui.mobile
	if type(mobile) == "table" and type(mobile.Subscribe) == "function" then
		local ok, connection = pcall(mobile.Subscribe, mobile, function()
			self:UpdateLayout()
		end)
		if ok and connection ~= nil and type(connection.Disconnect) == "function" then
			table.insert(self.connections, connection)
		end
	end

	return self
end

return Window
