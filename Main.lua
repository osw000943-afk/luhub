local Bootstrap = require(script.Parent.Core.Bootstrap)
-- UI
local ThemeManager = require(script.Parent.UI.ThemeManager)
local Components = require(script.Parent.UI.Components)
local AnimationManager = require(script.Parent.UI.AnimationManager)
local AssetManager = require(script.Parent.UI.AssetManager)
local MobileAdapter = require(script.Parent.UI.MobileAdapter)
local Window = require(script.Parent.UI.Window)
local Navigation = require(script.Parent.UI.Navigation)
local Toast = require(script.Parent.UI.Toast)
local Modal = require(script.Parent.UI.Modal)
local LoadingScreen = require(script.Parent.UI.LoadingScreen)

-- Feature modules
local Dashboard = require(script.Parent.Modules.Dashboard.init)
local Home = require(script.Parent.Modules.Home.init)
local Farm = require(script.Parent.Modules.Farm.init)
local Quest = require(script.Parent.Modules.Quest.init)
local Sea = require(script.Parent.Modules.Sea.init)
local PvP = require(script.Parent.Modules.PvP.init)
local Skills = require(script.Parent.Modules.Skills.init)
local Weapons = require(script.Parent.Modules.Weapons.init)
local Fruits = require(script.Parent.Modules.Fruits.init)
local Visuals = require(script.Parent.Modules.Visuals.init)
local Performance = require(script.Parent.Modules.Performance.init)
local Movement = require(script.Parent.Modules.Movement.init)
local Server = require(script.Parent.Modules.Server.init)
local Settings = require(script.Parent.Modules.Settings.init)
local Diagnostics = require(script.Parent.Modules.Diagnostics.init)

local VERSION = "6.0.1"

local function getService(name)
	local ok, service = pcall(function()
		return game:GetService(name)
	end)
	if ok then
		return service
	end
	return nil
end

local Luhub = {}
Luhub.VERSION = VERSION

function Luhub.buildUI(context)
	if type(context) ~= "table" then
		error("UI startup requires the shared application context")
	end
	if type(context.ui) ~= "table" then
		error("UI startup requires context.ui to be initialized by Bootstrap")
	end
	local ui = context.ui
	ui.assetStatus = ui.assetStatus or {}
	if ui.window ~= nil then
		if ui.ready == true and ui.status == "ready" then
			return ui
		end
		error("UI construction already started but did not reach ready state")
	end
	ui.status = "building"
	ui.ready = false

	local function destroy(name, value)
		if type(value) == "table" and type(value.Destroy) == "function" then
			local ok, err = pcall(value.Destroy, value)
			return ok, err
		end
		return true
	end

	function ui:Destroy()
		if self.status == "destroyed" then
			return true
		end
		self.ready = false
		local failures = {}
		if self.themeSubscription and type(self.themeSubscription.Disconnect) == "function" then
			local ok, err = pcall(self.themeSubscription.Disconnect, self.themeSubscription)
			if not ok then table.insert(failures, "theme subscription: " .. tostring(err)) end
		end
		self.themeSubscription = nil
		for _, resource in ipairs({
			{ "navigation", self.navigation },
			{ "toast", self.toast },
			{ "modal", self.modal },
			{ "loading", self.loading },
			{ "animation", self.animation },
			{ "mobile", self.mobile },
			{ "window", self.window },
			{ "components", self.components },
			{ "assetManager", self.assetManager },
			{ "theme", self.theme },
		}) do
			local ok, err = destroy(resource[1], resource[2])
			if not ok then
				table.insert(failures, resource[1] .. ": " .. tostring(err))
			end
		end
		self.status = "destroyed"
		if #failures > 0 then
			error("UI cleanup failed: " .. table.concat(failures, "; "))
		end
		return true
	end

	local theme = ThemeManager.new(context)
	ui.theme = theme

	local components = Components.new(context)
	ui.components = components
	ui.toggle = function(parent, opts)
		return components:Toggle(parent, opts)
	end
	ui.slider = function(parent, opts)
		return components:Slider(parent, opts)
	end
	ui.dropdown = function(parent, opts)
		return components:Dropdown(parent, opts)
	end
	ui.searchBar = function(parent, opts)
		return components:SearchBar(parent, opts)
	end

	local animation = AnimationManager.new(context)
	ui.animation = animation

	local assetManager = AssetManager.new(context)
	ui.assetManager = assetManager

	local mobile = MobileAdapter.new(context)
	ui.mobile = mobile

	local window = Window.new(context)
	ui.window = window
	ui.contentFrames = window:GetContentFrames()

	local sidebarFrame = type(window.GetSidebarFrame) == "function" and window:GetSidebarFrame() or nil
	local navigation = Navigation.new(context, sidebarFrame)
	ui.navigation = navigation

	local screenGui = type(window.GetScreenGui) == "function" and window:GetScreenGui() or nil
	local toast = Toast.new(context, screenGui)
	ui.toast = toast

	local modal = Modal.new(screenGui, {})
	ui.modal = modal

	local loading = LoadingScreen.new(context, screenGui)
	ui.loading = loading

	ui.themeSubscription = theme:Subscribe(function(name, themeTable)
		if type(components.SetTheme) == "function" then
			pcall(components.SetTheme, components, themeTable)
		end
	end)

	window:SetTitle("Luhub")
	window:SetVersion(VERSION)

	return ui
end

local MODULE_SPECS = {
	{ name = "Dashboard", module = Dashboard, tabId = "dashboard", priority = 10, convention = "static" },
	{ name = "Home", module = Home, tabId = "home", priority = 20 },
	{ name = "Farm", module = Farm, tabId = "farm", priority = 30, convention = "static" },
	{ name = "Quest", module = Quest, tabId = "quest", priority = 40 },
	{ name = "Sea", module = Sea, tabId = "sea", priority = 50 },
	{ name = "PvP", module = PvP, tabId = "pvp", priority = 60, convention = "static" },
	{ name = "Skills", module = Skills, tabId = "skills", priority = 70, convention = "static" },
	{ name = "Weapons", module = Weapons, tabId = "weapons", priority = 80 },
	{ name = "Fruits", module = Fruits, tabId = "fruits", priority = 90 },
	{ name = "Visuals", module = Visuals, tabId = "visuals", priority = 100, convention = "static" },
	{ name = "Performance", module = Performance, tabId = "performance", priority = 110 },
	{ name = "Movement", module = Movement, tabId = "movement", priority = 120 },
	{ name = "Server", module = Server, tabId = "server", priority = 130 },
	{ name = "Profiles", module = Settings, tabId = "profiles", priority = 140 },
	{ name = "Settings", module = Settings, tabId = "settings", priority = 150 },
	{ name = "Diagnostics", module = Diagnostics, tabId = "diagnostics", priority = 160 },
}

local function asLifecycleModule(module, name, convention)
	if type(module) ~= "table" then
		return module
	end

	if type(module.new) ~= "function" then
		if convention ~= "static" then
			return module
		end
		return {
			Init = function(_, context) return module.Init(context) end,
			Enable = function() return module.Enable() end,
			Disable = function() return module.Disable() end,
			Destroy = function() return module.Destroy() end,
			GetStatus = function() return module.GetStatus() end,
		}
	end

	local instance
	local adapter = {}
	function adapter:Init(context)
		if instance == nil then
			instance = module.new(context)
			if type(instance) ~= "table" then
				instance = nil
				return false, name .. " constructor did not return a module"
			end
		end
		for _, method in ipairs({ "Init", "Enable", "Disable", "Destroy", "GetStatus" }) do
			if type(instance[method]) ~= "function" then
				instance = nil
				return false, name .. " instance is missing " .. method .. "()"
			end
		end
		return instance:Init(context)
	end
	function adapter:Enable(...)
		if not instance then return false, name .. " is not initialized" end
		return instance:Enable(...)
	end
	function adapter:Disable(...)
		if not instance then return false, name .. " is not initialized" end
		return instance:Disable(...)
	end
	function adapter:Destroy(...)
		if not instance then return true end
		return instance:Destroy(...)
	end
	function adapter:GetStatus()
		if not instance then
			return { name = name, initialised = false, enabled = false, destroyed = false }
		end
		return instance:GetStatus()
	end
	return adapter
end

function Luhub.start(options)
	options = options or {}

	local services = {}
	local serviceNames = {
		"HttpService", "RunService", "UserInputService", "TweenService",
		"Players", "Lighting", "GuiService", "ContentProvider", "TeleportService",
	}
	for _, name in ipairs(serviceNames) do
		local injected = options.services
		services[name] = type(injected) == "table" and injected[name] or getService(name)
	end
	local injected = options.services
	services.workspace = type(injected) == "table" and injected.workspace or (game and game.Workspace or nil)
	services.LocalPlayer = type(injected) == "table" and injected.LocalPlayer or nil
	if services.LocalPlayer == nil and services.Players then
		local ok, player = pcall(function()
			return services.Players.LocalPlayer
		end)
		if ok then
			services.LocalPlayer = player
		end
	end

	local moduleSpecs = options.modules or MODULE_SPECS

	local specsForBootstrap = {}
	for _, spec in ipairs(moduleSpecs) do
		local settings = {}
		if spec.dependencies then settings.dependencies = spec.dependencies end
		if spec.priority then settings.priority = spec.priority end
		settings.tabId = spec.tabId
		settings.requiresUI = spec.requiresUI ~= false
		settings.required = spec.required ~= false
		table.insert(specsForBootstrap, {
			name = spec.name,
			module = asLifecycleModule(spec.module, spec.name, spec.convention),
			settings = settings,
		})
	end

	local function uiInit(context)
		Luhub.buildUI(context)

		local window = context.ui.window
		if window == nil then
			error("UI startup failed: Window could not be created")
		end
		local player = services.LocalPlayer or (context.services and context.services.LocalPlayer)
		if player == nil then
			error("UI startup failed: LocalPlayer is unavailable; run from a LocalScript")
		end
		local ok, playerGui = pcall(function()
			return player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10)
		end)
		if not ok or playerGui == nil then
			error("UI startup failed: PlayerGui is unavailable")
		end
		local mounted, mountError = window:Mount(playerGui)
		if not mounted then
			error("UI startup failed: " .. tostring(mountError))
		end

		if not window:Open() then
			error("UI startup failed: Window could not be opened")
		end

		local navigation = context.ui.navigation
		if type(navigation) ~= "table" or type(navigation.Select) ~= "function" then
			error("UI startup failed: Navigation could not be created")
		end
		local framesReady, frameError = window:PrepareContentFrames(Navigation.TabIds)
		if not framesReady then
			error("UI startup failed while preparing content frames: " .. tostring(frameError))
		end
		if context.ui.contentFrames ~= window:GetContentFrames() then
			error("UI startup failed: content frame registry is not owned by Window")
		end
		local selected = navigation:Select("dashboard")
		if not selected then
			error("UI startup failed: dashboard navigation could not be selected")
		end
		if window:IsReady() ~= true then
			error("UI startup failed: Window is not ready after mount and content-frame preparation")
		end
		context.ui.status = "ready"
		context.ui.ready = true

		if context.config and context.config.Get and context.config:Get("notifications.enabled") then
			pcall(context.notifications.Info, context.notifications, "Luhub " .. VERSION, "Interface ready.")
		end
	end

	local bootstrap = Bootstrap.new({
		modules = specsForBootstrap,
		uiInit = uiInit,
		http = services.HttpService or options.http,
		services = options.services,
		storage = options.storage,
		logLevel = options.logLevel,
		silent = options.silent,
		autoInitModules = options.autoInitModules ~= false,
		autoEnableModules = options.autoEnableModules ~= false,
	})

	local context, ok, errors = bootstrap:Start()
	if context and context.ui and context.ui.window and type(context.ui.window.SetStatus) == "function" then
		context.ui.window:SetStatus(ok and "Ready" or "Issues")
	end
	if context and context.ui and context.ui.loading and type(context.ui.loading.Hide) == "function" then
		context.ui.loading:Hide()
	end

	return {
		context = context,
		ui = context and context.ui or nil,
		moduleManager = context and context.moduleManager or nil,
		bootstrap = bootstrap,
		config = context and context.config or nil,
		logger = context and context.logger or nil,
		notifications = context and context.notifications or nil,
		version = VERSION,
		startupErrors = errors,
		ok = ok,
	}
end

return Luhub
