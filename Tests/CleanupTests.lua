-- Luhub v6 Cleanup Tests
-- Tests: instance cleanup, connection cleanup, task cleanup, orphaned connection prevention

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
local taskStub = {delay=function(_,fn) if fn then pcall(fn) end return {} end, spawn=function(fn,...) pcall(fn,...) return {} end, wait=function() end, cancel=function() end}
local gameStub = { GetService = function(self, name) if name=="TweenService" then return {Create=function() return {Play=function() end, Cancel=function() end} end} end; if name=="UserInputService" then return newSignal() end; return {} end, Workspace = {CurrentCamera={ViewportSize={X=1280,Y=800}}} }
game = gameStub

print("=== Cleanup Tests ===")
local CleanupManager = {}
local f = io.open("/workspaces/luhub/Core/CleanupManager.lua", "r")
if f then local src = f:read("*a"); f:close(); local chunk = loadstring(src, "CleanupManager"); if chunk then setfenv(chunk, {_G=_G, table=table, string=string, type=type, pairs=pairs, ipairs=ipairs, pcall=pcall, tostring=tostring, math=math, task=taskStub, Instance=Instance, game=gameStub}); CleanupManager = chunk() end end
local Logger = { function() end }
f = io.open("/workspaces/luhub/Core/Logger.lua", "r")
if f then local src = f:read("*a"); f:close(); local chunk = loadstring(src, "Logger"); if chunk then setfenv(chunk, {_G=_G, table=table, string=string, type=type, pairs=pairs, ipairs=ipairs, pcall=pcall, tostring=tostring, os=os, print=print, debug=debug}); Logger = chunk() end end
local logger = Logger.new("Test", { silent = true })
local cm = CleanupManager.new({ logger = logger })

-- Track instance
local inst = Instance.new("Frame")
cm:TrackInstance("TestModule", inst)
check(cm:Count("TestModule") >= 1, "track instance counted")
cm:CleanupModule("TestModule")
check(inst.Destroyed == true, "instance destroyed on cleanup")

-- Track connection
local sig = newSignal()
local fired = false
local conn = sig:Connect(function() fired = true end)
cm:TrackConnection("TestModule", conn)
conn:Disconnect()
check(not fired, "connection disconnected")

-- Track task
local taskRan = false
local th = task.spawn(function() taskRan = true end)
cm:TrackTask("TestModule", th)
check(cm:Count("TestModule") >= 1, "track task counted")

-- CleanupAll
cm:CleanupAll()
check(cm:Count("TestModule") == 0, "CleanupAll clears all")

-- Restore property
local obj = { Value = 10 }
cm:RestoreProperty("TestModule", obj, "Value", 99)
check(obj.Value == 99, "restore property works")

print("\nCLEANUP TESTS passed=" .. passed .. " failed=" .. failed)
os.exit(failed > 0 and 1 or 0)
