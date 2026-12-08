local ConfigManager = require(script.Parent.Parent.Core.ConfigManager)
local Logger = require(script.Parent.Parent.Core.Logger)
local HttpService = game:GetService("HttpService")

local passed, failed = 0, 0
local function check(condition, message)
	if condition then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. tostring(message))
	end
end

local storage = { data = nil }
function storage:Read()
	return self.data
end
function storage:Write(value)
	self.data = value
	return true
end

local defaults = { version = 6, ui = { theme = "Purple Premium", scale = 1 }, settings = { logLevel = "INFO" } }
local schema = {
	["ui.theme"] = { type = "string" },
	["ui.scale"] = { type = "number", min = 0.6, max = 1.8 },
}
local function createConfig()
	return ConfigManager.new({
		logger = Logger.new("ConfigTests", { silent = true }),
		http = HttpService,
		storage = storage,
		defaults = defaults,
		schema = schema,
		version = 6,
	})
end

local config = createConfig()
check(config:Load(), "load config")
check(config:Get("ui.theme") == "Purple Premium", "default value")
config:Set("ui.theme", "Midnight")
check(config:Get("ui.theme") == "Midnight", "set value")
check(config:Flush(), "persist config")

local reloaded = createConfig()
check(reloaded:Load(), "reload persisted config")
check(reloaded:Get("ui.theme") == "Midnight", "persisted value")

storage.data = "{ invalid json"
local invalid = createConfig()
check(not invalid:Load(), "report invalid JSON")
storage.data = "{\"version\": 6, \"ui\": {}}"
local missing = createConfig()
check(missing:Load(), "load partial config")
check(missing:Get("ui.theme") == "Purple Premium", "fill omitted values from defaults")

local payload = config:Export()
check(type(payload) == "string", "export JSON")
local imported = createConfig()
check(imported:Import(payload, { save = false }), "import valid JSON")

for _, instance in ipairs({ config, reloaded, invalid, missing, imported }) do
	instance:Destroy()
end
print(string.format("CONFIG TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Config tests failed")
