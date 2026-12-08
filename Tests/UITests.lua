-- Luhub v6 UI Tests
-- Tests: navigation, toggle state, slider state, modal, notification, mobile layout

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. tostring(msg)) end
end

local newSignal
do
    local function mk()
        local ls = {}
        return {
            Connect = function(self, fn) local e = {fn=fn, active=true}; table.insert(ls, e); return { Disconnect = function() e.active=false end, Connected=function() return e.active end } end,
            Fire = function(self, ...) for _, e in ipairs(table.move(ls,1,#ls,1,{})) do if e.active then pcall(e.fn,...) end end end,
            Count = function() return #ls end,
        }
    end
    newSignal = mk
end
local Instance = {}
Instance.new = function(className)
    local inst = {ClassName=className, Name=className, Parent=nil}
    local signals = {}; local children = {}
    setmetatable(inst, {__index = function(_,k) return signals[k] end,
        __newindex = function(t,k,v) if k=="Parent" and v and type(v._addChild)=="function" then v:_addChild(t) end; rawset(t,k,v) end})
    for _,n in ipairs({"MouseButton1Click","MouseButton1Down","Activated","InputBegan","InputChanged","InputEnded","Changed"}) do signals[n]=newSignal() end
    inst.FindFirstChild = function(self,n) for _,c in ipairs(children) do if c.Name==n then return c end end; return nil end
    inst.GetChildren = function(self) return table.move(children,1,#children,1,{}) end
    inst.Destroy = function(self) rawset(self,"Destroyed",true) end
    inst._addChild = function(self,c) table.insert(children,c) end
    return inst
end
local gameStub = { GetService = function(self, name) if name=="Players" then return {LocalPlayer=nil} end; if name=="TweenService" then return {Create=function() return {Play=function() end, Cancel=function() end} end} end; if name=="UserInputService" then return newSignal() end; return {} end, Workspace = {CurrentCamera={ViewportSize={X=1280,Y=800}}} }
game = gameStub
local taskStub = {delay=function(_,fn) if fn then pcall(fn) end return {} end, spawn=function(fn,...) pcall(fn,...) return {} end, wait=function() end, cancel=function() end}

local ROOT = "/workspaces/luhub"
local requireCache = {}
local moduleNodes = {}

local function hasModule(path)
    local sourcePath = ROOT .. "/" .. path:gsub("%.", "/")
    local file = io.open(sourcePath .. ".lua", "r")
    if file then file:close(); return true end
    file = io.open(sourcePath .. "/init.lua", "r")
    if file then file:close(); return true end
    return false
end

local function getModuleNode(path)
    if moduleNodes[path] then return moduleNodes[path] end
    local name = path:match("[^.]+$")
    local parentPath = path:match("^(.*)%.[^.]+$")
    local node = { Name = name, __path = path }
    moduleNodes[path] = node
    if parentPath then node.Parent = getModuleNode(parentPath) end
    setmetatable(node, { __index = function(_, key)
        local childPath = path .. "." .. tostring(key)
        if hasModule(childPath) then return getModuleNode(childPath) end
    end })
    return node
end

local function requirePath(modulePath)
    local normalizedPath = modulePath:gsub("\\", "/"):gsub("%.lua$", ""):gsub("/", ".")
    if requireCache[normalizedPath] then return requireCache[normalizedPath] end
    local relativePath = normalizedPath:gsub("%.", "/")
    local abs = ROOT .. "/" .. relativePath .. ".lua"
    local src = nil; local f = io.open(abs, "r")
    if f then src = f:read("*a"); f:close() end
    if not src then abs = ROOT .. "/" .. relativePath .. "/init.lua"; f = io.open(abs, "r"); if f then src = f:read("*a"); f:close() end end
    if not src then return nil end
    local chunk, err = (loadstring or load)(src, normalizedPath)
    if not chunk then return nil end
    local env = setmetatable({}, {__index = _G})
    env.Instance = Instance; env.UDim2 = {new=function() return {} end}; env.UDim = {new=function() return {} end}
    env.Vector2 = {new=function() return {} end}; env.TweenInfo = {new=function() return {} end}
    env.task = taskStub; env.game = gameStub; env.typeof = function() return nil end; env.os = os
    env.script = getModuleNode(normalizedPath)
    env.require = function(node)
        if type(node) ~= "table" or type(node.__path) ~= "string" then
            error("invalid test module reference")
        end
        return requirePath(node.__path)
    end
    setfenv(chunk, env)
    local ok, result = pcall(chunk)
    if not ok then return nil end
    requireCache[normalizedPath] = result
    return result
end

print("=== UI Tests ===")
local ThemeManager = requirePath("UI/ThemeManager.lua")
local theme = ThemeManager.new({})
check(#theme:GetThemes() == 4, "four themes registered")
check(theme:SetTheme("Midnight"), "set theme")
check(not theme:SetTheme("Nope"), "reject unknown theme")
theme:Destroy()

local Components = requirePath("UI/Components.lua")
local comps = Components.new({ ui = { theme = ThemeManager.new({}) } })
local parent = Instance.new("Frame")
local toggled = nil
local toggle = comps:Toggle(parent, { label = "T", value = false, onChange = function(v) toggled = v end })
check(toggle:GetState() == false, "toggle init false")
toggle:SetState(true)
check(toggle:GetState() == true and toggled == true, "toggle set+callback")
toggle:Destroy()

local val = 0
local slider = comps:Slider(parent, { label = "S", min = 0, max = 100, step = 10, value = 30, onChange = function(v) val = v end })
check(slider:GetValue() == 30, "slider init")
slider:SetValue(70)
check(slider:GetValue() == 70 and val == 70, "slider set+callback")
slider:SetValue(999)
check(slider:GetValue() == 100, "slider clamp")
slider:Destroy()

local dd = requirePath("UI/Dropdown") and comps:Dropdown(parent, { label = "D", items = {"A","B","C"}, value = "B" })
if dd then
    check(dd:GetValue() == "B", "dropdown init")
    dd:SetItems({"X","Y"})
    dd:SetValue("Y")
    check(dd:GetValue() == "Y", "dropdown set")
    dd:Destroy()
end
local clicked = false
local btn = comps:Button(parent, { text = "Go", callback = function() clicked = true end })
local sig = btn:GetInstance() and btn:GetInstance().MouseButton1Click
if sig then sig:Fire() end
check(clicked, "button callback")
btn:Destroy()
local prog = comps:Progress(parent, { label = "P", value = 0.5 })
prog:SetValue(0.25); check(prog:GetInstance() ~= nil, "progress created")
prog:Destroy()
comps:Destroy()

local Modal = requirePath("UI/Modal.lua")
local Toast = requirePath("UI/Toast.lua")
local LoadingScreen = requirePath("UI/LoadingScreen.lua")
local EventManager = requirePath("Core/EventManager.lua")
local events = EventManager.new({ logger = { silent = true, Warn=function() end, Info=function() end, Error=function() end } })
local nsig = newSignal()
local context = { ui = { theme = ThemeManager.new({}) }, signals = { NotificationShown = nsig, NotificationDismissed = nsig }, logger = { silent = true } }
local screenGui = Instance.new("ScreenGui")
local modal = Modal.new(screenGui, { title = "Del?", message = "Sure?", destructive = true, onConfirm = function() end, onCancel = function() end })
modal:Show(); check(modal:IsVisible(), "modal show")
modal:Hide(); check(not modal:IsVisible(), "modal hide")
modal:Destroy()
local toast = Toast.new(context, screenGui)
local id = toast:Show("Success", "Saved", "ok", 2)
check(type(id) == "number", "toast id")
check(toast:Show("Success", "Saved", "ok", 2) == id, "toast dedupe")
toast:Dismiss(id); check(toast:Count() == 0, "toast dismiss")
toast:Show("Error", "Bad", "x", 3); toast:Clear(); check(toast:Count() == 0, "toast clear")
toast:Destroy()
local loading = LoadingScreen.new(context, screenGui)
loading:SetProgress(0.5); loading:SetMessage("hi")
check(loading:IsVisible(), "loading show")
loading:Hide(); check(not loading:IsVisible(), "loading hide")
loading:Show(); loading:Destroy()

local MobileAdapter = requirePath("UI/MobileAdapter.lua")
local camera = { ViewportSize = { X = 1280, Y = 800 } }
local services = { GuiService = {}, workspace = { CurrentCamera = camera } }
local mobile = MobileAdapter.new({ services = services })
check(mobile:GetLayout() == "desktop", "desktop layout")
camera.ViewportSize = { X = 600, Y = 900 }; mobile:Update()
check(mobile:IsMobile() and mobile:IsPortrait(), "portrait mobile")
mobile:Destroy()

local Navigation = requirePath("UI/Navigation.lua")
local Window = requirePath("UI/Window.lua")
local context2 = {
    services = {
        UserInputService = {
            InputBegan = newSignal(),
            InputChanged = newSignal(),
            InputEnded = newSignal(),
            TouchEnabled = true,
        },
        Players = { LocalPlayer = nil },
        TweenService = { Create = function() return { Play = function() end, Cancel = function() end } end },
        workspace = { CurrentCamera = { ViewportSize = { X = 667, Y = 375 } } },
        GuiService = {},
    },
    ui = { theme = ThemeManager.new({}), window = nil },
    config = { Get = function() return "" end, Subscribe = function() return { Disconnect = function() end } end },
    cleanup = { TrackInstance = function() end, TrackConnection = function() end },
    notifications = {},
}
context2.ui.mobile = MobileAdapter.new({ services = context2.services })
context2.ui.window = Window.new(context2)
check(context2.ui.window.width <= 667 and context2.ui.window.height <= 375, "mobile window fits viewport")
local mounted, mountError = context2.ui.window:Mount()
check(not mounted and mountError == "PlayerGui parent is unavailable", "mount reports missing parent")
local playerGui = Instance.new("PlayerGui")
mounted = context2.ui.window:Mount(playerGui)
check(mounted == true and context2.ui.window:GetScreenGui().Parent == playerGui, "window mounts into PlayerGui")
check(context2.ui.window:GetScreenGui().DisplayOrder == 10, "ScreenGui uses DisplayOrder")
check(context2.ui.window:Open() == true and context2.ui.window:GetScreenGui().Enabled == true, "window opens after mount")
local nav = Navigation.new(context2, context2.ui.window:GetSidebarFrame())
local tabs = nav:GetTabs()
check(#tabs == 16, "16 navigation tabs")
local dashboardButton = nav.sidebar and nav.sidebar.items.dashboard and nav.sidebar.items.dashboard.button
if dashboardButton and dashboardButton.MouseButton1Click then
    dashboardButton.MouseButton1Click:Fire()
end
check(nav:GetSelected() == "dashboard", "dashboard button selects tab")
check(nav:Select("farm"), "select farm")
check(nav:GetSelected() == "farm", "selected farm")
check(not nav:Select("nope"), "reject unknown tab")
nav:Destroy()
context2.ui.window:Destroy()
context2.ui.mobile:Destroy()
print("\nUI TESTS passed=" .. passed .. " failed=" .. failed)
os.exit(failed > 0 and 1 or 0)
