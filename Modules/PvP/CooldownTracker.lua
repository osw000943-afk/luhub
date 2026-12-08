local CooldownTracker = {}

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
	for _ = 1, depth or 6 do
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

local function now()
	if type(os) == "table" then
		if type(os.clock) == "function" then
			local ok, value = pcall(os.clock)
			if ok and type(value) == "number" then
				return value
			end
		end
		if type(os.time) == "function" then
			local ok, value = pcall(os.time)
			if ok and type(value) == "number" then
				return value
			end
		end
	end
	return 0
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

local function readConfig(context, path, fallback)
	local value = call(context and context.config, "Get", path, fallback)
	return value == nil and fallback or value
end

local function themeColor(context, name, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(name) == "table" then
		return name
	end
	if type(name) == "string" then
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local function newText(parent, opts)
	opts = opts or {}
	local components = opts.context and opts.context.ui and opts.context.ui.components
	if type(components) == "table" and type(components.Label) == "function" then
		local ok, object = pcall(components.Label, components, parent, { text = opts.text or "", Text = opts.text or "", name = opts.name or "Label" })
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
		Name = opts.name or "Label",
		Size = udim2(1, 0, 0, opts.height or 18),
		BackgroundTransparency = 1,
		Text = opts.text or "",
		TextColor3 = opts.color,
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

local function newBar(parent, opts)
	opts = opts or {}
	local components = opts.context and opts.context.ui and opts.context.ui.components
	if type(components) == "table" and type(components.Progress) == "function" then
		local ok, object = pcall(components.Progress, components, parent, { label = opts.label or "", value = 0 })
		if ok and object ~= nil then
			return {
				instance = object,
				SetValue = function(_, value)
					return call(object, "SetValue", value)
				end,
				SetLabel = function(_, text)
					return call(object, "SetLabel", text)
				end,
				SetVisible = function(_, visible)
					return call(object, "SetVisible", visible)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
			}
		end
	end
	local root = makeInstance("Frame", {
		Name = opts.name or "CooldownBar",
		Size = udim2(1, 0, 0, opts.height or 22),
		BackgroundTransparency = 0.5,
		BackgroundColor3 = themeColor(opts.context, "SecondarySurface"),
	}, parent)
	local fill = makeInstance("Frame", {
		Name = "Fill",
		Size = udim2(0, 0, 1, 0),
		BackgroundTransparency = 0.1,
		BackgroundColor3 = themeColor(opts.context, "Accent"),
	}, root)
	local label = newText(root, { context = opts.context, text = opts.label or "", name = "CooldownLabel", color = themeColor(opts.context, "Text") })
	return {
		instance = root,
		SetValue = function(_, value)
			if fill ~= nil then
				pcall(function()
					fill.Size = udim2(math.max(0, math.min(1, tonumber(value) or 0)), 0, 1, 0)
				end)
			end
		end,
		SetLabel = function(_, text)
			label:SetText(text)
		end,
		SetVisible = function(_, visible)
			if root ~= nil then
				pcall(function()
					root.Visible = visible == true
				end)
			end
		end,
		Destroy = function()
			label:Destroy()
			if root ~= nil then
				pcall(function()
					root:Destroy()
				end)
			end
		end,
	}
end

function CooldownTracker.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.root = nil
	self.title = nil
	self.tracks = {}
	self.order = {}
	self.enabled = false
	self.destroyed = false
	self.autoTick = true
	self.listeners = {}

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif type(value) == "table" and value.autoTick ~= nil then
			self.autoTick = value.autoTick == true
		elseif value ~= nil and self.parent == nil then
			self.parent = value
		end
	end

	local function keyFor(name)
		return tostring(name):lower()
	end

	local function build()
		if self.root ~= nil then
			return true
		end
		if self.parent == nil and self.context ~= nil then
			self.parent = call(self.context.ui and self.context.ui.window, "GetContentFrame", "pvp")
		end
		self.root = makeInstance("Frame", {
			Name = "CooldownTracker",
			Size = udim2(0, 300, 0, 220),
			Position = udim2(0, 16, 1, -380),
			BackgroundColor3 = themeColor(self.context, "Surface"),
			BackgroundTransparency = 0.35,
			Visible = false,
		}, self.parent)
		if self.root == nil then
			return false
		end
		self.title = newText(self.root, {
			context = self.context,
			text = "Observed cooldowns only",
			name = "CooldownTitle",
			color = themeColor(self.context, "SecondaryText"),
		})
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
		self:SetVisible(false)
		return true
	end

	function self:Destroy()
		self:Disable()
		self:Clear()
		if self.title ~= nil then
			self.title:Destroy()
		end
		if self.root ~= nil then
			pcall(function()
				self.root:Destroy()
			end)
		end
		self.root = nil
		self.listeners = {}
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "CooldownTracker",
			enabled = self.enabled,
			destroyed = self.destroyed,
			tracks = #self.order,
			active = self:CountActive(),
		}
	end

	function self:GetInstance()
		return self.root
	end

	function self:SetVisible(visible)
		if self.root ~= nil then
			pcall(function()
				self.root.Visible = visible == true
			end)
		end
		for _, record in ipairs(self.order) do
			if record.bar ~= nil then
				record.bar:SetVisible(visible == true and record.active)
			end
		end
	end

	function self:OnTrack(callback)
		if type(callback) ~= "function" then
			return nil
		end
		table.insert(self.listeners, callback)
		return {
			Disconnect = function()
				for index, entry in ipairs(self.listeners) do
					if entry == callback then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	function self:Track(name, seconds, options)
		if type(name) ~= "string" or name == "" then
			return nil, "name must be a non-empty string"
		end
		local duration = tonumber(seconds)
		if duration == nil or duration <= 0 then
			return nil, "seconds must be a positive number"
		end
		options = type(options) == "table" and options or {}
		local key = keyFor(name)
		local previous = self.tracks[key]
		if previous ~= nil then
			self:Cancel(name)
		end
		build()
		local startedAt = tonumber(options.startedAt) or now()
		local record = {
			name = name,
			id = name,
			key = key,
			duration = duration,
			startedAt = startedAt,
			endsAt = startedAt + duration,
			remaining = duration,
			active = true,
			verified = false,
			source = "Track(name, seconds)",
		}
		function record:Remaining()
			return math.max(0, record.endsAt - now())
		end
		function record:IsActive()
			return record.active and record:Remaining() > 0
		end
		function record:Cancel()
			return self:Cancel(name)
		end
		function record:Snapshot()
			return {
				name = record.name,
				duration = record.duration,
				startedAt = record.startedAt,
				endsAt = record.endsAt,
				remaining = record:Remaining(),
				active = record:IsActive(),
			}
		end
		if self.root ~= nil then
			record.bar = newBar(self.root, {
				context = self.context,
				name = "Bar_" .. key,
				label = name .. ": " .. tostring(duration) .. "s",
			})
		end
		self.tracks[key] = record
		table.insert(self.order, record)
		self:Update()
		for _, callback in ipairs(table.move(self.listeners, 1, #self.listeners, 1, {})) do
			pcall(callback, record:Snapshot())
		end
		return record
	end

	function self:Get(name)
		if name == nil then
			return nil
		end
		return self.tracks[keyFor(name)]
	end

	function self:GetAll()
		return table.move(self.order, 1, #self.order, 1, {})
	end

	function self:CountActive()
		local count = 0
		for _, record in ipairs(self.order) do
			if record:IsActive() then
				count += 1
			end
		end
		return count
	end

	function self:Cancel(name)
		local key = keyFor(name)
		local record = self.tracks[key]
		if record == nil then
			return false
		end
		record.active = false
		record.remaining = 0
		if record.bar ~= nil then
			record.bar:SetVisible(false)
		end
		for index, item in ipairs(self.order) do
			if item == record then
				table.remove(self.order, index)
				break
			end
		end
		self.tracks[key] = nil
		return true
	end

	function self:Clear()
		for _, record in ipairs(self.order) do
			if record.bar ~= nil then
				record.bar:Destroy()
			end
		end
		self.tracks = {}
		self.order = {}
		return true
	end

	function self:Update()
		local current = now()
		local visible = self.enabled and readConfig(self.context, "pvp.showCooldowns", true) == true
		for _, record in ipairs(self.order) do
			local remaining = math.max(0, record.endsAt - current)
			record.remaining = remaining
			record.active = remaining > 0
			if record.bar ~= nil then
				record.bar:SetValue(record.duration > 0 and remaining / record.duration or 0)
				record.bar:SetLabel(string.format("%s: %.1fs", record.name, remaining))
				record.bar:SetVisible(visible and record.active)
			end
		end
		self:SetVisible(visible)
		return self.order
	end

	return self
end

CooldownTracker.Create = CooldownTracker.new

return CooldownTracker
