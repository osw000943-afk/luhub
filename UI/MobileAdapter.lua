local MobileAdapter = {}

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

local function readSize(source, names)
	if source == nil then
		return nil
	end
	for _, name in ipairs(names) do
		local ok, value = pcall(function()
			return source[name]
		end)
		if ok and value ~= nil then
			local okX, x = pcall(function()
				return value.X
			end)
			local okY, y = pcall(function()
				return value.Y
			end)
			if okX and okY and type(x) == "number" and type(y) == "number" then
				return { X = x, Y = y }
			end
		end
	end
	return nil
end

local function readViewport(context)
	local services = context and context.services
	if type(services) ~= "table" then
		return nil
	end
	local workspaceService = services.workspace
	if workspaceService ~= nil then
		local ok, camera = pcall(function()
			return workspaceService.CurrentCamera
		end)
		if ok and camera ~= nil then
			local size = readSize(camera, { "ViewportSize" })
			if size then
				return size, camera
			end
		end
	end
	return nil, nil
end

local function touchEnabled(context)
	local services = context and context.services
	if type(services) ~= "table" or services.UserInputService == nil then
		return false
	end
	local ok, value = pcall(function()
		return services.UserInputService.TouchEnabled
	end)
	return ok and value == true
end

local function clampScale(value)
	return math.max(0.6, math.min(1.8, value))
end

function MobileAdapter.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.listeners = {}
	self.layout = "desktop"
	self.mobile = false
	self.portrait = false
	self.width = 0
	self.height = 0
	self.scale = tonumber(configGet(context, "ui.scale", 1)) or 1
	self.connection = nil
	self.workspaceConnection = nil
	self.destroyed = false

	function self:Update()
		if self.destroyed then
			return self.layout
		end
		local size, camera = readViewport(context)
		local width = size and size.X or 0
		local height = size and size.Y or 0
		local touch = touchEnabled(context)
		local mobile = touch or (size ~= nil and (width < 800 or height < 600))
		local portrait = size ~= nil and height > width
		local layout = not mobile and "desktop" or (portrait and "portrait" or "landscape")
		local base = tonumber(configGet(context, "ui.scale", 1)) or 1
		local scale = clampScale(base * (mobile and (portrait and 0.82 or 0.9) or 1))
		local changed = mobile ~= self.mobile or portrait ~= self.portrait
			or layout ~= self.layout or math.abs(scale - self.scale) > 0.001
			or width ~= self.width or height ~= self.height
		self.mobile = mobile
		self.portrait = portrait
		self.layout = layout
		self.width = width
		self.height = height
		self.scale = scale
		if changed then
			local state = {
				mobile = mobile,
				portrait = portrait,
				layout = layout,
				width = width,
				height = height,
				scale = scale,
			}
			for index = #self.listeners, 1, -1 do
				local entry = self.listeners[index]
				if entry and entry.active then
					pcall(entry.callback, layout, state)
				end
			end
		end
		self.camera = camera
		return layout
	end

	function self:IsMobile()
		return self.mobile
	end

	function self:IsPortrait()
		return self.portrait
	end

	function self:GetLayout()
		return self.layout
	end

	function self:GetScale()
		return self.scale
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil
		end
		local entry = { callback = callback, active = true }
		table.insert(self.listeners, entry)
		return {
			Connected = function()
				return entry.active and not self.destroyed
			end,
			Disconnect = function()
				entry.active = false
				for index, item in ipairs(self.listeners) do
					if item == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	self:Update()

	local observedCamera
	local function bindCamera(camera)
		if observedCamera == camera then
			return
		end
		observedCamera = camera
		if self.connection and type(self.connection.Disconnect) == "function" then
			pcall(self.connection.Disconnect, self.connection)
		end
		self.connection = nil
		if camera and type(camera.GetPropertyChangedSignal) == "function" then
			local ok, signal = pcall(camera.GetPropertyChangedSignal, camera, "ViewportSize")
			if ok and signal ~= nil and type(signal.Connect) == "function" then
				local okConnect, connection = pcall(signal.Connect, signal, function()
					self:Update()
				end)
				if okConnect and connection ~= nil then
					self.connection = connection
					local cleanup = context.cleanup
					if type(cleanup) == "table" and type(cleanup.TrackConnection) == "function" then
						pcall(cleanup.TrackConnection, cleanup, "UI", connection)
					end
				end
			end
		end
	end

	bindCamera(self.camera)
	local workspaceService = context.services and context.services.workspace
	if workspaceService and type(workspaceService.GetPropertyChangedSignal) == "function" then
		local ok, signal = pcall(workspaceService.GetPropertyChangedSignal, workspaceService, "CurrentCamera")
		if ok and signal ~= nil and type(signal.Connect) == "function" then
			local okConnect, connection = pcall(signal.Connect, signal, function()
				local _, camera = readViewport(context)
				bindCamera(camera)
				self:Update()
			end)
			if okConnect and connection ~= nil then
				self.workspaceConnection = connection
				local cleanup = context.cleanup
				if type(cleanup) == "table" and type(cleanup.TrackConnection) == "function" then
					pcall(cleanup.TrackConnection, cleanup, "UI", connection)
				end
			end
		end
	end

	function self:Destroy()
		self.destroyed = true
		if self.connection and type(self.connection.Disconnect) == "function" then
			pcall(self.connection.Disconnect)
		end
		if self.workspaceConnection and type(self.workspaceConnection.Disconnect) == "function" then
			pcall(self.workspaceConnection.Disconnect)
		end
		self.connection = nil
		self.workspaceConnection = nil
		self.listeners = {}
		self.context = nil
	end

	return self
end

return MobileAdapter
