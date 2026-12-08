local General = require(script.Parent.General)
local Profiles = require(script.Parent.Profiles)
local ThemeSettings = require(script.Parent.ThemeSettings)
local DebugSettings = require(script.Parent.DebugSettings)

local Settings = {}

local MODULE_NAME = "Settings"
local current = {
	context = nil,
	scope = nil,
	general = nil,
	profiles = nil,
	theme = nil,
	debug = nil,
	configConnection = nil,
	enabled = false,
	initialised = false,
	destroyed = false,
}

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function createScope(context)
	local events = context and context.events
	if hasMethod(events, "ForModule") then
		local ok, scope = pcall(events.ForModule, events, MODULE_NAME)
		if ok and type(scope) == "table" then
			return scope
		end
	end
	local connections = {}
	return {
		Connect = function(signal, callback)
			if not hasMethod(signal, "Connect") then
				return nil
			end
			local ok, connection = pcall(signal.Connect, signal, callback)
			if not ok or not hasMethod(connection, "Disconnect") then
				return nil
			end
			table.insert(connections, connection)
			return connection
		end,
		DisconnectAll = function()
			for _, connection in ipairs(connections) do
				pcall(connection.Disconnect, connection)
			end
			table.clear(connections)
			return true
		end,
		Count = function()
			return #connections
		end,
	}
end

local function refreshAll()
	if current.general ~= nil then
		pcall(current.general.Refresh, current.general)
	end
	if current.profiles ~= nil then
		pcall(current.profiles.Refresh, current.profiles)
	end
	if current.theme ~= nil then
		pcall(current.theme.Refresh, current.theme)
	end
	if current.debug ~= nil then
		pcall(current.debug.Refresh, current.debug)
	end
end

function Settings:Init(context)
	if current.initialised and not current.destroyed then
		return true
	end
	if type(context) ~= "table" then
		return false, "context is required"
	end
	current.context = context
	current.scope = createScope(context)
	current.general = General.new(context, {})
	current.profiles = Profiles.new(context, {})
	current.theme = ThemeSettings.new(context, {})
	current.debug = DebugSettings.new(context, {})
	current.initialised = true
	current.destroyed = false

	local signals = context.signals
	local configChanged = signals and signals.ConfigChanged
	if hasMethod(configChanged, "Connect") then
		local ok, connection = pcall(current.scope.Connect, current.scope, configChanged, refreshAll, { key = "config", tag = "SettingsConfig" })
		if ok then
			current.configConnection = connection
			if hasMethod(context.cleanup, "TrackConnection") then
				pcall(context.cleanup.TrackConnection, context.cleanup, MODULE_NAME, connection)
			end
		end
	end
	return true
end

function Settings:Enable()
	if current.destroyed then
		return false, "module is destroyed"
	end
	if current.enabled then
		return true
	end
	current.enabled = true
	refreshAll()
	return true
end

function Settings:Disable()
	if not current.enabled then
		return true
	end
	current.enabled = false
	if current.configConnection ~= nil and hasMethod(current.configConnection, "Disconnect") then
		pcall(current.configConnection.Disconnect, current.configConnection)
	end
	current.configConnection = nil
	if current.scope ~= nil and hasMethod(current.scope, "DisconnectAll") then
		pcall(current.scope.DisconnectAll, current.scope)
	end
	return true
end

function Settings:Destroy()
	if current.destroyed then
		return true
	end
	Settings:Disable()
	local components = { current.general, current.profiles, current.theme, current.debug }
	for _, component in ipairs(components) do
		if component ~= nil and hasMethod(component, "Destroy") then
			pcall(component.Destroy, component)
		end
	end
	if hasMethod(current.context and current.context.cleanup, "CleanupModule") then
		pcall(current.context.cleanup.CleanupModule, current.context.cleanup, MODULE_NAME)
	end
	current.general = nil
	current.profiles = nil
	current.theme = nil
	current.debug = nil
	current.scope = nil
	current.context = nil
	current.destroyed = true
	return true
end

function Settings:GetStatus()
	local profiles = current.profiles
	local themes = current.theme
	return {
		name = MODULE_NAME,
		enabled = current.enabled,
		initialised = current.initialised,
		destroyed = current.destroyed,
		profileCount = profiles ~= nil and #profiles:GetProfiles() or 0,
		activeProfile = profiles ~= nil and profiles:GetActiveProfile() or "",
		theme = themes ~= nil and themes:GetCurrentTheme() or "",
	}
end

function Settings:GetProfiles()
	return current.profiles ~= nil and current.profiles:GetProfiles() or {}
end

function Settings:GetActiveProfile()
	return current.profiles ~= nil and current.profiles:GetActiveProfile() or ""
end

local function unavailable()
	return false, "profiles module is unavailable"
end

function Settings:CreateProfile(name)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:CreateProfile(name)
end

function Settings:RenameProfile(oldName, newName)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:RenameProfile(oldName, newName)
end

function Settings:DeleteProfile(name)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:DeleteProfile(name)
end

function Settings:SwitchProfile(name)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:SwitchProfile(name)
end

function Settings:ExportProfile(name)
	if current.profiles == nil then
		return nil, "profiles module is unavailable"
	end
	return current.profiles:ExportProfile(name)
end

function Settings:ImportProfile(payload, name)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:ImportProfile(payload, name)
end

function Settings:ValidateProfile(payload)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:ValidateProfile(payload)
end

function Settings:ConfirmDelete(name)
	if current.profiles == nil then
		return unavailable()
	end
	return current.profiles:ConfirmDelete(name)
end

function Settings:GetGeneral()
	return current.general
end

function Settings:GetProfilesModule()
	return current.profiles
end

function Settings:GetThemeSettings()
	return current.theme
end

function Settings:GetDebugSettings()
	return current.debug
end

return Settings
