local SkillInformation = {}

local function getChild(node, key)
	if node == nil then
		return nil
	end
	if type(node) == "table" then
		return node[key]
	end
	return nil
end

local function findNode(name, depth)
	local node = script
	for _ = 1, depth or 8 do
		if node == nil then
			break
		end
		local found = getChild(node, name)
		if found ~= nil then
			return found
		end
		node = getChild(node, "Parent")
	end
	return nil
end

local function requireNode(node)
	if node == nil then
		return nil
	end
	local ok, result = pcall(require, node)
	if ok then
		return result
	end
	return nil
end

local function call(object, method, ...)
	if object == nil or type(object[method]) ~= "function" then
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
	return { xScale = xScale, xOffset = xOffset, yScale = yScale, yOffset = yOffset }
end

local function makeInstance(className, props, parent)
	local constructor = type(Instance) == "table" and Instance.new or nil
	if type(constructor) ~= "function" then
		return nil
	end
	local ok, instance = pcall(constructor, className)
	if not ok or instance == nil then
		return nil
	end
	for key, value in pairs(props or {}) do
		if value ~= nil then
			pcall(function()
				instance[key] = value
			end)
		end
	end
	if parent ~= nil then
		pcall(function()
			instance.Parent = parent
		end)
	end
	return instance
end

local function isContext(value)
	return type(value) == "table" and (type(value.ui) == "table" or type(value.services) == "table" or type(value.config) == "table")
end

local function themeColor(context, name, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(name) == "string" then
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local function display(value)
	if value == nil or value == "" then
		return "N/A"
	end
	if type(value) == "table" then
		if type(value.text) == "string" then
			return value.text
		end
		if type(value.name) == "string" then
			return value.name
		end
		if value.value ~= nil then
			return tostring(value.value)
		end
		return "N/A"
	end
	return tostring(value)
end

local function awakening(record)
	if type(record) ~= "table" then
		return "N/A"
	end
	if type(record.awakening) == "table" then
		return display(record.awakening.status or record.awakening.name or record.awakening.stage)
	end
	if record.awakening ~= nil then
		return display(record.awakening)
	end
	if type(record.awakened) == "boolean" then
		return record.awakened and "Awakened" or "Not awakened"
	end
	if record.requiresAwakening == true then
		return "Requires awakening"
	end
	return "N/A"
end

local function formatRecord(record, meta)
	if type(record) ~= "table" then
		return { "Informational only - unverified", "No record selected" }
	end
	local verified = record.verified == true
	local source = record.source or meta and meta.source or "unknown"
	local lastUpdated = record.lastUpdated or meta and meta.lastUpdated or "N/A"
	local lines = {
		"Name: " .. display(record.name or record.id),
		"ID: " .. display(record.id),
		"Category: " .. display(record.category or record.type),
		"Keybind: " .. display(record.keybind or record.keyBind or record.hotkey),
		"Description: " .. display(record.description or record.desc),
		"Cooldown: " .. (verified and display(record.cooldown or record.cooldownSeconds) or "N/A"),
		"Damage: " .. (verified and display(record.damage or record.damageValue) or "N/A"),
		"Source: " .. display(source),
		"Last updated: " .. display(lastUpdated),
		"Awakening: " .. awakening(record),
		"Verified: " .. (verified and "Yes" or "No"),
	}
	if not verified then
		table.insert(lines, "Informational only - unverified")
	end
	return lines
end

local function newText(parent, opts)
	opts = opts or {}
	local components = opts.context and opts.context.ui and opts.context.ui.components
	if type(components) == "table" and type(components.Label) == "function" then
		local ok, object = pcall(components.Label, components, parent, {
			text = opts.text or "",
			Text = opts.text or "",
			name = opts.name or "DetailLabel",
		})
		if ok and object ~= nil then
			return {
				instance = object,
				SetText = function(_, text)
					return call(object, "SetText", text)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
			}
		end
	end
	local label = makeInstance("TextLabel", {
		Name = opts.name or "DetailLabel",
		Size = udim2(1, -12, 0, opts.height or 22),
		Position = udim2(0, 6, 0, opts.index and (opts.index - 1) * 24 or 0),
		BackgroundTransparency = 1,
		Text = opts.text or "",
		TextColor3 = themeColor(opts.context, "Text"),
		TextSize = opts.textSize or 13,
	}, parent)
	return {
		instance = label,
		SetText = function(_, text)
			if label ~= nil then
				pcall(function()
					label.Text = tostring(text)
				end)
			end
		end,
		Destroy = function()
			if label ~= nil then
				pcall(function()
					label:Destroy()
				end)
			end
		end,
	}
end

function SkillInformation.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.config = {}
	self.record = nil
	self.database = nil
	self.root = nil
	self.views = {}
	self.lines = {}
	self.enabled = false
	self.destroyed = false
	self.shown = true

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif type(value) == "table" and (value.record ~= nil or value.context ~= nil or value.database ~= nil) then
			self.config = value
			self.context = value.context or self.context
			self.record = value.record
			self.database = value.database
		elseif value ~= nil and self.parent == nil then
			self.parent = value
		end
	end

	local function build()
		if self.root ~= nil then
			return true
		end
		if self.parent == nil and self.context ~= nil then
			self.parent = call(self.context.ui and self.context.ui.window, "GetContentFrame", "skills")
		end
		self.root = makeInstance("Frame", {
			Name = "SkillInformation",
			Size = udim2(0, 360, 0, 340),
			Position = udim2(1, -376, 0, 16),
			BackgroundColor3 = themeColor(self.context, "Surface"),
			BackgroundTransparency = 0.35,
			Visible = false,
		}, self.parent)
		if self.root == nil then
			return false
		end
		self:Update()
		return true
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		build()
		return true
	end

	function self:Enable()
		self.enabled = true
		build()
		self:Update()
		return true
	end

	function self:Disable()
		self.enabled = false
		self:Hide()
		return true
	end

	function self:Destroy()
		self:Disable()
		for _, view in ipairs(self.views) do
			call(view, "Destroy")
		end
		self.views = {}
		if self.root ~= nil then
			pcall(function()
				self.root:Destroy()
			end)
		end
		self.root = nil
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "SkillInformation",
			enabled = self.enabled,
			destroyed = self.destroyed,
			visible = self.shown,
			record = self.record and self.record.id or nil,
			lines = #self.lines,
		}
	end

	function self:GetInstance()
		return self.root
	end

	function self:GetLines()
		return table.move(self.lines, 1, #self.lines, 1, {})
	end

	function self:GetText()
		return table.concat(self:GetLines(), "\n")
	end

	function self:SetRecord(record, database)
		self.record = type(record) == "table" and record or nil
		if database ~= nil then
			self.database = database
		end
		self:Update()
		return self.record
	end

	function self:Show(record)
		if record ~= nil then
			self:SetRecord(record)
		end
		self.shown = true
		build()
		self:Update()
		return true
	end

	function self:Hide()
		self.shown = false
		self:Update()
		return true
	end

	function self:Clear()
		self.record = nil
		self.lines = {}
		self:Update()
		return true
	end

	function self:Update(record)
		if record ~= nil then
			self.record = type(record) == "table" and record or nil
		end
		local info = self.database and call(self.database, "GetMetadata") or nil
		self.lines = formatRecord(self.record, info)
		for index, line in ipairs(self.lines) do
			local view = self.views[index]
			if view == nil then
				view = newText(self.root, { context = self.context, text = line, name = "Detail" .. tostring(index), index = index })
				table.insert(self.views, view)
			end
			view:SetText(line)
		end
		for index = #self.views, #self.lines + 1, -1 do
			call(self.views[index], "Destroy")
			table.remove(self.views, index)
		end
		if self.root ~= nil then
			pcall(function()
				self.root.Visible = self.shown and self.enabled
			end)
		end
		return self.lines
	end

	return self
end

SkillInformation.Create = SkillInformation.new
SkillInformation.FormatRecord = formatRecord
SkillInformation.Format = formatRecord

return SkillInformation
