local Main = require(script.Parent.Parent.Main)
local Navigation = require(script.Parent.Parent.UI.Navigation)

require(script.Parent.ConfigTests)
require(script.Parent.AssetTests)
require(script.Parent.DataTests)
require(script.Parent.CleanupTests)
require(script.Parent.ModuleTests)
require(script.Parent.UITests)

local function verifyStartup(app, label)
	assert(app.ok, label .. " startup failed: " .. table.concat(app.startupErrors or {}, "; "))
	assert(app.ui and app.ui.ready == true and app.ui.status == "ready", label .. " UI context is not ready")
	assert(app.ui.window.context == app.context, label .. " Window did not receive the shared context")
	assert(app.ui.contentFrames == app.ui.window:GetContentFrames(), label .. " content frame registry is not authoritative")
	assert(app.ui.window:IsReady(), label .. " Window is not ready")
	assert(app.ui.navigation:GetSelected() == "dashboard", label .. " Dashboard tab was not selected")

	local counts = app.moduleManager:Count()
	assert(counts.enabled == 16, string.format("%s enabled %d/16 modules", label, counts.enabled))
	assert(counts.initialised == 16, string.format("%s initialized %d/16 modules", label, counts.initialised))
	assert(counts.error == 0, label .. " has failed modules")

	for _, status in ipairs(app.moduleManager:GetAll()) do
		assert(status.status == "enabled", label .. " module " .. status.name .. " is " .. status.status)
		assert(status.error == nil, label .. " module " .. status.name .. " retained an unexpected error")
	end
	for _, moduleName in ipairs({ "Quest", "Sea", "Weapons", "Fruits" }) do
		local status = app.moduleManager:GetStatus(moduleName)
		assert(status.details.records > 0, label .. " " .. moduleName .. " catalog rendered no records")
	end
	assert(app.moduleManager:GetStatus("Dashboard").details.quickNavigationCount > 0, label .. " Dashboard has no quick-navigation controls")
	assert(app.moduleManager:GetStatus("Home").details.quickLinks > 0, label .. " Home has no quick-navigation controls")

	for _, tabId in ipairs(Navigation.TabIds) do
		local first = app.ui.window:GetContentFrame(tabId)
		assert(first ~= nil and app.ui.contentFrames[tabId] == first, label .. " missing registered frame for " .. tabId)
		assert(app.ui.window:GetContentFrame(tabId) == first, label .. " duplicated content frame for " .. tabId)
		assert(#first:GetDescendants() > 1, label .. " content frame has no rendered controls for " .. tabId)
	end

	local callbackTab
	local subscription = app.ui.navigation:OnSelect(function(tabId)
		callbackTab = tabId
	end)
	for _, tabId in ipairs(Navigation.TabIds) do
		assert(app.ui.navigation:Select(tabId), label .. " tab selection failed: " .. tabId)
		assert(callbackTab == tabId, label .. " tab selection callback did not run: " .. tabId)
		assert(app.ui.window:GetContentFrames()[tabId].Visible, label .. " selected tab frame is hidden: " .. tabId)
		for _, otherTabId in ipairs(Navigation.TabIds) do
			if otherTabId ~= tabId then
				assert(not app.ui.window:GetContentFrames()[otherTabId].Visible, label .. " multiple tabs visible after selecting " .. tabId)
			end
		end
	end
	assert(app.ui.navigation:Select("dashboard"), label .. " Dashboard reselection failed")
	assert(app.ui.window:GetContentFrames().dashboard.Visible, label .. " Dashboard frame is hidden")
	subscription:Disconnect()
end

local app = Main.start({ silent = true })
verifyStartup(app, "first")
assert(not app.ui.loading:IsVisible(), "startup loading overlay remained visible")
local firstWindow = app.ui.window
assert(app.bootstrap:Shutdown(), "first shutdown failed")
assert(firstWindow.destroyed and not app.ui.ready and app.ui.status == "destroyed", "UI was not destroyed")
assert(app.context.events:Count() == 0, "event connections remain after shutdown")
assert(app.context.cleanup:Count() == 0, "tracked resources remain after shutdown")

local restarted = Main.start({ silent = true })
verifyStartup(restarted, "repeated")
assert(restarted.ui.window ~= firstWindow, "repeated startup reused a destroyed Window")
assert(restarted.bootstrap:Shutdown(), "repeated startup shutdown failed")

print("Luhub Studio recovery regression tests passed (16 modules, repeated startup, UI cleanup).")
