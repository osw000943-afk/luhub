local Bootstrap = {}

Bootstrap.VERSION = "6.0.0"

local Logger = require(script.Parent.Logger)
local Signal = require(script.Parent.Signal)
local EventManager = require(script.Parent.EventManager)
local CleanupManager = require(script.Parent.CleanupManager)
local StateManager = require(script.Parent.StateManager)
local ConfigManager = require(script.Parent.ConfigManager)
local ErrorHandler = require(script.Parent.ErrorHandler)
local Notification = require(script.Parent.Notification)
local ModuleManager = require(script.Parent.ModuleManager)
local Defaults = require(script.Parent.Defaults)

local SIGNAL_NAMES = {
	"ModuleRegistered",
	"ModuleInitialised",
	"ModuleEnabled",
	"ModuleDisabled",
	"ModuleDestroyed",
	"ModuleError",
	"ConfigChanged",
	"NotificationShown",
	"NotificationDismissed",
	"ErrorReported",
	"StartupComplete",
	"Shutdown",
}

local function getService(name)
	if type(game) ~= "table" and typeof and typeof(game) ~= "Instance" then
		return nil
	end
	local ok, service = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return service
	end
	return nil
end

function Bootstrap.new(options)
	options = options or {}
	local self = {}
	self.options = options
	self.version = Bootstrap.VERSION
	self.startupErrors = {}
	self.started = false
	self.context = nil

	function self:BuildServices()
		local services = {}
		for _, name in ipairs({
			"HttpService",
			"RunService",
			"UserInputService",
			"TweenService",
			"Players",
			"Lighting",
			"GuiService",
			"ContentProvider",
			"TeleportService",
		}) do
			services[name] = getService(name)
		end
		services.workspace = game and game.Workspace or nil
		services.LocalPlayer = nil
		if services.Players then
			local ok, player = pcall(function()
				return services.Players.LocalPlayer
			end)
			if ok then
				services.LocalPlayer = player
			end
		end
		return services
	end

	function self:Start()
		if self.started then
			return self.context, false, "bootstrap already started"
		end
		self.started = true
		local signals = {}
		for _, name in ipairs(SIGNAL_NAMES) do
			signals[name] = Signal.new()
		end

		local logger = Logger.new("Bootstrap", {
			level = options.logLevel or Logger.Level.INFO,
			silent = options.silent == true,
		})
		local errors = ErrorHandler.new({ logger = logger, events = signals })
		local events = EventManager.new({ logger = logger })
		local cleanup = CleanupManager.new({ logger = logger })
		local state = StateManager.new({ logger = logger })
		local config = ConfigManager.new({
			logger = logger,
			http = getService("HttpService") or options.http,
			storage = options.storage,
			defaults = Defaults.Values,
			schema = Defaults.Schema,
			migrations = Defaults.Migrations,
			version = Defaults.CONFIG_VERSION,
			debounce = 0.5,
		})
		config:Load()
		logger:SetLevel(config:Get("settings.logLevel") or Logger.Level.INFO)

		local notifications = Notification.new({
			logger = logger,
			events = signals,
			duration = config:Get("notifications.duration") or 4,
		})

		local context = {
			app = "Luhub",
			build = "Blox Fruits",
			version = self.version,
			logger = logger,
			errors = errors,
			events = events,
			signals = signals,
			cleanup = cleanup,
			state = state,
			config = config,
			notifications = notifications,
			services = self:BuildServices(),
			ui = {},
			modules = {},
			bootstrap = self,
		}
		self.context = context

		config:Subscribe("settings.logLevel", function(value)
			logger:SetLevel(value or Logger.Level.INFO)
		end)
		config:Subscribe("*", function()
			signals.ConfigChanged:Fire()
		end)

		local moduleManager = ModuleManager.new({
			logger = logger,
			events = signals,
			cleanup = cleanup,
			context = context,
		})
		context.moduleManager = moduleManager

		for _, spec in ipairs(options.modules or {}) do
			local ok, err = moduleManager:Register(spec.name, spec.module, spec)
			if not ok then
				table.insert(self.startupErrors, tostring(err))
				logger:Error("module registration: " .. tostring(err))
			end
		end

		if type(options.uiInit) == "function" then
			local ok, err = errors:Capture(options.uiInit, "UI", context)
			if not ok then
				table.insert(self.startupErrors, tostring(err))
				if config:Get("notifications.enabled") then
					notifications:Error("UI startup failed", tostring(err))
				end
			end
		end

		if options.autoInitModules ~= false then
			local ok, failures = moduleManager:InitAll(context)
			if not ok then
				for _, failure in ipairs(failures) do
					table.insert(self.startupErrors, failure.name .. ": " .. tostring(failure.error))
				end
			end
			if options.autoEnableModules ~= false then
				for _, spec in ipairs(options.modules or {}) do
					if moduleManager:Has(spec.name) then
						local enabled, err = moduleManager:Enable(spec.name)
						if not enabled and err then
							table.insert(self.startupErrors, spec.name .. ": " .. tostring(err))
						end
					end
				end
			end
		end

		logger:Info(string.format("Luhub %s started (%d modules, %d startup errors)", self.version, #(options.modules or {}), #self.startupErrors))
		signals.StartupComplete:Fire(self.startupErrors)
		if config:Get("notifications.enabled") and #self.startupErrors > 0 then
			notifications:Warn("Startup warnings", #self.startupErrors .. " issue(s) recorded in Diagnostics")
		end
		return context, #self.startupErrors == 0, self.startupErrors
	end

	function self:Shutdown()
		if not self.context then
			return true
		end
		local context = self.context
		if context.modules then
			for _, module in pairs(context.modules) do
				pcall(function()
					module:Destroy()
				end)
			end
		end
		if context.moduleManager then
			context.moduleManager:DestroyAll()
		end
		if context.signals then
			context.signals.Shutdown:Fire()
		end
		if context.cleanup then
			context.cleanup:CleanupAll()
		end
		if context.events then
			context.events:DisconnectAll()
		end
		if context.config then
			context.config:Flush()
			context.config:Destroy()
		end
		if context.notifications then
			context.notifications:Destroy()
		end
		if context.errors then
			context.errors:Destroy()
		end
		self.started = false
		return true
	end

	return self
end

return Bootstrap
