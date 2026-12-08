-- Luhub v6 Module Lifecycle Tests
-- Tests: registration, duplicate init, enable/disable, cleanup, error handling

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
			Connect = function(self, fn)
				local e = {fn=fn, active=true}; table.insert(ls, e)
				return { Disconnect = function() e.active=false end, Connected=function() return e.active end }
			end,
			Fire = function(self, ...)
				for _, e in ipairs(table.move(ls,1,#ls,1,{})) do if e.active then pcall(e.fn,...) end end
			end,
			Count = function() return #ls end,
		}
	end
	newSignal = mk
end

local Instance = {}
Instance.new = function(className)
	local inst = {ClassName=className, Name=className, Parent=nil}
	local signals = {}
	local children = {}
	setmetatable(inst, {__index = function(_,k) return signals[k] end,
		__newindex = function(t,k,v)
			if k=="Parent" and v and type(v._addChild)=="function" then v:_addChild(t) end
			rawset(t,k,v) end})
	for _,n in ipairs({"MouseButton1Click","MouseButton1Down","Activated","InputBegan","InputChanged","InputEnded","Changed"}) do
		signals[n]=newSignal()
	end
	inst.FindFirstChild = function(self,n)
		for _,c in ipairs(children) do if c.Name==n then return c end end; return nil
	end
	inst.GetChildren = function(self) return table.move(children,1,#children,1,{}) end
	inst.Destroy = function(self) rawset(self,"Destroyed",true) end
	inst._addChild = function(self,c) table.insert(children,c) end
	return inst
end

local taskStub = {delay=function(_,fn) if fn then pcall(fn) end return {} end,
    spawn=function(fn,...) pcall(fn,...) return {} end, wait=function() end, cancel=function() end}
local gameStub = {
    GetService = function(self, name)
        if name=="Players" then return {LocalPlayer=nil} end
        if name=="RunService" then return {} end
        if name=="TweenService" then return {Create=function() return {Play=function() end, Cancel=function() end} end} end
        if name=="UserInputService" then return newSignal() end
        if name=="Lighting" then return {} end
        if name=="GuiService" then return {} end
        if name=="ContentProvider" then return {} end
        if name=="TeleportService" then return {} end
        return {}
    end,
    Workspace = {CurrentCamera={ViewportSize={X=1280,Y=800}}},
}
game = gameStub
local ROOT = "/workspaces/luhub"
local requireCache = {}
local function requirePath(modulePath)
    if requireCache[modulePath] then return requireCache[modulePath] end
    local abs = ROOT .. "/" .. modulePath:gsub("%.","/") .. ".lua"
    local src = nil
    local f = io.open(abs, "r")
    if f then src = f:read("*a"); f:close() end
    if not src then
        abs = ROOT .. "/" .. modulePath:gsub("%.","/") .. "/init.lua"
        f = io.open(abs, "r")
        if f then src = f:read("*a"); f:close() end
    end
    check(src ~= nil, "module found: " .. modulePath)
    if not src then return nil end
    local chunk, err = loadstring(src, modulePath)
    check(chunk ~= nil, "parse: " .. modulePath .. (err and (" :: " .. tostring(err)) or ""))
    if not chunk then return nil end
    local env = setmetatable({}, {__index = _G})
    env.Instance = Instance; env.UDim2 = {new=function() return {} end}; env.UDim = {new=function() return {} end}
    env.Vector2 = {new=function() return {} end}; env.TweenInfo = {new=function() return {} end}
    env.task = taskStub; env.game = gameStub
    env.typeof = function() return nil end; env.os = os
    setfenv(chunk, env)
    local ok, result = pcall(chunk)
    check(ok, "exec: " .. modulePath .. (result and (" :: " .. tostring(result)) or ""))
    if not ok then return nil end
    requireCache[modulePath] = result
    return result
end
local loadedScripts = {}
local function runModule(absPath)
    if loadedScripts[absPath] then return loadedScripts[absPath] end
    local proxy = {Parent = nil}
    local chain = {}
    local cur = absPath
    while true do
        table.insert(chain, cur)
        local d = cur:match("(.*)/[^/]+$")
        if not d or d==cur then break end
        cur = d
    end
    local proxies = {}
    for _, p in ipairs(chain) do
        local inst = Instance.new("Folder"); inst.Name = p:match("([^/]+)$")
        proxies[p] = inst
    end
    for i = 1, #chain-1 do proxies[chain[i]].Parent = proxies[chain[i+1]] end
    proxy = proxies[absPath]
    loadedScripts[absPath] = proxy
    local src = nil
    local f = io.open(absPath, "r")
    if f then src = f:read("*a"); f:close() end
    if src then
        local chunk, err = loadstring(src, absPath)
        if chunk then
            local env = setmetatable({}, {__index=_G})
            env.Instance = Instance; env.UDim2 = {new=function() return {} end}; env.UDim = {new=function() return {} end}
            env.Vector2 = {new=function() return {} end}; env.TweenInfo = {new=function() return {} end}
            env.task = taskStub; env.game = gameStub
            env.typeof = function() return nil end; env.os = os
            env.script = proxy
            env.require = function(mod)
                if type(mod)=="table" then
                    for p, pr in pairs(loadedScripts) do if pr==mod then return requirePath(p:gsub("/init.lua$","")) end end
                    return nil
                end
                return requirePath(mod)
            end
            setfenv(chunk, env)
            local ok, res = pcall(chunk)
            if not ok then print("EXEC ERR " .. absPath .. ": " .. tostring(res)) end
            loadedScripts[absPath] = res
            return res
        end
    end
    loadedScripts[absPath] = nil
    return nil
end
local function loadMod(relPath)
    return runModule(ROOT .. "/" .. relPath)
end
print("=== Module Lifecycle Tests ===")
local ModuleManager = loadMod("Core/ModuleManager.lua")
local Logger = loadMod("Core/Logger.lua")
local CleanupManager = loadMod("Core/CleanupManager.lua")
local EventManager = loadMod("Core/EventManager.lua")
local logger = Logger.new("Test", { silent = true })
local cleanup = CleanupManager.new({ logger = logger })
local events = EventManager.new({ logger = logger })
local mm = ModuleManager.new({ logger = logger, events = events, cleanup = cleanup, context = {} })
local calls = {}
local mod = {
    Init = function(ctx) calls.init = (calls.init or 0) + 1; return true end,
    Enable = function() calls.enable = (calls.enable or 0) + 1; return true end,
    Disable = function() calls.disable = (calls.disable or 0) + 1; return true end,
    Destroy = function() calls.destroy = (calls.destroy or 0) + 1; return true end,
    GetStatus = function() return { enabled = calls.enable > 0 } end,
}
local ok = mm:Register("M1", mod)
check(ok, "register module")
ok = mm:Register("M1", mod)
check(not ok, "prevent duplicate registration")
local missing = mm:Register("M2", { Init = function() end })
check(not missing, "reject module missing lifecycle methods")
ok = mm:Init("M1")
check(ok, "init module")
ok = mm:Init("M1")
check(not ok, "prevent duplicate initialization")
ok = mm:Init("Nope")
check(not ok, "init unregistered module fails")
ok = mm:Enable("M1")
check(ok, "enable module")
ok = mm:Enable("M1")
check(ok, "re-enable idempotent")
ok = mm:Disable("M1")
check(ok, "disable module")
ok = mm:Destroy("M1")
check(ok, "destroy module")
ok = mm:Destroy("M1")
check(ok, "destroy idempotent")
check(mm:Has("M1"), "module still registered after destroy")
check(mm:GetStatus("M1").destroyed, "status destroyed")
local badMod = { Init = function() error("init boom") end, Enable=function() end, Disable=function() end, Destroy=function() end, GetStatus=function() return {} end }
ok = mm:Register("BadMod", badMod)
check(ok, "register bad module")
ok = mm:Init("BadMod")
check(not ok, "init failing module returns false")
check(mm:GetStatus("BadMod").status == "error", "failed module in error state")
local all = mm:GetAll()
check(type(all) == "table" and #all >= 1, "GetAll returns modules")
local Quest = loadMod("Modules/Quest/init.lua")
check(type(Quest) == "table" and type(Quest.Init) == "function", "Quest module has Init")
check(type(Quest.Enable) == "function", "Quest module has Enable")
check(type(Quest.Disable) == "function", "Quest module has Disable")
check(type(Quest.Destroy) == "function", "Quest module has Destroy")
check(type(Quest.GetStatus) == "function", "Quest module has GetStatus")
local moduleFolders = {"Dashboard","Home","Farm","Quest","Sea","PvP","Skills","Weapons","Fruits","Visuals","Performance","Movement","Server","Settings","Diagnostics"}
for _, folder in ipairs(moduleFolders) do
    local m = loadMod("Modules/" .. folder .. "/init.lua")
    local hasAll = type(m) == "table" and type(m.Init)=="function" and type(m.Enable)=="function"
        and type(m.Disable)=="function" and type(m.Destroy)=="function" and type(m.GetStatus)=="function"
    check(hasAll, folder .. " implements full lifecycle")
end
print("\nMODULE TESTS passed=" .. passed .. " failed=" .. failed)

os.exit(failed > 0 and 1 or 0)
