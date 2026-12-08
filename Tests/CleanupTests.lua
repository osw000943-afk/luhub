local CleanupManager = require(script.Parent.Parent.Core.CleanupManager)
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

local manager = CleanupManager.new({ logger = Logger.new("CleanupTests", { silent = true }) })
local instance = { destroyed = false }
function instance:Destroy()
	self.destroyed = true
end
check(manager:TrackInstance("Feature", instance), "track instance")
check(manager:Count("Feature") == 1, "instance tracked")
manager:CleanupModule("Feature")
check(instance.destroyed and manager:Count("Feature") == 0, "module cleanup destroys instance")

local connected = true
local connection = {
	Disconnect = function()
		connected = false
	end,
}
check(manager:TrackConnection("Feature", connection), "track connection")
manager:CleanupModule("Feature")
check(not connected, "module cleanup disconnects connection")

local object = { Value = 10 }
check(manager:RestoreProperty("Feature", object, "Value", 99), "track property restoration")
check(object.Value == 10, "property is unchanged before cleanup")
manager:CleanupAll()
check(object.Value == 99 and manager:Count() == 0, "cleanup restores property and empties registry")

local cleanupAttempts = 0
local retryableConnection = {
	Disconnect = function()
		cleanupAttempts += 1
		if cleanupAttempts == 1 then
			error("connection refused cleanup")
		end
	end,
}
check(manager:TrackConnection("Retryable", retryableConnection), "track retryable resource")
local removed, cleanupFailures = manager:CleanupModule("Retryable")
check(removed == 0 and #cleanupFailures == 1, "retain a failed resource cleanup")
check(manager:Count("Retryable") == 1, "failed resource remains tracked for recovery")
removed, cleanupFailures = manager:CleanupModule("Retryable")
check(removed == 1 and #cleanupFailures == 0, "retry retained resource cleanup")
check(manager:Count("Retryable") == 0, "successful retry releases resource tracking")

local failedResourceManager = CleanupManager.new({ logger = Logger.new("CleanupFailure", { silent = true }) })
local broken = { Disconnect = function() error("destroy blocked") end }
failedResourceManager:TrackConnection("DestroyFailure", broken)
local moduleManager = ModuleManager.new({
	logger = Logger.new("ModuleCleanupFailure", { silent = true }),
	cleanup = failedResourceManager,
})
local lifecycle = {
	Init = function() return true end,
	Enable = function() return true end,
	Disable = function() return true end,
	Destroy = function() return true end,
	GetStatus = function() return {} end,
}
moduleManager:Register("DestroyFailure", lifecycle)
moduleManager:Init("DestroyFailure")
local destroyOk, destroyError = moduleManager:Destroy("DestroyFailure")
check(not destroyOk and string.find(destroyError, "tracked cleanup failed", 1, true) ~= nil, "surface tracked cleanup failure from module destroy")
check(moduleManager:GetStatus("DestroyFailure").failure.operation == "CleanupManager:CleanupModule()", "retain cleanup failure operation")
failedResourceManager:Destroy()
moduleManager:Destroy()

manager:Destroy()
print(string.format("CLEANUP TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Cleanup tests failed")
