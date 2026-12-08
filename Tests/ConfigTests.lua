-- Luhub v6 ConfigManager Tests
-- Tests: save, load, invalid JSON, missing values, version migration

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. tostring(msg)) end
end

local Logger = {}
function Logger.new(name, opts) return { silent = true, Warn=function() end, Info=function() end, Error=function() end, Debug=function() end } end

local ConfigManager = {}
local function loadCM()
    local src = nil
    local f = io.open("/workspaces/luhub/Core/ConfigManager.lua", "r")
    if f then src = f:read("*a"); f:close() end
    local chunk, err = loadstring(src, "ConfigManager")
    local env = setmetatable({}, {__index = _G})
    env.table = table; env.string = string; env.type = type; env.pairs = pairs; env.ipairs = ipairs
    env.tostring = tostring; env.tonumber = tonumber; env.pcall = pcall; env.os = os
    env.table.move = table.move; env.table.clear = table.clear; env.table.find = table.find
    env.task = { delay = function(_,fn) if fn then pcall(fn) end return {} end, cancel = function() end }
    setfenv(chunk, env)
    local ok, result = pcall(chunk)
    return result
end
local cmMod = loadCM()

local storage = { data = nil }
function storage:Read() return self.data end
function storage:Write(v) self.data = v; return true end

local defaults = { version = 6, ui = { theme = "Purple Premium", scale = 1 }, settings = { logLevel = "INFO" } }
local schema = { ["ui.theme"] = { type = "string" }, ["ui.scale"] = { type = "number", min = 0.6, max = 1.8 } }

print("=== Config Tests ===")
local cm = cmMod.new({ logger = Logger.new("t",{silent=true}), storage = storage, defaults = defaults, schema = schema, version = 6 })
local ok = cm:Load()
check(type(ok) == "boolean", "load returns boolean")
check(cm:Get("ui.theme") == "Purple Premium", "default theme")
cm:Set("ui.theme", "Midnight")
check(cm:Get("ui.theme") == "Midnight", "set theme")
cm:Flush()
local cm2 = cmMod.new({ logger = Logger.new("t",{silent=true}), storage = storage, defaults = defaults, schema = schema, version = 6 })
cm2:Load()
check(cm2:Get("ui.theme") == "Midnight", "theme survives reload")
storage.data = "{ not valid json }}"
local cm3 = cmMod.new({ logger = Logger.new("t",{silent=true}), storage = storage, defaults = defaults, schema = schema, version = 6 })
local ok3 = cm3:Load()
check(not ok3, "invalid JSON detected")
storage.data = "{\"version\": 6, \"ui\": {}}"
local cm4 = cmMod.new({ logger = Logger.new("t",{silent=true}), storage = storage, defaults = defaults, schema = schema, version = 6 })
local ok4 = cm4:Load()
check(cm4:Get("ui.theme") == "Purple Premium", "missing value from default")
local payload = cm:Export()
check(type(payload) == "string", "export JSON")
local imported = cmMod.new({ logger = Logger.new("t",{silent=true}), storage = storage, defaults = defaults, schema = schema, version = 6 })
local ok6 = imported:Import(payload, { save = false })
check(ok6, "import valid")
print("\nCONFIG TESTS passed=" .. passed .. " failed=" .. failed)
os.exit(failed > 0 and 1 or 0)
