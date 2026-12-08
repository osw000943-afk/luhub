local Profiles = {}

local DEFAULT_PROFILE = "Default"

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function resolveArgs(first, second)
	local context = nil
	local options = {}
	if type(first) == "table" then
		if first.config or first.services or first.ui or first.events or first.logger or first.errors or first.cleanup or first.context then
			context = first
		else
			options = first
		end
	end
	if type(second) == "table" then
		options = second
	end
	if context == nil and type(options.context) == "table" then
		context = options.context
	end
	return context, options
end

local function configGet(config, path, fallback)
	if not hasMethod(config, "Get") then
		return fallback
	end
	local ok, value = pcall(config.Get, config, path, fallback)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

local function configSet(config, path, value)
	if not hasMethod(config, "Set") then
		return false, "config unavailable"
	end
	local ok, result, detail = pcall(config.Set, config, path, value)
	if not ok then
		return false, tostring(result)
	end
	if result == false then
		return false, tostring(detail or "set failed")
	end
	return true
end

local function configDelete(config, path)
	if not hasMethod(config, "Delete") then
		return false, "config unavailable"
	end
	local ok, result, detail = pcall(config.Delete, config, path)
	if not ok then
		return false, tostring(result)
	end
	if result == false then
		return false, tostring(detail or "delete failed")
	end
	return true
end

local function normaliseName(name)
	if type(name) ~= "string" then
		return nil
	end
	local trimmed = name:gsub("^%s+", ""):gsub("%s+$", "")
	if trimmed == "" or trimmed:find("%.") or trimmed:find("/") or trimmed:find("\\") then
		return nil
	end
	return trimmed
end

local function setText(object, text)
	if hasMethod(object, "SetText") then
		pcall(object.SetText, object, text)
	elseif hasMethod(object, "SetValue") then
		pcall(object.SetValue, object, text)
	elseif hasMethod(object, "SetBody") then
		pcall(object.SetBody, object, text)
	end
end

local function getText(object, fallback)
	if hasMethod(object, "GetText") then
		local ok, value = pcall(object.GetText, object)
		if ok and type(value) == "string" then
			return value
		end
	end
	return fallback or ""
end

function Profiles.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false
	self.uiObjects = {}
	self.subscriptions = {}
	self.labels = {}
	self.boxes = {}

	local config = context and context.config
	local ui = context and context.ui
	local window = ui and ui.window
	local components = ui and ui.components
	local frame = nil
	if hasMethod(window, "GetContentFrame") then
		local ok, content = pcall(window.GetContentFrame, window, options.tab or "profiles")
		if ok then
			frame = content
		end
	end

	local function trackObject(object)
		if object ~= nil and table.find(self.uiObjects, object) == nil then
			table.insert(self.uiObjects, object)
		end
		return object
	end

	local function create(kind, opts)
		if frame == nil or not hasMethod(components, kind) then
			return nil
		end
		local ok, object = pcall(components[kind], components, frame, opts)
		if not ok then
			return nil
		end
		return trackObject(object)
	end

	local function getHttp()
		local services = context and context.services
		local http = services and services.HttpService
		if hasMethod(http, "JSONDecode") then
			return http
		end
		if type(config) == "table" and hasMethod(config.http, "JSONDecode") then
			return config.http
		end
		return nil
	end

	local function exportCurrent()
		if not hasMethod(config, "Export") then
			return nil, "config export is unavailable"
		end
		local ok, payload = pcall(config.Export, config)
		if not ok then
			return nil, tostring(payload)
		end
		if type(payload) ~= "string" then
			return nil, tostring(payload or "export failed")
		end
		return payload
	end

	local function dataPath(name)
		return "profiles.data." .. name
	end

	local function readData(name)
		local payload = configGet(config, dataPath(name), nil)
		if type(payload) == "string" then
			return payload
		end
		return nil
	end

	function self:GetProfiles()
		local source = configGet(config, "profiles.list", {})
		local list = {}
		if type(source) == "table" then
			for _, name in ipairs(source) do
				local clean = normaliseName(name)
				if clean ~= nil and table.find(list, clean) == nil then
					table.insert(list, clean)
				end
			end
		end
		return list
	end

	function self:GetActiveProfile()
		local active = configGet(config, "profiles.active", "")
		return type(active) == "string" and active or ""
	end

	local function ensureListed(name)
		local list = self:GetProfiles()
		if table.find(list, name) ~= nil then
			return true
		end
		table.insert(list, name)
		return configSet(config, "profiles.list", list)
	end

	function self:ValidateProfile(payload)
		if type(payload) == "string" then
			if payload == "" then
				return false, "empty payload"
			end
			local http = getHttp()
			if http == nil then
				return false, "HttpService is required to decode JSON"
			end
			local ok, decoded = pcall(http.JSONDecode, http, payload)
			if not ok then
				return false, "invalid JSON: " .. tostring(decoded)
			end
			payload = decoded
		end
		if type(payload) ~= "table" then
			return false, "profile must be a JSON object"
		end
		if type(payload.version) ~= "number" then
			return false, "profile is missing a numeric version"
		end
		local sections = 0
		for _, key in ipairs({ "app", "assets", "ui", "notifications", "settings", "profiles" }) do
			if type(payload[key]) == "table" then
				sections += 1
			elseif payload[key] ~= nil then
				return false, key .. " section must be an object"
			end
		end
		if sections == 0 then
			return false, "profile has no recognised configuration sections"
		end
		if type(payload.profiles) == "table" then
			if payload.profiles.list ~= nil then
				if type(payload.profiles.list) ~= "table" then
					return false, "profiles.list must be an array"
				end
				for _, name in ipairs(payload.profiles.list) do
					if type(name) ~= "string" then
						return false, "profiles.list must contain strings"
					end
				end
			end
			if payload.profiles.active ~= nil and type(payload.profiles.active) ~= "string" then
				return false, "profiles.active must be a string"
			end
		end
		return true, "valid"
	end

	function self:CreateProfile(name)
		if self.destroyed then
			return false, "destroyed"
		end
		local clean = normaliseName(name)
		if clean == nil then
			return false, "invalid profile name"
		end
		if table.find(self:GetProfiles(), clean) ~= nil then
			return false, "profile already exists: " .. clean
		end
		local payload, err = exportCurrent()
		if payload == nil then
			return false, err or "unable to export configuration"
		end
		configSet(config, dataPath(clean), payload)
		ensureListed(clean)
		self:Refresh()
		return true, "created " .. clean
	end

	function self:RenameProfile(oldName, newName)
		if self.destroyed then
			return false, "destroyed"
		end
		local old = normaliseName(oldName)
		local new = normaliseName(newName)
		if old == nil or new == nil then
			return false, "invalid profile name"
		end
		local list = self:GetProfiles()
		if table.find(list, old) == nil then
			return false, "unknown profile: " .. old
		end
		if table.find(list, new) ~= nil then
			return false, "profile already exists: " .. new
		end
		local payload = readData(old)
		local active = self:GetActiveProfile()
		if payload == nil and active == old then
			payload = exportCurrent()
		end
		configDelete(config, dataPath(old))
		if payload ~= nil then
			configSet(config, dataPath(new), payload)
		end
		for index, entry in ipairs(list) do
			if entry == old then
				list[index] = new
			end
		end
		configSet(config, "profiles.list", list)
		if active == old then
			configSet(config, "profiles.active", new)
		end
		self:Refresh()
		return true, "renamed " .. old .. " to " .. new
	end

	function self:DeleteProfile(name)
		if self.destroyed then
			return false, "destroyed"
		end
		local clean = normaliseName(name)
		if clean == nil then
			return false, "invalid profile name"
		end
		local list = self:GetProfiles()
		local index = table.find(list, clean)
		if index == nil then
			return false, "unknown profile: " .. clean
		end
		table.remove(list, index)
		configDelete(config, dataPath(clean))
		configSet(config, "profiles.list", list)
		if self:GetActiveProfile() == clean then
			configSet(config, "profiles.active", list[1] or "")
		end
		self:Refresh()
		return true, "deleted " .. clean
	end

	function self:SwitchProfile(name)
		if self.destroyed then
			return false, "destroyed"
		end
		local clean = normaliseName(name)
		if clean == nil then
			return false, "invalid profile name"
		end
		local list = self:GetProfiles()
		if table.find(list, clean) == nil then
			return false, "unknown profile: " .. clean
		end
		local active = self:GetActiveProfile()
		if active == clean then
			return true, "profile is already active: " .. clean
		end
		local currentPayload = exportCurrent()
		if currentPayload ~= nil and active ~= "" and table.find(self:GetProfiles(), active) ~= nil then
			configSet(config, dataPath(active), currentPayload)
		end
		local payload = readData(clean) or currentPayload
		if payload == nil then
			return false, "profile has no saved data: " .. clean
		end
		local valid, message = self:ValidateProfile(payload)
		if not valid then
			return false, message
		end
		if not hasMethod(config, "Import") then
			return false, "config import is unavailable"
		end
		local called, result, detail = pcall(config.Import, config, payload, { save = true })
		if not called then
			return false, tostring(result)
		end
		if result == false then
			return false, tostring(detail or "import failed")
		end
		configSet(config, "profiles.list", list)
		configSet(config, "profiles.active", clean)
		self:Refresh()
		return true, "switched to " .. clean
	end

	function self:ExportProfile(name)
		local clean = normaliseName(name)
		if clean == nil then
			return nil, "invalid profile name"
		end
		if table.find(self:GetProfiles(), clean) == nil and self:GetActiveProfile() ~= clean then
			return nil, "unknown profile: " .. clean
		end
		local payload = readData(clean)
		if payload == nil and self:GetActiveProfile() == clean then
			payload = exportCurrent()
		end
		if payload == nil then
			return nil, "profile has no saved data: " .. clean
		end
		return payload, "ok"
	end

	function self:ImportProfile(payload, name)
		if self.destroyed then
			return false, "destroyed"
		end
		local valid, message = self:ValidateProfile(payload)
		if not valid then
			return false, message
		end
		local encoded = type(payload) == "string" and payload or nil
		if encoded == nil then
			local http = getHttp()
			if http == nil or not hasMethod(http, "JSONEncode") then
				return false, "HttpService is required to encode JSON"
			end
			local ok, result = pcall(http.JSONEncode, http, payload)
			if not ok or type(result) ~= "string" then
				return false, "unable to encode profile JSON"
			end
			encoded = result
		end
		local clean = normaliseName(name)
		if clean == nil and type(payload) == "table" and type(payload.profiles) == "table" then
			clean = normaliseName(payload.profiles.active)
		end
		if clean == nil then
			clean = "Imported"
		end
		configSet(config, dataPath(clean), encoded)
		ensureListed(clean)
		self:Refresh()
		return true, "imported " .. clean
	end

	local function confirmModal(title, message, onConfirm)
		local modal = ui and ui.modal
		if modal == nil then
			return false
		end
		local opts = {
			title = title,
			message = message,
			confirmText = "Delete",
			cancelText = "Cancel",
			destructive = true,
			onConfirm = onConfirm,
			theme = ui and ui.theme,
		}
		if type(modal) == "table" and hasMethod(modal, "new") then
			local ok, instance = pcall(modal.new, modal, frame, opts)
			if ok and instance ~= nil then
				trackObject(instance)
				if hasMethod(instance, "SetCallback") then
					pcall(instance.SetCallback, instance, onConfirm)
				end
				if hasMethod(instance, "Show") then
					return pcall(instance.Show, instance)
				end
			end
		elseif hasMethod(modal, "Show") then
			if hasMethod(modal, "SetCallback") then
				pcall(modal.SetCallback, modal, onConfirm)
			end
			return pcall(modal.Show, modal, opts)
		elseif type(modal) == "function" then
			return pcall(modal, frame, opts)
		end
		return false
	end

	function self:ConfirmDelete(name)
		local clean = normaliseName(name)
		if clean == nil then
			return false, "invalid profile name"
		end
		if table.find(self:GetProfiles(), clean) == nil then
			return false, "unknown profile: " .. clean
		end
		if configGet(config, "settings.confirmDestructive", true) ~= true then
			return self:DeleteProfile(clean)
		end
		local shown = confirmModal("Delete profile?", "Delete " .. clean .. "? This cannot be undone.", function()
			return self:DeleteProfile(clean)
		end)
		if not shown then
			return self:DeleteProfile(clean)
		end
		return true, "confirmation requested"
	end

	function self:Refresh()
		local active = self:GetActiveProfile()
		setText(self.labels.active, "Active Profile: " .. (active ~= "" and active or "N/A"))
		setText(self.labels.list, "Profiles: " .. table.concat(self:GetProfiles(), ", "))
		return self:GetProfiles()
	end

	create("Section", { title = "Profiles", description = "Create, rename, switch, export and import configuration profiles", text = "Profiles" })
	self.labels.active = create("Label", { text = "Active Profile: N/A", label = "Active Profile" })
	self.labels.list = create("Label", { text = "Profiles: ", label = "Profiles" })
	self.labels.result = create("Label", { text = "Ready", label = "Result" })
	self.boxes.name = create("TextBox", { text = "", label = "Profile Name", placeholder = "Profile name" })
	self.boxes.newName = create("TextBox", { text = "", label = "New Name", placeholder = "New profile name" })
	self.boxes.payload = create("TextBox", { text = "", label = "Profile Data", placeholder = "Profile JSON payload" })

	local function report(ok, message)
		setText(self.labels.result, tostring(message))
		return ok, message
	end

	local function nameText()
		return normaliseName(getText(self.boxes.name, "")) or ""
	end

	local function payloadText()
		return getText(self.boxes.payload, "")
	end

	create("Button", {
		text = "Create",
		label = "Create",
		callback = function()
			return report(self:CreateProfile(nameText()))
		end,
	})
	create("Button", {
		text = "Rename",
		label = "Rename",
		callback = function()
			return report(self:RenameProfile(nameText(), normaliseName(getText(self.boxes.newName, "")) or ""))
		end,
	})
	create("Button", {
		text = "Delete",
		label = "Delete",
		destructive = true,
		callback = function()
			return report(self:ConfirmDelete(nameText()))
		end,
	})
	create("Button", {
		text = "Switch",
		label = "Switch",
		callback = function()
			return report(self:SwitchProfile(nameText()))
		end,
	})
	create("Button", {
		text = "Export",
		label = "Export",
		callback = function()
			local payload, message = self:ExportProfile(nameText())
			if payload ~= nil then
				setText(self.boxes.payload, payload)
			end
			return report(payload ~= nil, message)
		end,
	})
	create("Button", {
		text = "Import",
		label = "Import",
		callback = function()
			return report(self:ImportProfile(payloadText(), nameText()))
		end,
	})
	create("Button", {
		text = "Validate",
		label = "Validate",
		callback = function()
			return report(self:ValidateProfile(payloadText()))
		end,
	})
	create("Button", {
		text = "Refresh",
		label = "Refresh",
		callback = function()
			self:Refresh()
			return true, "refreshed"
		end,
	})

	if hasMethod(config, "Subscribe") then
		for _, path in ipairs({ "profiles.list", "profiles.active" }) do
			local ok, connection = pcall(config.Subscribe, config, path, function()
				self:Refresh()
			end)
			if ok then
				table.insert(self.subscriptions, connection)
			end
		end
	end
	self:Refresh()

	function self:GetUIObjects()
		return table.move(self.uiObjects, 1, #self.uiObjects, 1, {})
	end

	function self:Destroy()
		for _, object in ipairs(self.uiObjects) do
			if hasMethod(object, "Destroy") then
				pcall(object.Destroy, object)
			end
		end
		for _, connection in ipairs(self.subscriptions) do
			if hasMethod(connection, "Disconnect") then
				pcall(connection.Disconnect, connection)
			end
		end
		table.clear(self.uiObjects)
		table.clear(self.subscriptions)
		table.clear(self.labels)
		table.clear(self.boxes)
		self.context = nil
		self.destroyed = true
		return true
	end

	return self
end

Profiles.DEFAULT_PROFILE = DEFAULT_PROFILE

return Profiles
