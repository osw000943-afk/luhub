local CleanupManager = require(script.Parent.Parent.Core.CleanupManager)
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

manager:Destroy()
print(string.format("CLEANUP TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Cleanup tests failed")
