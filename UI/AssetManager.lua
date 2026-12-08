local AssetManager = {}

local ASSETS = {
	menu = {
		source = "https://cdn.phototourl.com/anon/2026-12-07-27257b8b-09d8-479c-9831-1067e5a32c66.png",
		path = "Assets/Images/menu.png",
		configPath = "assets.menu",
	},
	background = {
		source = "https://cdn.phototourl.com/anon/2026-12-07-d7e57bba-0911-4a32-a88f-003ec89178d2.png",
		path = "Assets/Images/background.png",
		configPath = "assets.background",
	},
}

local function validAssetId(value)
	return type(value) == "string" and string.match(value, "^rbxassetid://%d+$") ~= nil
end

local function validSourceUrl(value)
	return type(value) == "string"
		and string.match(value, "^https://cdn%.phototourl%.com/anon/[A-Za-z0-9%-]+%.png$") ~= nil
end

local function hasMethod(value, name)
	if value == nil then
		return false
	end
	local ok, method = pcall(function()
		return value[name]
	end)
	return ok and type(method) == "function"
end

local function configGet(config, path)
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(config.Get, config, path)
	if ok then
		return value
	end
	return nil
end

function AssetManager.new(context, options)
	context = context or {}
	options = options or {}
	local self = {}
	self.context = context
	self.config = context.config
	self.provider = options.provider or (context.services and context.services.ContentProvider)
	self.timeout = math.max(0.1, tonumber(options.timeout) or 10)
	self.spawn = options.spawn or (type(task) == "table" and task.spawn)
	self.delay = options.delay or (type(task) == "table" and task.delay)
	self.preloadEnabled = configGet(self.config, "assets.preload") ~= false
	self.status = {}
	self.cache = {}
	self.listeners = {}
	self.destroyed = false

	local ui = context.ui
	if type(ui) == "table" then
		ui.assetStatus = self.status
	end

	local function publish(key, state, detail, assetId)
		if self.destroyed or type(key) ~= "string" then
			return
		end
		local record = {
			key = key,
			status = state,
			detail = detail,
			assetId = assetId,
		}
		self.status[key] = record
		for index = #self.listeners, 1, -1 do
			local listener = self.listeners[index]
			if listener.active then
				pcall(listener.callback, key, record)
			end
		end
	end

	local function resolve(key)
		local definition = ASSETS[key]
		if not definition then
			return nil, "unknown asset key: " .. tostring(key)
		end
		local assetId = configGet(self.config, definition.configPath)
		if assetId == nil or assetId == "" then
			return nil, "Import " .. definition.path .. " in Roblox Studio and set " .. definition.configPath .. " to its rbxassetid:// ID."
		end
		if not validAssetId(assetId) then
			return nil, definition.configPath .. " must be an rbxassetid://<digits> value; arbitrary URLs are unsupported by Roblox Image properties."
		end
		return assetId
	end

	function self:GetImage(key)
		if self.destroyed then
			return nil, "asset manager has been destroyed"
		end
		local assetId, err = resolve(key)
		if not assetId then
			publish(key, err and string.find(err, "unknown asset key", 1, true) and "error" or "unconfigured", err)
			return nil, err
		end
		local cached = self.cache[assetId]
		local state = cached and cached.status or "configured"
		publish(key, state, cached and cached.detail or nil, assetId)
		if self.preloadEnabled then
			self:Preload(key)
		end
		return assetId
	end

	function self:Preload(key)
		if self.destroyed then
			return false, "asset manager has been destroyed"
		end
		local assetId, err = resolve(key)
		if not assetId then
			publish(key, err and string.find(err, "unknown asset key", 1, true) and "error" or "unconfigured", err)
			return false, err
		end

		local cached = self.cache[assetId]
		if cached then
			publish(key, cached.status, cached.detail, assetId)
			return cached.status == "loaded" or cached.status == "loading" or cached.status == "configured", cached.detail
		end

		if not hasMethod(self.provider, "PreloadAsync") then
			self.cache[assetId] = { status = "unsupported", detail = "ContentProvider:PreloadAsync is unavailable" }
			publish(key, "unsupported", self.cache[assetId].detail, assetId)
			return false, self.cache[assetId].detail
		end
		if type(self.spawn) ~= "function" or type(self.delay) ~= "function" then
			self.cache[assetId] = { status = "unsupported", detail = "task.spawn and task.delay are required for non-blocking preload timeout" }
			publish(key, "unsupported", self.cache[assetId].detail, assetId)
			return false, self.cache[assetId].detail
		end

		local entry = {
			status = "loading",
			detail = nil,
			expired = false,
		}
		self.cache[assetId] = entry
		publish(key, entry.status, nil, assetId)

		self.delay(self.timeout, function()
			if not self.destroyed and entry.status == "loading" then
				entry.expired = true
				entry.status = "timed_out"
				entry.detail = string.format("Asset preload exceeded %.1f seconds; UI fallback remains available", self.timeout)
				publish(key, entry.status, entry.detail, assetId)
			end
		end)
		self.spawn(function()
			local fetchFailure = nil
			local ok, preloadError = pcall(function()
				self.provider:PreloadAsync({ assetId }, function(_, fetchStatus)
					local statusText = tostring(fetchStatus)
					if not string.find(string.lower(statusText), "success", 1, true) then
						fetchFailure = statusText
					end
				end)
			end)
			if self.destroyed or entry.expired then
				return
			end
			if ok and fetchFailure == nil then
				entry.status = "loaded"
				entry.detail = nil
			else
				entry.status = "failed"
				entry.detail = fetchFailure and ("Asset fetch status: " .. fetchFailure) or tostring(preloadError)
			end
			publish(key, entry.status, entry.detail, assetId)
		end)
		return true
	end

	function self:SetDisplayStatus(key, state, detail)
		if not ASSETS[key] then
			return false, "unknown asset key: " .. tostring(key)
		end
		local assetId = resolve(key)
		if not assetId then
			return false, "asset is not configured with a valid Roblox asset ID"
		end
		local cached = self.cache[assetId]
		if cached then
			cached.status = state
			cached.detail = detail
		end
		publish(key, state, detail, assetId)
		return true
	end

	function self:GetStatus(key)
		local record = self.status[key]
		if record then
			return table.clone(record)
		end
		return { key = key, status = "unresolved", detail = nil }
	end

	function self:GetAllStatus()
		return table.clone(self.status)
	end

	function self:GetDefinition(key)
		local definition = ASSETS[key]
		return definition and table.clone(definition) or nil
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil, "callback is required"
		end
		local entry = { callback = callback, active = true }
		table.insert(self.listeners, entry)
		return {
			Disconnect = function()
				entry.active = false
				for index, listener in ipairs(self.listeners) do
					if listener == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	function self:Destroy()
		if self.destroyed then
			return true
		end
		self.destroyed = true
		self.listeners = {}
		self.cache = {}
		self.context = nil
		self.config = nil
		self.provider = nil
		return true
	end

	return self
end

AssetManager.Assets = ASSETS
AssetManager.IsValidAssetId = validAssetId
AssetManager.IsValidSourceUrl = validSourceUrl

return AssetManager
