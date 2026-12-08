local ModuleManager = require(script.Parent.Parent.Core.ModuleManager)
local Logger = require(script.Parent.Parent.Core.Logger)

local passed, failed = 0, 0
local function check(condition, message)
	if condition then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. tostring(message))
	end
end

local logger = Logger.new("ModuleTests", { silent = true })
local calls = {}
local module = {
	Init = function(_, context)
		calls.init = (calls.init or 0) + 1
		calls.context = context
		return true
	end,
	Enable = function()
		calls.enable = (calls.enable or 0) + 1
		return true
	end,
	Disable = function()
		calls.disable = (calls.disable or 0) + 1
		return true
	end,
	Destroy = function()
		calls.destroy = (calls.destroy or 0) + 1
		return true
	end,
	GetStatus = function()
		return { enabled = calls.enable ~= nil }
	end,
}

local context = {}
local manager = ModuleManager.new({ logger = logger, context = context })
check(manager:Register("Lifecycle", module), "register module")
check(not manager:Register("Lifecycle", module), "reject duplicate registration")
check(not manager:Register("Incomplete", { Init = function() end }), "reject incomplete interface")
check(manager:Init("Lifecycle", context), "initialize module")
check(manager:Init("Lifecycle", context), "repeated initialization is idempotent")
check(calls.init == 1 and calls.context == context, "same context passed exactly once")
check(manager:Enable("Lifecycle"), "enable initialized module")
check(manager:Enable("Lifecycle") and calls.enable == 1, "repeated enable is idempotent")
check(manager:Disable("Lifecycle") and calls.disable == 1, "disable module")
check(manager:Disable("Lifecycle") and calls.disable == 1, "repeated disable is idempotent")
check(manager:Enable("Lifecycle") and calls.enable == 2, "enable after disable")
check(manager:Destroy("Lifecycle") and calls.disable == 2 and calls.destroy == 1, "Destroy disables before releasing module")
check(manager:Destroy("Lifecycle") and calls.destroy == 1, "repeated destroy is idempotent")

local enableCalls = 0
local failedModule = {
	Init = function() error("intentional init failure") end,
	Enable = function() enableCalls += 1; return true end,
	Disable = function() return true end,
	Destroy = function() return true end,
	GetStatus = function() return {} end,
}
check(manager:Register("Failed", failedModule), "register failing module")
local initialized, initError = manager:Init("Failed")
check(not initialized and string.find(initError, "intentional init failure", 1, true) ~= nil, "report true Init failure")
local enabled, enableError = manager:Enable("Failed")
check(not enabled and enableError == initError and enableCalls == 0, "do not call Enable after failed Init")
local failure = manager:GetStatus("Failed").failure
check(failure and failure.stage == "Init" and failure.operation == "module.Init(context)", "retain lifecycle failure details")

local uiCalls = 0
local uiModule = {
	Init = function() return true end,
	Enable = function() uiCalls += 1; return true end,
	Disable = function() return true end,
	Destroy = function() return true end,
	GetStatus = function() return {} end,
}
local uiManager = ModuleManager.new({ logger = logger, context = { ui = { status = "not_ready", ready = false } } })
check(uiManager:Register("NeedsUI", uiModule, { requiresUI = true, tabId = "home" }), "register UI-dependent module")
local uiInitialized, uiError = uiManager:Init("NeedsUI")
check(not uiInitialized and string.find(uiError, "ui.status=not_ready", 1, true) ~= nil, "report precise missing UI context")
check(not uiManager:Enable("NeedsUI") and uiCalls == 0, "reject activation without ready UI context")

local cleanupCalls = 0
local enableFailure = {
	Init = function() return true end,
	Enable = function() return false, "intentional Enable failure" end,
	Disable = function() cleanupCalls += 1; return true end,
	Destroy = function() return true end,
	GetStatus = function() return {} end,
}
check(manager:Register("EnableFailure", enableFailure), "register Enable failure test")
check(manager:Init("EnableFailure"), "initialize Enable failure test")
local activated, activationError = manager:Enable("EnableFailure")
check(not activated and string.find(activationError, "intentional Enable failure", 1, true) ~= nil, "report true Enable failure")
check(cleanupCalls == 1, "run Disable recovery after partial Enable failure")
check(manager:GetStatus("EnableFailure").failure.stage == "Enable", "retain Enable failure stage")

local retryAttempts = 0
local retryableModule = {
	Init = function()
		retryAttempts += 1
		if retryAttempts == 1 then
			return false, "retry once"
		end
		return true
	end,
	Enable = function() return true end,
	Disable = function() return true end,
	Destroy = function() return true end,
	GetStatus = function() return {} end,
}
check(manager:Register("Retryable", retryableModule), "register retryable module")
check(not manager:Init("Retryable"), "initial retry starts in error state")
check(manager:GetStatus("Retryable").status == "error", "Retryable remains failed after first Init")
check(manager:Retry("Retryable"), "retry reinitializes and enables failed module")
check(manager:IsEnabled("Retryable"), "retry leaves module enabled")
check(retryAttempts == 2, "retry invokes Init again exactly once")

local dependencyManager = ModuleManager.new({ logger = logger, context = {} })
check(dependencyManager:Register("Dependent", module, { dependencies = { "Missing" } }), "register dependency test")
local dependencyOk, dependencyError = dependencyManager:Init("Dependent")
check(not dependencyOk and string.find(dependencyError, "Missing", 1, true) ~= nil, "report missing dependency")

check(manager:GetStatus("Lifecycle").destroyed, "destroyed state is retained")
check(manager:Count().error == 2, "error count reflects failed modules")
check(manager:Destroy(), "destroy manager without recursive DestroyAll")
check(#manager:GetAll() == 0, "manager destruction releases registered records")
uiManager:DestroyAll()
dependencyManager:DestroyAll()

print(string.format("MODULE TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Module lifecycle tests failed")
