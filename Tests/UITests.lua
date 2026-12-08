local UI = script.Parent.Parent.UI
local ThemeManager = require(UI.ThemeManager)
local Components = require(UI.Components)
local MobileAdapter = require(UI.MobileAdapter)
local Navigation = require(UI.Navigation)
local Window = require(UI.Window)
local Modal = require(UI.Modal)
local Toast = require(UI.Toast)
local LoadingScreen = require(UI.LoadingScreen)
local RecordBrowser = require(script.Parent.Parent.Modules.Shared.RecordBrowser)
local QuestData = require(script.Parent.Parent.Data.QuestData)

local passed, failed = 0, 0
local function check(condition, message)
	if condition then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. tostring(message))
	end
end

local player = game:GetService("Players").LocalPlayer
assert(player ~= nil, "UI tests must run from a LocalScript in Roblox Studio")
local playerGui = player:WaitForChild("PlayerGui")
local theme = ThemeManager.new({})
check(#theme:GetThemes() == 4, "theme registry")
check(theme:SetTheme("Midnight"), "theme selection")
check(not theme:SetTheme("unknown"), "reject unknown theme")
local failingTheme = ThemeManager.new({
	config = {
		Get = function() return "Purple Premium" end,
		Set = function() return false, "storage unavailable" end,
	},
})
local themeChanged, themeError = failingTheme:SetTheme("Midnight")
check(not themeChanged and themeError == "storage unavailable", "report theme persistence failure")
check(failingTheme.theme == "Purple Premium", "retain active theme after persistence failure")
failingTheme:Destroy()

local screen = Instance.new("ScreenGui")
screen.Parent = playerGui
local parent = Instance.new("Frame")
parent.Parent = screen
local components = Components.new({ ui = { theme = theme } })
local toggled
local toggle = components:Toggle(parent, { label = "Test toggle", value = false, onChange = function(value) toggled = value end })
check(toggle:GetState() == false, "toggle initial state")
toggle:SetState(true)
check(toggle:GetState() == true and toggled == true, "toggle callback")
toggle:Destroy()

local sliderValue
local slider = components:Slider(parent, { label = "Test slider", min = 0, max = 100, step = 10, value = 20, onChange = function(value) sliderValue = value end })
slider:SetValue(73)
check(slider:GetValue() == 70 and sliderValue == 70, "slider step and callback")
slider:SetValue(999)
check(slider:GetValue() == 100, "slider upper bound")
slider:Destroy()

local button = components:Button(parent, { text = "Test" })
local buttonInstance = button:GetInstance()
if buttonInstance and buttonInstance.Activated then
	buttonInstance.Activated:Connect(function() clicked = true end)
end
check(buttonInstance ~= nil, "button instance created")
button:Destroy()
local directButton = components.Button(parent, { text = "Direct factory call" })
check(directButton:GetInstance().Parent == parent, "component factory accepts both bound and method calls")
directButton:Destroy()
components:Destroy()

local context = {
	services = {
		UserInputService = game:GetService("UserInputService"),
		Players = game:GetService("Players"),
		workspace = workspace,
		GuiService = game:GetService("GuiService"),
	},
	ui = { theme = theme },
	cleanup = { TrackInstance = function() end, TrackConnection = function() end },
	config = { Get = function() return "" end },
}
context.ui.components = Components.new(context)
context.ui.mobile = MobileAdapter.new({ services = context.services })
context.ui.window = Window.new(context)
local window = context.ui.window
check(window:Mount(playerGui), "Window mounts into PlayerGui")
check(window:GetScreenGui().Parent == playerGui, "mounted ScreenGui parent")
check(window.width <= 760 and window.height <= 500, "window uses compact bounded desktop dimensions")
check(window:SetStatus("Ready") == "Ready", "header exposes application status")
check(window:Minimize(true), "window can minimize")
check(window.restoreButton.Visible and not window.mainFrame.Visible, "minimize reduces window to a floating restore button")
check(not window:Minimize(false) and not window.restoreButton.Visible and window.mainFrame.Visible, "floating button state restores window")
check(window:ToggleSidebar(), "sidebar collapses")
check(not window.sidebar:GetFrame().Visible, "collapsed sidebar is hidden")
check(not window:ToggleSidebar() and window.sidebar:GetFrame().Visible, "sidebar can be restored")
check(window:Close() and not window.mainFrame.Visible and window.restoreButton.Visible, "close hides the window but keeps a restore control")
check(window:Open() and window.mainFrame.Visible and not window.restoreButton.Visible, "window can reopen after close")
check(window:PrepareContentFrames(Navigation.TabIds), "prepare all navigation frames before module startup")
check(window:GetContentFrames() ~= nil and context.ui.window:GetContentFrames() == window:GetContentFrames(), "single Window-owned frame registry")
for _, tabId in ipairs(Navigation.TabIds) do
	local frame = window:GetContentFrame(tabId)
	check(frame ~= nil and window:GetContentFrames()[tabId] == frame, "content frame registered: " .. tabId)
	check(window:GetContentFrame(tabId) == frame, "content frame reused: " .. tabId)
	check(frame ~= nil and frame.Visible == false, "frame lookup does not change navigation selection: " .. tabId)
end
check(window:IsReady(), "Window ready after mount and frame preparation")

local navigation = Navigation.new(context, window:GetSidebarFrame())
check(navigation.sidebar == window:GetSidebar(), "Navigation reuses Window-owned Sidebar")
check(navigation.sidebar:GetSearchBox() ~= nil, "Sidebar provides searchable navigation")
check(navigation.sidebar:SetSearch("fruit") == 1, "navigation search filters items")
check(navigation.sidebar:GetVisibleItems()[1] == "fruits", "navigation search returns the matching tab")
check(navigation.sidebar:SetSearch("no matching tab") == 0, "navigation search reports no matches")
navigation.sidebar:SetSearch("")
local selected = nil
navigation:OnSelect(function(tabId) selected = tabId end)
check(navigation:Select("farm"), "select a valid tab")
check(navigation:GetSelected() == "farm" and selected == "farm", "selection callback")
check(window:GetContentFrames().farm.Visible == true, "selected tab frame is visible")
check(window:GetContentFrames().dashboard.Visible == false, "previous tab frame is hidden")
window:GetContentFrame("dashboard")
check(window:GetContentFrames().farm.Visible == true and window:GetContentFrames().dashboard.Visible == false, "frame lookup does not change the selected view")
check(not navigation:Select("missing"), "reject unknown tab")
navigation:Destroy()
check(window:GetSidebar():GetFrame() ~= nil, "navigation cleanup preserves Window-owned Sidebar")

local browserParent = Instance.new("Frame")
browserParent.Parent = screen
local browser = RecordBrowser.new(context, { parent = browserParent, title = "Quest records" })
check(browser:SetRecords(QuestData.entries) > 0, "RecordBrowser accepts map-shaped datasets")
check(#browser:GetVisible() > 0, "RecordBrowser displays normalized records")
browser.search:SetText("jungle")
check(#browser:GetVisible() > 0, "RecordBrowser search filters normalized records")
browser.search:SetText("no matching record")
check(#browser:GetVisible() == 0, "RecordBrowser represents an empty search result")
browser:Destroy()
browserParent:Destroy()

local fakeFrames, buttonCallbacks = {}, {}
local fakeWindow = {
	GetSidebarFrame = function() return {} end,
	GetContentFrame = function(_, tabId)
		fakeFrames[tabId] = fakeFrames[tabId] or {}
		return fakeFrames[tabId]
	end,
}
local fakeSidebar = {
	frame = {},
	AddItem = function(self, options)
		local item = {
			GetInstance = function() return nil end,
			SetEnabled = function() end,
		}
		buttonCallbacks[options.id] = options.callback
		return item
	end,
	SetEmbedded = function() end,
	SetActive = function() end,
	GetFrame = function(self) return self.frame end,
	Destroy = function(self) self.destroyed = true end,
}
local injectedNavigation = Navigation.new(
	{ ui = { window = fakeWindow } },
	nil,
	{ sidebarFactory = function() return fakeSidebar end }
)
local clickedTab
injectedNavigation:OnSelect(function(tabId) clickedTab = tabId end)
buttonCallbacks.home()
check(clickedTab == "home" and injectedNavigation:GetSelected() == "home", "injected sidebar click callback switches tab")
injectedNavigation:Destroy()
check(fakeSidebar.destroyed, "injected Sidebar is cleaned up")

local signals = {
	NotificationShown = { Connect = function() return { Disconnect = function() end } end },
	NotificationDismissed = { Connect = function() return { Disconnect = function() end } end },
}
local toast = Toast.new({ signals = signals }, screen)
local toastId = toast:Show("INFO", "Title", "Message", 2)
check(toastId ~= nil and toast.items[toastId] ~= nil, "toast creation")
toast:Dismiss(toastId)
check(toast.items[toastId] == nil, "toast cleanup")
toast:Destroy()

local modal = Modal.new(screen, { title = "Confirm", message = "Proceed?" })
modal:Show()
check(modal:IsVisible(), "modal opens")
modal:Hide()
check(not modal:IsVisible(), "modal closes")
modal:Destroy()

local loading = LoadingScreen.new({}, screen)
check(not loading:IsVisible(), "loading screen is hidden by default")
loading:Show()
check(loading:IsVisible(), "loading screen can be shown explicitly")
loading:SetProgress(0.5)
loading:SetMessage("Testing")
loading:Hide()
check(not loading:IsVisible(), "loading screen hides explicitly")
loading:Destroy()

local mobile = context.ui.mobile
mobile:Destroy()
context.ui.components:Destroy()
window:Destroy()
check(not window:IsReady() and window:GetContentFrame("farm") == nil, "Window destruction rejects further frame access")
theme:Destroy()
screen:Destroy()

print(string.format("UI TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "UI regression tests failed")
