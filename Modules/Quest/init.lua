local Quest = {}

local QuestData = require(script.Parent.Parent.Parent.Data.QuestData)
local RecordBrowser = require(script.Parent.Parent.Shared.RecordBrowser)

local moduleName = "Quest"
local tabId = "quest"
local NA = "Unknown / unverified"

local function textOf(value)
	if value == nil then
		return NA
	end
	if type(value) == "boolean" then
		return value and "yes" or "no"
	end
	if type(value) == "table" then
		local parts = {}
		for _, entry in ipairs(value) do
			table.insert(parts, tostring(entry))
		end
		if #parts == 0 then
			for key, entry in pairs(value) do
				table.insert(parts, tostring(key) .. "=" .. tostring(entry))
			end
		end
		if #parts == 0 then
			return NA
		end
		return table.concat(parts, ", ")
	end
	return tostring(value)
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

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return nil
end

function Quest.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.moduleName = moduleName
	self.tabId = tabId
	self.browser = nil
	self.contentFrame = nil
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

		self.browser = RecordBrowser.new(context, {
			parent = self.contentFrame,
			name = "QuestBrowser",
			title = "Quests",
			placeholder = "Search quests",
			filterField = "seaId",
			filterLabel = "Sea",
			source = QuestData.source or "community concepts",
			details = {
				{ key = "id", label = "Id" },
				{ key = "title", label = "Title" },
				{ key = "description", label = "Description" },
				{ key = "seaId", label = "Sea" },
				{ key = "npcId", label = "Quest NPC" },
				{ key = "enemyIds", label = "Target enemies" },
				{ key = "levelMin", label = "Level min" },
				{ key = "levelMax", label = "Level max" },
				{ key = "requirement", label = "Requirement" },
				{ key = "reward", label = "Reward" },
			},
			describe = function(record)
				local lines = {}
				if record.requirementKnown == false then
					table.insert(lines, "")
					table.insert(lines, "Requirement is community-estimated and not extracted from game data.")
				end
				if record.rewardKnown == false then
					table.insert(lines, "Reward is community-estimated and not extracted from game data.")
				end
				if record.verified ~= true then
					table.insert(lines, "")
					table.insert(lines, "This record is unverified. Use as a guide only.")
				end
				return table.concat(lines, "\n")
				end,
			emptyDetail = "Select a quest on the left to view its fields.",
		})
		if self.browser == nil then
			return false, "failed to build record browser"
		end

		self.browser:SetRecords(QuestData.entries)

		local components = type(ui.components) == "table" and ui.components or nil
		local status = components ~= nil and components:Label(self.contentFrame, {
			text = "Quests database loaded.",
			position = udim2 and udim2(0, 12, 0, 4) or nil,
			size = udim2 and udim2(1, -24, 0, 16) or nil,
			textSize = 12,
		}) or nil
		if status ~= nil then
			pcall(status.SetText, status, string.format("%d quest records loaded (%s)", self.browser:GetCount(), QuestData.source or "community"))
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
		local bus = type(context.events) == "table" and context.events.ForModule and context.events:ForModule(moduleName) or nil
		if bus ~= nil and type(context.signals) == "table" and type(context.signals.ConfigChanged) == "table" then
			local ok, connection = pcall(bus.Connect, bus, context.signals.ConfigChanged, function()
				if self.enabled and self.browser ~= nil then
					self.browser:Refresh()
				end
			end, { key = "quest.config" })
			if ok then
				table.insert(self.connections, connection)
			end
		end
		self.enabled = true
		return true
	end

	function self:Disable()
		if not self.enabled then
			return true
		end
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		self.connections = {}
		self.enabled = false
		return true
	end

	function self:Destroy()
		self:Disable()
		if self.browser ~= nil then
			pcall(self.browser.Destroy, self.browser)
			self.browser = nil
		end
		self.initialised = false
		self.destroyed = true
		self.contentFrame = nil
		return true
	end

	function self:GetStatus()
		return {
			name = moduleName,
			tab = tabId,
			initialised = self.initialised,
			enabled = self.enabled,
			destroyed = self.destroyed,
			records = self.browser ~= nil and self.browser:GetCount() or 0,
			selected = self.browser ~= nil and self.browser:GetSelected() or nil,
			source = QuestData.source,
		}
	end

	return self
end

return Quest
