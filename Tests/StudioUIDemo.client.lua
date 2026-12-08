local Luhub = require(script.Parent.Parent.Main)
local app = Luhub.start({
	autoInitModules = false,
	autoEnableModules = false,
})

assert(app.ok, "Luhub UI startup failed: " .. table.concat(app.startupErrors or {}, "; "))

local window = assert(app.ui and app.ui.window, "Window was not created")
local screenGui = assert(window:GetScreenGui(), "ScreenGui was not created")
local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui", 10)

assert(playerGui ~= nil, "PlayerGui did not become available")
assert(screenGui.Parent == playerGui, "ScreenGui was not mounted under PlayerGui")
assert(screenGui.Enabled, "ScreenGui is disabled")
assert(app.ui.navigation:GetSelected() == "dashboard", "Dashboard tab was not selected")
if app.ui.mobile:IsMobile() then
	assert(window.width <= app.ui.mobile.width, "Window is wider than the mobile viewport")
	assert(window.height <= app.ui.mobile.height, "Window is taller than the mobile viewport")
end

print("Luhub Studio UI smoke test passed; the menu is open for manual interaction.")
