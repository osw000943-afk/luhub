local DiagnosticsModule = {}

local moduleName = "Diagnostics"
local tabId = "diagnostics"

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

local function textOf(value)
	if value == nil then return "N/A" end
	return tostring(value)
end

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return { X = { Scale = xScale, Offset = xOffset }, Y = { Scale = yScale, Offset = yOffset } }
end

function DiagnosticsModule.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.moduleName = moduleName
	self.tabId = tabId
	self.contentFrame = nil
	self.initialised = false
	self.enabled = false
	self.destroyed = false
	self.connections = {}
	self.uiObjects = {}
	self.history = {}
	self.maxHistory = 100

	local ui = type(context.ui) == "table" and context.ui or nil
	local window = type(ui) == "table" and ui.window or nil

	local function getContentFrame(tabId)
		if type(window) ~= "table" or type(window.GetContentFrame) ~= "function" then
			return nil
		end
		local ok, frame = pcall(window.GetContentFrame, window, tabId)
		if ok then return frame end
		return nil
	end

	function self:Init()
		if self.initialised then return true end
		self.contentFrame = getContentFrame(tabId)
		if self.contentFrame == nil then
			return false, "content frame unavailable"
		end

		local components = type(ui.components) == "table" and ui.components or nil
		if components ~= nil and type(components.Card) == "function" then
			local ok, card = pcall(components.Card, self.contentFrame, {
				size = udim2(1, -16, 0, 120) or nil,
				position = udim2(0, 8, 0, 8) or nil,
				height = 120,
			})
			if ok and card ~= nil then
				self.uiObjects.statusCard = card
				pcall(card.SetTitle, card, "System Diagnostics")
				pcall(card.SetBody, card, "Luhub v" .. tostring(context.version or "6.0.1") .. " - diagnostic information panel")
				pcall(card.SetAccent, card, "Accent")
			end
		end

		local perfModule = type(context.moduleManager) == "table" and context.moduleManager:Get("Performance") or nil
		local snapshot = perfModule ~= nil and type(perfModule.GetSnapshot) == "function" and perfModule:GetSnapshot() or nil

		local lines = {}
		if snapshot ~= nil then
			table.insert(lines, string.format("FPS: %s", textOf(snapshot.fps)))
			table.insert(lines, string.format("Frame time: %s ms", textOf(snapshot.frameTime)))
			table.insert(lines, string.format("Memory: %s", textOf(snapshot.memory)))
			table.insert(lines, string.format("Events: %s", textOf(snapshot.eventCount)))
			table.insert(lines, string.format("Errors: %s", textOf(snapshot.errorCount)))
		else
			table.insert(lines, "Performance module unavailable")
		end

		local moduleManager = context.moduleManager
		if moduleManager ~= nil and type(moduleManager.GetAll) == "function" then
			local all = moduleManager:GetAll()
			local enabledCount = 0
			local errorCount = 0
			for _, m in ipairs(all) do
				if m.enabled then enabledCount += 1 end
				if m.status == "error" then errorCount += 1 end
			end
			table.insert(lines, string.format("Modules: %d enabled / %d total", enabledCount, #all))
			table.insert(lines, string.format("Module errors: %d", errorCount))
		end

		local detailText = table.concat(lines, "\n")
		if components ~= nil and type(components.Label) == "function" then
			local ok, label = pcall(components.Label, self.contentFrame, {
				text = detailText,
				position = udim2(0, 8, 0, 136) or nil,
				size = udim2(1, -16, 0, 110) or nil,
				textSize = 12,
			})
			if ok and label ~= nil then
				self.uiObjects.detailLabel = label
			end
		end

		self.initialised = true
		return true
	end

	function self:Enable()
		if self.enabled then return true end
		if not self.initialised then
			local ok, err = self:Init()
			if not ok then return false, err end
		end
		if self.uiObjects.statusCard ~= nil and type(self.uiObjects.statusCard.SetVisible) == "function" then
			pcall(self.uiObjects.statusCard.SetVisible, self.uiObjects.statusCard, true)
		end
		if self.uiObjects.detailLabel ~= nil and type(self.uiObjects.detailLabel.SetVisible) == "function" then
			pcall(self.uiObjects.detailLabel.SetVisible, self.uiObjects.detailLabel, true)
		end
		self.enabled = true
		return true
	end

	function self:Disable()
		if not self.enabled then return true end
		if self.uiObjects.statusCard ~= nil and type(self.uiObjects.statusCard.SetVisible) == "function" then
			pcall(self.uiObjects.statusCard.SetVisible, self.uiObjects.statusCard, false)
		end
		if self.uiObjects.detailLabel ~= nil and type(self.uiObjects.detailLabel.SetVisible) == "function" then
			pcall(self.uiObjects.detailLabel.SetVisible, self.uiObjects.detailLabel, false)
		end
		self.enabled = false
		return true
	end

	function self:Destroy()
		self:Disable()
		for name, obj in pairs(self.uiObjects) do
			if type(obj.Destroy) == "function" then pcall(obj.Destroy, obj) end
		end
		self.uiObjects = {}
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then pcall(connection.Disconnect, connection) end
		end
		self.connections = {}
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
			historyCount = #self.history,
		}
	end

	return self
end

return DiagnosticsModule
