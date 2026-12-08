local Bootstrap = {}

Bootstrap.VERSION = "6.0.1"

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
	if game == nil then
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
			local overrides = options.services
			services[name] = type(overrides) == "table" and overrides[name] or getService(name)
		end
		local overrides = options.services
		services.workspace = type(overrides) == "table" and overrides.workspace or (game and game.Workspace or nil)
		services.LocalPlayer = type(overrides) == "table" and overrides.LocalPlayer or nil
		if services.LocalPlayer == nil and services.Players then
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
		self.startupErrors = {}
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
			ui = { status = "not_ready", ready = false },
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
			local ok, err = moduleManager:Register(spec.name, spec.module, spec.settings or spec)
			if not ok then
				table.insert(self.startupErrors, tostring(err))
				logger:Error("module registration failed at Register: " .. tostring(err), { stage = "Register", operation = "ModuleManager:Register" })
			else
				context.modules[spec.name] = spec.module
			end
		end

		if type(options.uiInit) == "function" then
			context.ui.status = "initializing"
			local ok, err = errors:Capture(options.uiInit, "UI", context, context)
			if not ok then
				context.ui.ready = false
				context.ui.status = "failed"
				context.ui.error = tostring(err)
				table.insert(self.startupErrors, tostring(err))
				logger:Critical("UI initialization failed at uiInit(context): " .. tostring(err), {
					module = "UI",
					stage = "Init",
					operation = "uiInit(context)",
					recovery = "UI-dependent modules remain failed; Enable is skipped",
				})
				if config:Get("notifications.enabled") then
					notifications:Error("UI startup failed", tostring(err))
				end
			elseif type(context.ui) ~= "table" or context.ui.ready ~= true then
				context.ui = type(context.ui) == "table" and context.ui or {}
				context.ui.status = "failed"
				context.ui.error = "UI initializer returned without marking context ready"
				table.insert(self.startupErrors, context.ui.error)
				logger:Critical(context.ui.error, { module = "UI", stage = "validation", operation = "context.ui.ready" })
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
					if moduleManager:Has(spec.name) and moduleManager:GetStatus(spec.name).status == "initialised" then
						local enabled, err = moduleManager:Enable(spec.name)
						if not enabled and err then
							table.insert(self.startupErrors, spec.name .. ": " .. tostring(err))
						end
					end
				end
			end
		end

		local counts = moduleManager:Count()
		local total = #moduleManager:GetAll()
		local initialised = counts.initialised
		local failedNames = {}
		for _, record in ipairs(moduleManager:GetAll()) do
			if record.status == "error" then
				table.insert(failedNames, record.name)
			end
		end
		local summary = string.format(
			"Luhub %s startup: registered=%d, initialized=%d/%d, enabled=%d/%d, failed=%d (%s), unresolved errors=%d",
			self.version,
			total,
			initialised,
			total,
			counts.enabled,
			total,
			counts.error,
			#failedNames > 0 and table.concat(failedNames, ", ") or "none",
			#self.startupErrors
		)
		local success = #self.startupErrors == 0 and counts.error == 0
		if success then
			logger:Info(summary)
		else
			logger:Critical(summary, { failedModules = failedNames, unresolvedErrors = #self.startupErrors })
		end
		signals.StartupComplete:Fire(self.startupErrors)
		if config:Get("notifications.enabled") and #self.startupErrors > 0 then
			notifications:Warn("Startup warnings", #self.startupErrors .. " issue(s) recorded in Diagnostics")
		end
		return context, success, self.startupErrors
	end

	function self:Shutdown()
		if not self.context then
			return true
		end
		local context = self.context
		local shutdownErrors = {}
		if context.moduleManager then
			local failures = context.moduleManager:DestroyAll()
			for name, err in pairs(failures) do
				local message = string.format("module %s Destroy failed during shutdown: %s", name, tostring(err))
				table.insert(shutdownErrors, message)
				context.logger:Error(message, { module = name, stage = "Destroy", operation = "module.Destroy()" })
			end
		end
		if context.ui and type(context.ui.Destroy) == "function" then
			local ok, err = pcall(context.ui.Destroy, context.ui)
			if not ok then
				local message = "UI Destroy failed during shutdown: " .. tostring(err)
				table.insert(shutdownErrors, message)
				context.logger:Error(message, { stage = "Destroy", operation = "ui.Destroy()" })
			end
		end
		if context.signals then
			context.signals.Shutdown:Fire()
		end
		if context.cleanup then
			local cleanupOk, _, cleanupFailures = pcall(context.cleanup.CleanupAll, context.cleanup)
			if not cleanupOk then
				local message = "resource CleanupAll failed during shutdown: " .. tostring(_)
				table.insert(shutdownErrors, message)
				context.logger:Error(message, { stage = "Destroy", operation = "CleanupManager:CleanupAll()" })
			elseif type(cleanupFailures) == "table" and #cleanupFailures > 0 then
				for _, failure in ipairs(cleanupFailures) do
					local message = string.format(
						"resource cleanup failed during shutdown (%s/%s): %s",
						tostring(failure.module or "unknown module"),
						tostring(failure.kind or "resource"),
						tostring(failure.message or "cleanup failed")
					)
					table.insert(shutdownErrors, message)
					context.logger:Error(message, { stage = "Destroy", operation = "CleanupManager:CleanupAll()", failure = failure })
				end
			end
		end
		if context.events then
			context.events:DisconnectAll()
		end
		if context.config then
			local ok, result, err = pcall(context.config.Flush, context.config)
			if not ok or result == false then
				local message = "config Flush failed during shutdown: " .. tostring(not ok and result or err)
				table.insert(shutdownErrors, message)
				context.logger:Error(message, { stage = "Destroy", operation = "config.Flush()" })
			end
			local destroyOk, destroyErr = pcall(context.config.Destroy, context.config)
			if not destroyOk then
				local message = "config Destroy failed during shutdown: " .. tostring(destroyErr)
				table.insert(shutdownErrors, message)
				context.logger:Error(message, { stage = "Destroy", operation = "config.Destroy()" })
			end
		end
		if context.notifications then
			context.notifications:Destroy()
		end
		if context.errors then
			context.errors:Destroy()
		end
		self.started = false
		if #shutdownErrors > 0 then
			return false, shutdownErrors
		end
		return true
	end

	return self
end

return Bootstrap
