local Sidebar = require(script.Parent.Sidebar)

local Navigation = {}

local TAB_DEFS = {
	{ id = "dashboard", label = "Dashboard", icon = "\u{25C8}", order = 1 },
	{ id = "home", label = "Home", icon = "\u{2302}", order = 2 },
	{ id = "farm", label = "Farm", icon = "\u{2744}", order = 3 },
	{ id = "quest", label = "Quest", icon = "\u{2726}", order = 4 },
	{ id = "sea", label = "Sea", icon = "\u{2249}", order = 5 },
	{ id = "pvp", label = "PvP", icon = "\u{2694}", order = 6 },
	{ id = "skills", label = "Skills", icon = "\u{2727}", order = 7 },
	{ id = "weapons", label = "Weapons", icon = "\u{2692}", order = 8 },
	{ id = "fruits", label = "Fruits", icon = "\u{2756}", order = 9 },
	{ id = "visuals", label = "Visuals", icon = "\u{25D0}", order = 10 },
	{ id = "performance", label = "Performance", icon = "\u{26A1}", order = 11 },
	{ id = "movement", label = "Movement", icon = "\u{27A4}", order = 12 },
	{ id = "server", label = "Server", icon = "\u{25A3}", order = 13 },
	{ id = "profiles", label = "Profiles", icon = "\u{2659}", order = 14 },
	{ id = "settings", label = "Settings", icon = "\u{2699}", order = 15 },
	{ id = "diagnostics", label = "Diagnostics", icon = "\u{2315}", order = 16 },
}

local function setProp(instance, property, value)
	if instance == nil then
		return false
	end
	return pcall(function()
		instance[property] = value
	end)
end

function Navigation.new(context, parent, dependencies)
	context = context or {}
	dependencies = dependencies or {}
	local self = {}
	self.context = context
	self.tabs = {}
	self.order = {}
	self.listeners = {}
	self.selected = nil
	self.destroyed = false

	local window = context.ui and context.ui.window
	local sidebarParent = parent
	if sidebarParent == nil and type(window) == "table" and type(window.GetSidebarFrame) == "function" then
		local ok, frame = pcall(window.GetSidebarFrame, window)
		if ok then
			sidebarParent = frame
		end
	end
	local windowSidebar = type(window) == "table" and type(window.GetSidebar) == "function" and window:GetSidebar() or nil
	local createSidebar = dependencies.sidebarFactory
	self.sidebar = windowSidebar or (type(createSidebar) == "function" and createSidebar(window, context) or Sidebar.new(window, context))
	self.ownsSidebar = self.sidebar ~= windowSidebar
	if self.ownsSidebar and self.sidebar and sidebarParent ~= nil then
		if type(self.sidebar.SetEmbedded) == "function" then
			pcall(self.sidebar.SetEmbedded, self.sidebar, true)
		end
		setProp(self.sidebar:GetFrame(), "Parent", sidebarParent)
	end

	function self:AddTab(opts)
		if self.destroyed or type(opts) ~= "table" then
			return nil
		end
		local id = opts.id
		if type(id) ~= "string" or id == "" then
			return nil
		end
		local label = tostring(opts.label or id)
		local icon = tostring(opts.icon or "")
		local order = tonumber(opts.order) or (#self.order + 1)
		local existing = self.tabs[id]
		if existing then
			existing.label = label
			existing.icon = icon
			existing.order = order
			existing.callback = opts.callback
			if existing.item and existing.item:GetInstance() then
				setProp(existing.item:GetInstance(), "Text", icon ~= "" and (icon .. "  " .. label) or label)
			end
			return existing
		end

		local tab = {
			id = id,
			label = label,
			icon = icon,
			order = order,
			callback = opts.callback,
			enabled = opts.enabled ~= false,
		}
		self.tabs[id] = tab
		table.insert(self.order, id)
		if self.sidebar then
			tab.item = self.sidebar:AddItem({
				id = id,
				label = label,
				icon = icon,
				order = order,
				enabled = tab.enabled,
				callback = function()
					self:Select(id)
					if type(tab.callback) == "function" then
						pcall(tab.callback, id, tab)
					end
				end,
			})
		end
		return tab
	end

	function self:Select(id)
		if self.destroyed or type(id) ~= "string" then
			return false
		end
		local tab = self.tabs[id]
		if not tab or not tab.enabled then
			return false
		end
		if type(window) == "table" then
			if type(window.SelectContentFrame) == "function" then
				local ok, selected = pcall(window.SelectContentFrame, window, id)
				if not ok or selected ~= true then
					return false
				end
			elseif type(window.GetContentFrame) == "function" then
				local ok, frame = pcall(window.GetContentFrame, window, id)
				if not ok or frame == nil then
					return false
				end
				setProp(frame, "Visible", true)
			end
		end
		self.selected = id
		if self.sidebar then
			self.sidebar:SetActive(id)
		end
		for index = #self.listeners, 1, -1 do
			local entry = self.listeners[index]
			if entry and entry.active then
				pcall(entry.callback, id, tab)
			end
		end
		return true
	end

	function self:GetSelected()
		return self.selected
	end

	function self:OnSelect(callback)
		if type(callback) ~= "function" then
			return nil
		end
		local entry = { callback = callback, active = true }
		table.insert(self.listeners, entry)
		return {
			Connected = function()
				return entry.active and not self.destroyed
			end,
			Disconnect = function()
				entry.active = false
				for index, item in ipairs(self.listeners) do
					if item == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	function self:SetEnabled(id, enabled)
		local tab = self.tabs[id]
		if not tab then
			return false
		end
		tab.enabled = enabled ~= false
		if tab.item and type(tab.item.SetEnabled) == "function" then
			tab.item:SetEnabled(tab.enabled)
		end
		return true
	end

	function self:GetTabs()
		local result = {}
		for _, id in ipairs(self.order) do
			local tab = self.tabs[id]
			table.insert(result, tab)
			result[id] = tab
		end
		result.ids = table.move(self.order, 1, #self.order, 1, {})
		return result
	end

	function self:Destroy()
		self.destroyed = true
		self.listeners = {}
		if self.ownsSidebar and self.sidebar then
			self.sidebar:Destroy()
		end
		self.tabs = {}
		self.order = {}
		self.context = nil
	end

	for _, def in ipairs(TAB_DEFS) do
		self:AddTab(def)
	end

	return self
end

Navigation.TabIds = {
	"dashboard", "home", "farm", "quest", "sea", "pvp", "skills", "weapons",
	"fruits", "visuals", "performance", "movement", "server", "profiles", "settings", "diagnostics",
}

return Navigation
