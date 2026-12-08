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
	self.reportText = ""
	self.exportText = ""

	local ui = type(context.ui) == "table" and context.ui or nil
	local window = type(ui) == "table" and ui.window or nil
	local components = type(ui) == "table" and ui.components or nil
	local detailLabel = nil
	local exportBox = nil
	local levelFilter = "ALL"

	local function buildReport()
		local lines = {
			"Luhub " .. tostring(context.version or "unknown"),
			"UI: " .. tostring(ui and ui.status or "unavailable"),
		}
		local snapshot = nil
		local performance = type(context.moduleManager) == "table" and context.moduleManager:Get("Performance") or nil
		if performance ~= nil and type(performance.GetSnapshot) == "function" then
			snapshot = call(performance, "GetSnapshot")
		end
		if type(snapshot) == "table" then
			table.insert(lines, string.format("FPS: %s | frame time: %s ms", textOf(snapshot.fps), textOf(snapshot.frameTime)))
			table.insert(lines, string.format("Ping: %s | memory: %s", textOf(snapshot.ping), textOf(snapshot.memory)))
		else
			table.insert(lines, "Performance metrics are not available.")
		end

		local moduleManager = context.moduleManager
		local modules = type(moduleManager) == "table" and call(moduleManager, "GetAll") or {}
		local failedModules = {}
		for _, moduleStatus in ipairs(modules or {}) do
			if moduleStatus.status == "error" then
				local failure = moduleStatus.failure or {}
				table.insert(failedModules, string.format(
					"%s: %s (%s)",
					moduleStatus.name,
					tostring(failure.stage or "unknown stage"),
					tostring(moduleStatus.error or "unknown error")
				))
			end
		end
		table.insert(lines, string.format("Modules: %d registered; failures: %d", #modules, #failedModules))
		for _, failure in ipairs(failedModules) do
			table.insert(lines, failure)
		end

		local assets = type(ui) == "table" and ui.assetStatus or nil
		if type(assets) == "table" then
			local assetNames = {}
			for name in pairs(assets) do
				table.insert(assetNames, name)
			end
			table.sort(assetNames)
			for _, name in ipairs(assetNames) do
				local asset = assets[name]
				table.insert(lines, string.format(
					"Asset %s: %s%s",
					name,
					tostring(type(asset) == "table" and asset.status or "unknown"),
					type(asset) == "table" and asset.detail and (" - " .. tostring(asset.detail)) or ""
				))
			end
		end

		local startupErrors = type(context.bootstrap) == "table" and context.bootstrap.startupErrors or {}
		table.insert(lines, "Startup errors: " .. tostring(#startupErrors))
		for _, message in ipairs(startupErrors) do
			table.insert(lines, tostring(message))
		end

		local errors = type(context.errors) == "table" and call(context.errors, "GetErrors") or {}
		table.insert(lines, "Recent errors:")
		for index = math.max(1, #errors - 4), #errors do
			local entry = errors[index]
			table.insert(lines, string.format("%s: %s", tostring(entry.module or "unknown"), tostring(entry.message or "unknown error")))
		end
		local history = type(context.logger) == "table" and call(context.logger, "GetHistory") or {}
		table.insert(lines, "Log history:")
		for _, entry in ipairs(history or {}) do
			if levelFilter == "ALL" or tostring(entry.level) == levelFilter then
				table.insert(lines, string.format(
					"%s | %s | %s | %s",
					tostring(entry.timestamp or ""),
					tostring(entry.level or ""),
					tostring(entry.module or ""),
					tostring(entry.message or "")
				))
			end
		end
		return table.concat(lines, "\n")
	end

	local function refreshReport()
		self.reportText = buildReport()
		if detailLabel ~= nil then
			call(detailLabel, "SetText", self.reportText)
		end
		local modules = call(context.moduleManager, "GetAll") or {}
		local startupErrors = type(context.bootstrap) == "table" and context.bootstrap.startupErrors or {}
		call(self.uiObjects.statusCard, "SetBody", string.format(
			"UI: %s | Modules: %d | Startup errors: %d",
			tostring(ui and ui.status or "unavailable"),
			#modules,
			#startupErrors
		))
		return self.reportText
	end

	local function exportLogs()
		local loggerExport = type(context.logger) == "table" and call(context.logger, "Export") or nil
		local errorExport = type(context.errors) == "table" and call(context.errors, "Export") or nil
		self.exportText = table.concat({
			tostring(loggerExport or "Logger export is unavailable."),
			tostring(errorExport or "Error history export is unavailable."),
			"Startup report:\n" .. buildReport(),
		}, "\n\n")
		if exportBox ~= nil then
			call(exportBox, "SetText", self.exportText)
		end
		return self.exportText
	end

	local function clearLogs()
		if type(context.logger) == "table" and type(context.logger.Clear) == "function" then
			pcall(context.logger.Clear, context.logger)
		end
		if type(context.errors) == "table" and type(context.errors.Clear) == "function" then
			pcall(context.errors.Clear, context.errors)
		end
		self.history = {}
		self.exportText = ""
		if exportBox ~= nil then
			call(exportBox, "SetText", "")
		end
		refreshReport()
		return true
	end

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

		if components ~= nil and type(components.Card) == "function" then
			local ok, card = pcall(components.Card, components, self.contentFrame, {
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
			local ok, label = pcall(components.Label, components, self.contentFrame, {
				text = detailText,
				position = udim2(0, 8, 0, 136) or nil,
				size = udim2(1, -16, 0, 180) or nil,
				textSize = 12,
			})
			if ok and label ~= nil then
				self.uiObjects.detailLabel = label
				detailLabel = label
			end
		end
		if components ~= nil and type(components.Button) == "function" then
			local ok, button = pcall(components.Button, components, self.contentFrame, {
				text = "Refresh diagnostics",
				position = udim2(0, 8, 0, 326),
				size = udim2(0, 190, 0, 36),
			})
			if ok and button ~= nil then
				call(button, "SetCallback", refreshReport)
				self.uiObjects.refreshButton = button
			end
			local exportOk, exportButton = pcall(components.Button, components, self.contentFrame, {
				text = "Prepare log export",
				position = udim2(0, 206, 0, 326),
				size = udim2(0, 190, 0, 36),
			})
			if exportOk and exportButton ~= nil then
				call(exportButton, "SetCallback", exportLogs)
				self.uiObjects.exportButton = exportButton
			end
			local clearOk, clearButton = pcall(components.Button, components, self.contentFrame, {
				text = "Clear log history",
				position = udim2(0, 404, 0, 326),
				size = udim2(0, 170, 0, 36),
			})
			if clearOk and clearButton ~= nil then
				call(clearButton, "SetCallback", clearLogs)
				self.uiObjects.clearButton = clearButton
			end
		end
		if components ~= nil and type(components.Dropdown) == "function" then
			local ok, dropdown = pcall(components.Dropdown, components, self.contentFrame, {
				label = "Log level",
				items = { "ALL", "INFO", "WARN", "ERROR", "DEBUG", "CRITICAL" },
				value = levelFilter,
				position = udim2(1, -190, 0, 326),
				size = udim2(0, 182, 0, 36),
				onChange = function(value)
					levelFilter = tostring(value or "ALL")
					refreshReport()
				end,
			})
			if ok and dropdown ~= nil then
				self.uiObjects.levelFilter = dropdown
			end
		end
		if components ~= nil and type(components.TextBox) == "function" then
			local ok, box = pcall(components.TextBox, components, self.contentFrame, {
				name = "DiagnosticExport",
				text = "",
				placeholder = "Use Prepare log export, then select and copy this text.",
				position = udim2(0, 8, 0, 370),
				size = udim2(1, -16, 0, 180),
				height = 180,
				multiLine = true,
				clearTextOnFocus = false,
			})
			if ok and box ~= nil then
				exportBox = box
				self.uiObjects.exportBox = box
			end
		end
		refreshReport()

		self.initialised = true
		return true
	end

	function self:Enable()
		if self.enabled then return true end
		if not self.initialised then
			local ok, err = self:Init()
			if not ok then return false, err end
		end
		for _, object in pairs(self.uiObjects) do
			call(object, "SetVisible", true)
		end
		local signals = type(context.signals) == "table" and context.signals or {}
		for _, signalName in ipairs({ "ModuleEnabled", "ModuleError", "StartupComplete", "ErrorReported" }) do
			local signal = signals[signalName]
			if signal ~= nil and type(signal.Connect) == "function" then
				local ok, connection = pcall(signal.Connect, signal, refreshReport)
				if ok and connection ~= nil then
					table.insert(self.connections, connection)
				end
			end
		end
		refreshReport()
		self.enabled = true
		return true
	end

	function self:Disable()
		if not self.enabled then return true end
		for _, object in pairs(self.uiObjects) do
			call(object, "SetVisible", false)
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
			exportAvailable = context.logger ~= nil and context.errors ~= nil,
			levelFilter = levelFilter,
			assetStatus = ui and ui.assetStatus or {},
		}
	end

	return self
end

return DiagnosticsModule
