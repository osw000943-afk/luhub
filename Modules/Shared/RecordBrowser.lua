local RecordBrowser = {}
RecordBrowser.__index = RecordBrowser

local UNKNOWN = "Unknown / unverified"
local DataUtils = require(script.Parent.Parent.Parent.Data.DataUtils)

local function loadUI(name)
	local candidates = {
		script.Parent.Parent.Parent.UI,
		script.Parent.Parent.UI,
	}
	for _, folder in ipairs(candidates) do
		local ok, node = pcall(function()
			return folder[name]
		end)
		if ok and node ~= nil then
			local loaded, module = pcall(require, node)
			if loaded and type(module) == "table" then
				return module
			end
		end
	end
	return nil
end

local SearchBar = loadUI("SearchBar")
local Dropdown = loadUI("Dropdown")

local function create(className)
	if type(Instance) ~= "table" or type(Instance.new) ~= "function" then
		return nil
	end
	local ok, instance = pcall(Instance.new, className)
	if ok then
		return instance
	end
	return nil
end

local function assign(instance, property, value)
	if instance == nil then
		return
	end
	pcall(function()
		instance[property] = value
	end)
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
	if value == nil then
		return UNKNOWN
	end
	if type(value) == "boolean" then
		return value and "Yes" or "No"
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
			return UNKNOWN
		end
		return table.concat(parts, ", ")
	end
	return tostring(value)
end

local function recordId(record, index)
	if type(record) ~= "table" then
		return tostring(index)
	end
	for _, key in ipairs({ "id", "key", "name", "title" }) do
		local value = record[key]
		if type(value) == "string" and value ~= "" then
			return value
		end
	end
	return "record_" .. tostring(index)
end

local function haystack(record, fields)
	local parts = {}
	for _, field in ipairs(fields) do
		local value = record[field]
		if value ~= nil then
			table.insert(parts, tostring(value))
		end
	end
	return string.lower(table.concat(parts, " "))
end

function RecordBrowser.new(context, options)
	options = options or {}
	local self = setmetatable({}, RecordBrowser)
	self.context = context
	self.options = options
	self.title = tostring(options.title or "Records")
	self.searchFields = options.searchFields or { "id", "title", "name", "description" }
	self.filterField = options.filterField
	self.records = {}
	self.rows = {}
	self.selectedId = nil
	self.query = ""
	self.filterValue = "All"
	self.destroyed = false
	self.portrait = false
	self.connections = {}


	local parent = options.parent
	self.root = create("Frame")
	assign(self.root, "Name", options.name or "RecordBrowser")
	assign(self.root, "Size", udim2(1, 0, 1, 0))
	assign(self.root, "Position", udim2(0, 0, 0, 0))
	assign(self.root, "BackgroundTransparency", 1)
	assign(self.root, "Parent", parent)

	self.toolbar = create("Frame")
	assign(self.toolbar, "Name", "Toolbar")
	assign(self.toolbar, "Size", udim2(1, -16, 0, 40))
	assign(self.toolbar, "Position", udim2(0, 8, 0, 4))
	assign(self.toolbar, "BackgroundTransparency", 1)
	assign(self.toolbar, "Parent", self.root)

	self.search = nil
	if SearchBar ~= nil and type(SearchBar.new) == "function" then
		self.search = SearchBar.new(self.toolbar, {
			placeholder = options.placeholder or ("Search " .. self.title),
			context = context,
			size = udim2(1, self.filterField and -220 or -8, 0, 36),
			position = udim2(0, 0, 0, 0),
			onChange = function(text)
				self.query = string.lower(tostring(text or ""))
				self:Refresh()
			end,
		})
	end

	self.filter = nil
	if self.filterField ~= nil and Dropdown ~= nil and type(Dropdown.new) == "function" then
		self.filter = Dropdown.new(self.toolbar, {
			label = options.filterLabel or "Filter",
			items = { "All" },
			value = "All",
			context = context,
			size = udim2(0, 210, 0, 36),
			position = udim2(1, -210, 0, 0),
			onChange = function(value)
				self.filterValue = tostring(value or "All")
				self:Refresh()
			end,
		})
	end

	self.listFrame = create("ScrollingFrame") or create("Frame")
	assign(self.listFrame, "Name", "List")
	assign(self.listFrame, "BackgroundTransparency", 0.25)
	assign(self.listFrame, "BorderSizePixel", 0)
	assign(self.listFrame, "ScrollBarThickness", 4)
	assign(self.listFrame, "CanvasSize", udim2(0, 0, 0, 0))
	assign(self.listFrame, "Parent", self.root)

	self.detailFrame = create("Frame")
	assign(self.detailFrame, "Name", "Detail")
	assign(self.detailFrame, "BackgroundTransparency", 0.15)
	assign(self.detailFrame, "BorderSizePixel", 0)
	assign(self.detailFrame, "Parent", self.root)

	self.detailTitle = create("TextLabel")
	assign(self.detailTitle, "Name", "DetailTitle")
	assign(self.detailTitle, "Size", udim2(1, -24, 0, 28))
	assign(self.detailTitle, "Position", udim2(0, 12, 0, 10))
	assign(self.detailTitle, "BackgroundTransparency", 1)
	assign(self.detailTitle, "TextSize", 17)
	assign(self.detailTitle, "TextXAlignment", Enum.TextXAlignment.Left)
	assign(self.detailTitle, "Text", "Select a record")
	assign(self.detailTitle, "Parent", self.detailFrame)

	self.detailBody = create("TextLabel")
	assign(self.detailBody, "Name", "DetailBody")
	assign(self.detailBody, "Size", udim2(1, -24, 1, -52))
	assign(self.detailBody, "Position", udim2(0, 12, 0, 42))
	assign(self.detailBody, "BackgroundTransparency", 1)
	assign(self.detailBody, "TextSize", 13)
	assign(self.detailBody, "TextXAlignment", Enum.TextXAlignment.Left)
	assign(self.detailBody, "TextYAlignment", Enum.TextYAlignment.Top)
	assign(self.detailBody, "TextWrapped", true)
	assign(self.detailBody, "Text", options.emptyDetail or "Pick a record on the left to see fields.")
	assign(self.detailBody, "Parent", self.detailFrame)

	self.statusLabel = create("TextLabel")
	assign(self.statusLabel, "Name", "Status")
	assign(self.statusLabel, "Size", udim2(1, -24, 0, 20))
	assign(self.statusLabel, "Position", udim2(0, 12, 1, -24))
	assign(self.statusLabel, "BackgroundTransparency", 1)
	assign(self.statusLabel, "TextSize", 12)
	assign(self.statusLabel, "TextXAlignment", Enum.TextXAlignment.Left)
	assign(self.statusLabel, "Text", "")
	assign(self.statusLabel, "Parent", self.detailFrame)

	function self:UpdateLayout()
		if self.destroyed then
			return
		end
		local mobile = self.context and self.context.ui and self.context.ui.mobile
		local portrait = false
		if type(mobile) == "table" and type(mobile.IsPortrait) == "function" then
			local ok, value = pcall(mobile.IsPortrait, mobile)
			portrait = ok and value == true
		end
		self.portrait = portrait
		if portrait then
			assign(self.listFrame, "Size", udim2(1, -16, 0.5, -46))
			assign(self.listFrame, "Position", udim2(0, 8, 0, 50))
			assign(self.detailFrame, "Size", udim2(1, -16, 0.5, -60))
			assign(self.detailFrame, "Position", udim2(0, 8, 0.5, 46))
		else
			assign(self.listFrame, "Size", udim2(0.5, -12, 1, -58))
			assign(self.listFrame, "Position", udim2(0, 8, 0, 50))
			assign(self.detailFrame, "Size", udim2(0.5, -12, 1, -58))
			assign(self.detailFrame, "Position", udim2(0.5, 4, 0, 50))
		end
	end

	local function matches(record)
		if self.query ~= "" and not string.find(haystack(record, self.searchFields), self.query, 1, true) then
			return false
		end
		if self.filterField ~= nil and self.filterValue ~= "All" then
			local value = record[self.filterField]
			if textOf(value) ~= self.filterValue then
				return false
			end
		end
		return true
	end

	function self:GetVisible()
		local result = {}
		for index, record in ipairs(self.records) do
			if matches(record) then
				table.insert(result, { index = index, record = record, id = recordId(record, index) })
			end
		end
		return result
	end

	local function clearRows()
		for _, row in ipairs(self.rows) do
			call(row, "Destroy")
		end
		self.rows = {}
	end

	function self:SetRecords(records)
		if type(records) ~= "table" then
			return nil, "records must be a table"
		end
		self.records = DataUtils.All(records)
		if self.filter ~= nil and self.filterField ~= nil then
			local values = { "All" }
			local seen = { All = true }
			for index, record in ipairs(self.records) do
				if type(record) == "table" then
					local value = textOf(record[self.filterField])
					if value ~= UNKNOWN and not seen[value] then
						seen[value] = true
						table.insert(values, value)
					end
				end
			end
			call(self.filter, "SetItems", values)
			call(self.filter, "SetValue", self.filterValue)
		end
		self:Refresh()
		return #self.records
	end

	function self:Refresh()
		if self.destroyed then
			return 0
		end
		clearRows()
		local visible = self:GetVisible()
		local components = self.context and self.context.ui and self.context.ui.components
		local rowHeight = self.portrait and 36 or 34
		for index, entry in ipairs(visible) do
			local label = textOf(entry.record.title or entry.record.name or entry.id)
			local marker = entry.record.verified == true and "" or "  ?"
			local row
			if type(components) == "table" and type(components.Button) == "function" then
				row = components:Button(self.listFrame, {
					name = "Row_" .. entry.id,
					text = label .. marker,
					size = udim2(1, -8, 0, rowHeight - 2),
					position = udim2(0, 4, 0, (index - 1) * rowHeight + 4),
					height = rowHeight - 2,
					textSize = 13,
					active = false,
				})
				if row ~= nil then
					row:SetCallback(function()
						self:Select(entry.id)
					end)
				end
			end
			if row == nil then
				local button = create("TextButton")
				assign(button, "Name", "Row_" .. entry.id)
				assign(button, "Text", label)
				assign(button, "Size", udim2(1, -8, 0, rowHeight - 2))
				assign(button, "Position", udim2(0, 4, 0, (index - 1) * rowHeight + 4))
				assign(button, "Parent", self.listFrame)
				local signal = button.MouseButton1Click
				if signal ~= nil and type(signal.Connect) == "function" then
					local ok, connection = pcall(signal.Connect, signal, function()
						self:Select(entry.id)
					end)
					if ok then
						table.insert(self.connections, connection)
					end
				end
				row = {
					SetActive = function(_, active)
						assign(button, "Active", active == true)
					end,
					Destroy = function()
						pcall(function()
							button:Destroy()
						end)
					end,
				}
			end
			table.insert(self.rows, row)
		end
		assign(self.listFrame, "CanvasSize", udim2(0, 0, 0, math.max(#visible * rowHeight + 8, 40)))
		local total = #self.records
		assign(
			self.statusLabel,
			"Text",
			string.format("%d of %d records%s", #visible, total, self.filterValue ~= "All" and (" - filter: " .. self.filterValue) or "")
		)
		if #visible == 0 then
			self.selectedId = nil
			assign(self.detailTitle, "Text", total == 0 and "No records available" or "No matching records")
			assign(
				self.detailBody,
				"Text",
				total == 0
					and "No local records are available for this catalog."
					or "Try a different search or clear the selected filters."
			)
		end
		call(self, "Select", self.selectedId)
		return #visible
	end

	function self:Select(id)
		if self.destroyed or id == nil then
			return nil
		end
		local chosen = nil
		for index, record in ipairs(self.records) do
			if recordId(record, index) == id then
				chosen = record
				break
			end
		end
		if chosen == nil then
			return nil
		end
		self.selectedId = id
		for index, entry in ipairs(self:GetVisible()) do
			local row = self.rows[index]
			if row ~= nil and type(row.SetActive) == "function" then
				pcall(row.SetActive, row, entry.id == id)
			end
		end
		assign(self.detailTitle, "Text", textOf(chosen.title or chosen.name or id))
		local lines = {}
		for _, field in ipairs(self.options.details or {}) do
			local value = chosen[field.key]
			local rendered = field.format ~= nil and field.format(value, chosen) or textOf(value)
			table.insert(lines, string.format("%s: %s", field.label or field.key, rendered))
		end
		table.insert(lines, string.format("Verified: %s", chosen.verified == true and "yes" or "no"))
		table.insert(lines, string.format("Source: %s", textOf(chosen.source or self.options.source)))
		table.insert(lines, string.format("Last updated: %s", textOf(chosen.lastUpdated)))
		local extra = self.options.describe
		if type(extra) == "function" then
			local ok, more = pcall(extra, chosen)
			if ok and type(more) == "string" and more ~= "" then
				table.insert(lines, "")
				table.insert(lines, more)
			end
		end
		assign(self.detailBody, "Text", table.concat(lines, "\n"))
		return chosen
	end

	function self:GetSelected()
		return self.selectedId
	end

	function self:GetCount()
		return #self.records
	end

	function self:SetFilter(value)
		self.filterValue = tostring(value or "All")
		if self.filter ~= nil then
			call(self.filter, "SetValue", self.filterValue)
		end
		return self:Refresh()
	end

	function self:GetInstance()
		return self.root
	end

	function self:Destroy()
		if self.destroyed then
			return
		end
		self.destroyed = true
		clearRows()
		for _, connection in ipairs(self.connections) do
			if type(connection.Disconnect) == "function" then
				pcall(connection.Disconnect, connection)
			end
		end
		self.connections = {}
		call(self.search, "Destroy")
		call(self.filter, "Destroy")
		for _, instance in ipairs({ self.root, self.toolbar, self.listFrame, self.detailFrame, self.detailTitle, self.detailBody, self.statusLabel }) do
			if instance ~= nil and type(instance.Destroy) == "function" then
				pcall(instance.Destroy, instance)
			end
		end
		self.search = nil
		self.filter = nil
		self.records = {}
	end

	local mobile = context and context.ui and context.ui.mobile
	if type(mobile) == "table" and type(mobile.Subscribe) == "function" then
		local ok, connection = pcall(mobile.Subscribe, mobile, function()
			self:UpdateLayout()
		end)
		if ok and connection ~= nil then
			table.insert(self.connections, connection)
		end
	end
	self:UpdateLayout()
	return self
end

return RecordBrowser
