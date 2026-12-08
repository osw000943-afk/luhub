--[[============================================================================
  Luhub v6.0.0 — Standalone Entry Point
  ============================================================================
  Self-contained bootstrap for Roblox Studio (user-owned experiences).
  Place this LocalScript in StarterPlayer.StarterPlayerScripts or StarterGui.
  No Rojo required; all modules are resolved via script.Parent-relative paths.

  Usage:
    1. Copy the entire Luhub/ folder into your Roblox place.
    2. Ensure StandaloneMain.lua is a LocalScript under StarterPlayerScripts.
    3. Play the game — the Luhub menu opens automatically.

  Safety:
    - No remote-code execution, no executor APIs, no third-party game automation.
    - All features are informational UI only.
============================================================================--]]

local Luhub = {}

local function getService(name)
    if type(game) ~= "table" then return nil end
    local ok, service = pcall(function() return game:GetService(name) end)
    if ok then return service end
    return nil
end

Luhub.VERSION = "6.0.0"
Luhub.BUILD = "Blox Fruits"

local function requireRel(scriptObj, relPath)
    local parts = {}
    for part in string.gmatch(relPath, "[^%.]+") do table.insert(parts, part) end
    local node = scriptObj.Parent
    for i = 1, #parts do
        local found = node:FindFirstChild(parts[i])
        if not found then return nil, "module not found: " .. parts[i] end
        node = found
    end
    local ok, mod = pcall(require, node)
    if not ok then return nil, "require failed: " .. tostring(mod) end
    return mod
end

local Bootstrap
do
    local ok, m = pcall(requireRel, script, "Core.Bootstrap")
    if ok then Bootstrap = m else warn("Luhub: failed to load Core.Bootstrap: " .. tostring(m)) Bootstrap = nil end
end
local function buildUI(context)
    local ui = {}
    local ThemeManager = requireRel(script, "UI.ThemeManager")
    local Components   = requireRel(script, "UI.Components")
    local Animation    = requireRel(script, "UI.AnimationManager")
    local MobileAdapter= requireRel(script, "UI.MobileAdapter")
    local Window       = requireRel(script, "UI.Window")
    local Navigation   = requireRel(script, "UI.Navigation")
    local Toast        = requireRel(script, "UI.Toast")
    local Modal        = requireRel(script, "UI.Modal")
    local LoadingScreen= requireRel(script, "UI.LoadingScreen")
    if ThemeManager then ui.theme = ThemeManager.new(context) end
    if Components   then ui.components = Components.new(context) end
    if Animation    then ui.animation = Animation.new(context) end
    if MobileAdapter then ui.mobile = MobileAdapter.new(context) end
    if Window       then ui.window = Window.new(context) end
    local sidebarFrame = nil
    if ui.window and type(ui.window.GetSidebarFrame) == "function" then
        sidebarFrame = ui.window:GetSidebarFrame()
    end
    if Navigation and sidebarFrame then
        ui.navigation = Navigation.new(context, sidebarFrame)
    end
    local screenGui = nil
    if ui.window and type(ui.window.GetScreenGui) == "function" then
        screenGui = ui.window:GetScreenGui()
    end
    if Toast and screenGui then
        ui.toast = Toast.new(context, screenGui)
    end
    if Modal and screenGui then
        ui.modal = Modal.new(screenGui, {})
    end
    if LoadingScreen and screenGui then
        ui.loading = LoadingScreen.new(context, screenGui)
    end
    if ui.theme and ui.components and type(ui.theme.Subscribe) == "function" then
        ui.theme:Subscribe(function(name, themeTable)
            if type(ui.components.SetTheme) == "function" then
                pcall(ui.components.SetTheme, ui.components, themeTable)
            end
        end)
    end
    if ui.window then
        ui.window:SetTitle("Luhub")
        ui.window:SetVersion(Luhub.VERSION)
    end
    context.ui = ui
    return ui
end
local MODULE_SPECS = {
    { name = "Dashboard",        module = requireRel(script, "Modules.Dashboard.init"),        tabId = "dashboard",        priority = 10 },
    { name = "Home",             module = requireRel(script, "Modules.Home.init"),             tabId = "home",             priority = 20 },
    { name = "Farm",             module = requireRel(script, "Modules.Farm.init"),             tabId = "farm",             priority = 30 },
    { name = "Quest",            module = requireRel(script, "Modules.Quest.init"),            tabId = "quest",            priority = 40 },
    { name = "Sea",              module = requireRel(script, "Modules.Sea.init"),              tabId = "sea",              priority = 50 },
    { name = "PvP",              module = requireRel(script, "Modules.PvP.init"),              tabId = "pvp",              priority = 60 },
    { name = "Skills",           module = requireRel(script, "Modules.Skills.init"),           tabId = "skills",           priority = 70 },
    { name = "Weapons",          module = requireRel(script, "Modules.Weapons.init"),          tabId = "weapons",          priority = 80 },
    { name = "Fruits",           module = requireRel(script, "Modules.Fruits.init"),           tabId = "fruits",           priority = 90 },
    { name = "Visuals",          module = requireRel(script, "Modules.Visuals.init"),          tabId = "visuals",          priority = 100 },
    { name = "Performance",      module = requireRel(script, "Modules.Performance.init"),      tabId = "performance",      priority = 110 },
    { name = "Movement",         module = requireRel(script, "Modules.Movement.init"),         tabId = "movement",         priority = 120 },
    { name = "Server",           module = requireRel(script, "Modules.Server.init"),           tabId = "server",           priority = 130 },
    { name = "Profiles",         module = requireRel(script, "Modules.Settings.init"),         tabId = "profiles",         priority = 140 },
    { name = "Settings",         module = requireRel(script, "Modules.Settings.init"),         tabId = "settings",         priority = 150 },
    { name = "Diagnostics",      module = requireRel(script, "Modules.Diagnostics.init"),      tabId = "diagnostics",      priority = 160 },
}
local validSpecs = {}
for _, spec in ipairs(MODULE_SPECS) do
    if spec.module then
        table.insert(validSpecs, spec)
    else
        warn("Luhub: skipping module " .. spec.name .. " (failed to load)")
    end
end
function Luhub.start(options)
    options = options or {}
    local services = {}
    for _, name in ipairs({
        "HttpService", "RunService", "UserInputService", "TweenService",
        "Players", "Lighting", "GuiService", "ContentProvider", "TeleportService",
    }) do
        services[name] = getService(name)
    end
    services.workspace = game and game.Workspace or nil
    services.LocalPlayer = nil
    if services.Players then
        local ok, player = pcall(function() return services.Players.LocalPlayer end)
        if ok then services.LocalPlayer = player end
    end
    local Logger = requireRel(script, "Core.Logger")
    local logger = Logger.new("Luhub", {
        level = options.logLevel or Logger.Level.INFO,
        silent = options.silent == true,
    })
    local specsForBootstrap = {}
    for _, spec in ipairs(validSpecs) do
        local settings = {}
        if spec.dependencies then settings.dependencies = spec.dependencies end
        if spec.priority then settings.priority = spec.priority end
        table.insert(specsForBootstrap, {
            name = spec.name,
            module = spec.module,
            settings = settings,
        })
    end
    local function uiInit(context)
        buildUI(context)
        local window = context.ui and context.ui.window
        if window then
            local player = services.LocalPlayer
            if player then
                local ok, playerGui = pcall(function() return player.PlayerGui end)
                if ok and playerGui then
                    pcall(function() window:Mount(playerGui) end)
                end
            end
            window:Open()
        end
        if context.ui and context.ui.navigation and type(context.ui.navigation.Select) == "function" then
            pcall(context.ui.navigation.Select, context.ui.navigation, "dashboard")
        end
        if context.config and context.config.Get and context.config:Get("notifications.enabled") then
            pcall(context.notifications.Info, context.notifications, "Luhub " .. Luhub.VERSION, "Interface ready.")
        end
    end
    if not Bootstrap then
        error("Luhub: Core.Bootstrap could not be loaded")
    end
    local bootstrap = Bootstrap.new({
        modules = specsForBootstrap,
        uiInit = uiInit,
        http = services.HttpService or options.http,
        storage = options.storage,
        logLevel = options.logLevel,
        silent = options.silent,
        autoInitModules = options.autoInitModules ~= false,
        autoEnableModules = options.autoEnableModules ~= false,
    })
    local ok, context, errors = bootstrap:Start()
    return {
        context = context,
        ui = context and context.ui or nil,
        moduleManager = context and context.moduleManager or nil,
        bootstrap = bootstrap,
        config = context and context.config or nil,
        logger = logger,
        notifications = context and context.notifications or nil,
        version = Luhub.VERSION,
        startupErrors = errors,
        ok = ok,
    }
end
local function autoStart()
    if type(game) ~= "table" then return end
    local ok, result = pcall(Luhub.start, {})
    if not ok then warn("Luhub: startup failed: " .. tostring(result)) end
end
task.defer(autoStart)
return Luhub
