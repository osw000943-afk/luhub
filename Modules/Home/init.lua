local Home = {}

local moduleName = "Home"
local tabId = "home"
local QUICK_LINKS = {
	{ id = "dashboard", label = "Open Dashboard" },
	{ id = "farm", label = "Farm Assistant" },
	{ id = "quest", label = "Quest Catalog" },
	{ id = "fruits", label = "Fruit Catalog" },
	{ id = "weapons", label = "Weapon Catalog" },
	{ id = "settings", label = "Settings" },
}

local function textOf(value)
	if value == nil then
		return "Unknown"
	end
	return tostring(value)
end

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return nil
end

local function call(object, method, ...)
	if type(object) ~= "table" or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

function Home.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.moduleName = moduleName
	self.tabId = tabId
	self.contentFrame = nil
	self.welcomeCard = nil
	self.versionLabel = nil
	self.quickLinks = {}
	self.initialised = false
	self.enabled = false
	self.destroyed = false
	self.connections = {}

	local ui = type(context.ui) == "table" and context.ui or nil
	local window = type(ui) == "table" and ui.window or nil

	local function getContentFrame(tabId)
		if type(window) ~= "table" or type(window.GetContentFrame) ~= "function" then
			return nil
		end
		local ok, frame = pcall(window.GetContentFrame, window, tabId)
		if ok then
			return frame
		end
		return nil
	end

	function self:Init()
		if self.initialised then
			return true
		end
		self.contentFrame = getContentFrame(tabId)
		if self.contentFrame == nil then
			return false, "content frame unavailable"
		end

		local components = type(ui.components) == "table" and ui.components or nil
		local theme = type(ui.theme) == "table" and ui.theme or nil

		if components ~= nil and type(components.Card) == "function" then
			local ok, card = pcall(components.Card, self.contentFrame, {
				size = udim2 and udim2(1, -16, 0, 170) or nil,
				position = udim2 and udim2(0, 8, 0, 8) or nil,
				height = 170,
			})
			if ok and card ~= nil then
				self.welcomeCard = card
				pcall(card.SetTitle, card, "Welcome to Luhub")
				pcall(card.SetBody, card, "Premium modular interface for your experience. Select a module from the sidebar to begin.")
				pcall(card.SetAccent, card, theme and theme:Get("Accent") or nil)
			end
		end

		if components ~= nil and type(components.Label) == "function" then
			local ok, label = pcall(components.Label, self.contentFrame, {
				text = string.format("Luhub v%s  |  Build: Blox Fruits", textOf(context.version or "N/A")),
				position = udim2 and udim2(0, 8, 0, 186) or nil,
				size = udim2 and udim2(1, -16, 0, 18) or nil,
				textSize = 12,
			})
			if ok and label ~= nil then
				self.versionLabel = label
			end
		end

		if components ~= nil and type(components.Button) == "function" then
			for index, link in ipairs(QUICK_LINKS) do
				local ok, button = pcall(components.Button, self.contentFrame, {
					name = "Home_" .. link.id,
					text = link.label,
					size = udim2 and udim2(1, -16, 0, 38) or nil,
					position = udim2 and udim2(0, 8, 0, 220 + (index - 1) * 46) or nil,
					height = 38,
				})
				if ok and button ~= nil then
					call(button, "SetCallback", function()
						local navigation = type(ui) == "table" and ui.navigation or nil
						local selected = call(navigation, "Select", link.id)
						return selected == true
					end)
					table.insert(self.quickLinks, button)
				end
			end
		end

		self.initialised = true
		return true
	end

	function self:Enable()
		if self.enabled then
			return true
		end
		if not self.initialised then
			local ok, err = self:Init()
			if not ok then
				return false, err
			end
		end
		if self.welcomeCard ~= nil and type(self.welcomeCard.SetVisible) == "function" then
			pcall(self.welcomeCard.SetVisible, self.welcomeCard, true)
		end
		if self.versionLabel ~= nil and type(self.versionLabel.SetVisible) == "function" then
			pcall(self.versionLabel.SetVisible, self.versionLabel, true)
		end
		for _, button in ipairs(self.quickLinks) do
			call(button, "SetVisible", true)
		end
		self.enabled = true
		return true
	end

	function self:Disable()
		if not self.enabled then
			return true
		end
		if self.welcomeCard ~= nil and type(self.welcomeCard.SetVisible) == "function" then
			pcall(self.welcomeCard.SetVisible, self.welcomeCard, false)
		end
		if self.versionLabel ~= nil and type(self.versionLabel.SetVisible) == "function" then
			pcall(self.versionLabel.SetVisible, self.versionLabel, false)
		end
		for _, button in ipairs(self.quickLinks) do
			call(button, "SetVisible", false)
		end
		self.enabled = false
		return true
	end

	function self:Destroy()
		self:Disable()
		if self.welcomeCard ~= nil and type(self.welcomeCard.Destroy) == "function" then
			pcall(self.welcomeCard.Destroy, self.welcomeCard)
		end
		if self.versionLabel ~= nil and type(self.versionLabel.Destroy) == "function" then
			pcall(self.versionLabel.Destroy, self.versionLabel)
		end
		for _, button in ipairs(self.quickLinks) do
			call(button, "Destroy")
		end
		self.quickLinks = {}
		self.welcomeCard = nil
		self.versionLabel = nil
		self.contentFrame = nil
		self.initialised = false
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = moduleName,
			tab = tabId,
			initialised = self.initialised,
			enabled = self.enabled,
			destroyed = self.destroyed,
			quickLinks = #self.quickLinks,
		}
	end

	return self
end

return Home
