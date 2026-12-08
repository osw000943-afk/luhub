local CombatHUD = {}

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

local function requireSibling(name)
	return requireNode(findNode(name, 3))
end

local HealthMonitor = requireSibling("HealthMonitor")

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

local function isMonitor(value)
	return type(value) == "table" and (type(value.GetSnapshot) == "function" or type(value.Subscribe) == "function" or type(value.Update) == "function")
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
		local ok, object = pcall(components.Label, components, parent, {
			text = opts.text or "",
			Text = opts.text or "",
			name = opts.name or "Label",
			textSize = opts.textSize or 14,
		})
		if ok and object ~= nil then
			local wrapper = { instance = object, kind = "component" }
			function wrapper:SetText(text)
				return call(object, "SetText", text)
			end
			function wrapper:SetVisible(visible)
				return call(object, "SetVisible", visible)
			end
			function wrapper:GetInstance()
				return call(object, "GetInstance") or object
			end
			function wrapper:Destroy()
				return call(object, "Destroy")
			end
			return wrapper
		end
	end
	local label = makeInstance("TextLabel", {
		Name = opts.name or "Label",
		Size = udim2(1, 0, 0, opts.height or 24),
		BackgroundTransparency = 1,
		Text = opts.text or "",
		TextColor3 = opts.color,
		TextSize = opts.textSize or 14,
	}, parent)
	local wrapper = { instance = label, kind = "raw" }
	function wrapper:SetText(text)
		if label ~= nil then
			pcall(function()
				label.Text = tostring(text)
			end)
		end
	end
	function wrapper:SetVisible(visible)
		if label ~= nil then
			pcall(function()
				label.Visible = visible ~= false
			end)
		end
	end
	function wrapper:GetInstance()
		return label
	end
	function wrapper:Destroy()
		if label ~= nil then
			pcall(function()
				label:Destroy()
			end)
		end
	end
	return wrapper
end

local function newProgress(parent, opts)
	opts = opts or {}
	local components = opts.context and opts.context.ui and opts.context.ui.components
	if type(components) == "table" and type(components.Progress) == "function" then
		local ok, object = pcall(components.Progress, components, parent, {
			label = opts.label or "",
			value = opts.value or 0,
		})
		if ok and object ~= nil then
			local wrapper = { instance = object, kind = "component" }
			function wrapper:SetValue(value)
				return call(object, "SetValue", value)
			end
			function wrapper:SetLabel(text)
				return call(object, "SetLabel", text)
			end
			function wrapper:SetVisible(visible)
				return call(object, "SetVisible", visible)
			end
			function wrapper:GetInstance()
				return call(object, "GetInstance") or object
			end
			function wrapper:Destroy()
				return call(object, "Destroy")
			end
			return wrapper
		end
	end
	local root = makeInstance("Frame", {
		Name = opts.name or "Progress",
		Size = udim2(1, 0, 0, opts.height or 18),
		BackgroundColor3 = opts.backgroundColor,
		BackgroundTransparency = 0.6,
	}, parent)
	local fill = makeInstance("Frame", {
		Name = "Fill",
		Size = udim2(0, 0, 1, 0),
		BackgroundColor3 = opts.color,
		BackgroundTransparency = 0.1,
	}, root)
	local label = newText(root, { context = opts.context, text = opts.label or "", height = 16, name = "ProgressLabel", color = opts.textColor })
	local wrapper = { instance = root, kind = "raw", fill = fill }
	function wrapper:SetValue(value)
		local ratio = tonumber(value) or 0
		ratio = math.max(0, math.min(1, ratio))
		if fill ~= nil then
			pcall(function()
				fill.Size = udim2(ratio, 0, 1, 0)
			end)
		end
	end
	function wrapper:SetLabel(text)
		label:SetText(text)
	end
	function wrapper:SetVisible(visible)
		if root ~= nil then
			pcall(function()
				root.Visible = visible ~= false
			end)
		end
	end
	function wrapper:GetInstance()
		return root
	end
	function wrapper:Destroy()
		label:Destroy()
		if root ~= nil then
			pcall(function()
				root:Destroy()
			end)
		end
	end
	return wrapper
end

local function findWeaponName(context)
	local services = context and context.services
	local player = services and services.LocalPlayer
	if player == nil and services and type(services.Players) == "table" then
		local ok, value = pcall(function()
			return services.Players.LocalPlayer
		end)
		if ok then
			player = value
		end
	end
	local character, backpack
	if player ~= nil then
		local okCharacter, valueCharacter = pcall(function()
			return player.Character
		end)
		if okCharacter then
			character = valueCharacter
		end
		local okBackpack, valueBackpack = pcall(function()
			return player.Backpack
		end)
		if okBackpack then
			backpack = valueBackpack
		end
	end
	local function scan(container)
		if container == nil or type(container.GetChildren) ~= "function" then
			return nil
		end
		local ok, children = pcall(container.GetChildren, container)
		if not ok or type(children) ~= "table" then
			return nil
		end
		for _, child in ipairs(children) do
			local isTool = false
			local okClass, className = pcall(function()
				return child.ClassName
			end)
			if okClass and className == "Tool" then
				isTool = true
			end
			if not isTool and type(child.IsA) == "function" then
				local okIsA, value = pcall(child.IsA, child, "Tool")
				isTool = okIsA and value == true
			end
			if isTool then
				local okName, name = pcall(function()
					return child.Name
				end)
				if okName and type(name) == "string" and name ~= "" then
					return name
				end
			end
		end
		return nil
	end
	return scan(character) or scan(backpack) or "None"
end

function CombatHUD.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.parent = nil
	self.monitor = nil
	self.root = nil
	self.healthBar = nil
	self.timerLabel = nil
	self.weaponLabel = nil
	self.statusLabel = nil
	self.enabled = false
	self.destroyed = false
	self.built = false
	self.sessionStart = now()
	self.snapshot = { health = 0, maxHealth = 0, percent = 0, available = false, source = "none" }
	self.weaponName = "None"

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif isMonitor(value) then
			self.monitor = value
		elseif value ~= nil and self.parent == nil then
			self.parent = value
		end
	end
	if self.monitor == nil and HealthMonitor ~= nil and type(HealthMonitor.new) == "function" then
		self.monitor = HealthMonitor.new(self.context)
	end

	local function build()
		if self.built then
			return true
		end
		if self.parent == nil and self.context ~= nil then
			self.parent = call(self.context.ui and self.context.ui.window, "GetContentFrame", "pvp")
		end
		local accent = themeColor(self.context, readConfig(self.context, "pvp.crosshairColor", "Accent"))
		self.root = makeInstance("Frame", {
			Name = "CombatHUD",
			Size = udim2(0, 300, 0, 150),
			Position = udim2(0, 16, 1, -166),
			BackgroundColor3 = themeColor(self.context, "Surface"),
			BackgroundTransparency = 0.35,
			Visible = false,
		}, self.parent)
		if self.root == nil then
			return false
		end
		self.title = newText(self.root, { context = self.context, text = "Combat Information", name = "Title", height = 24, color = accent })
		self.healthBar = newProgress(self.root, { context = self.context, label = "Health: N/A", name = "HealthBar", color = themeColor(self.context, "Success") })
		self.timerLabel = newText(self.root, { context = self.context, text = "Session: 00:00", name = "SessionTimer", height = 22 })
		self.weaponLabel = newText(self.root, { context = self.context, text = "Weapon: None", name = "WeaponName", height = 22 })
		self.statusLabel = newText(self.root, { context = self.context, text = "Informational only", name = "Status", height = 22 })
		self.built = true
		self:Update()
		return true
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		if self.monitor ~= nil and type(self.monitor.Init) == "function" then
			call(self.monitor, "Init", self.context)
		end
		build()
		return true
	end

	function self:Enable()
		self.enabled = true
		self.sessionStart = now()
		build()
		if self.monitor ~= nil and type(self.monitor.Enable) == "function" then
			call(self.monitor, "Enable")
		end
		self:Update()
		return true
	end

	function self:Disable()
		self.enabled = false
		if self.monitor ~= nil and type(self.monitor.Disable) == "function" then
			call(self.monitor, "Disable")
		end
		self:SetVisible(false)
		return true
	end

	function self:Destroy()
		self:Disable()
		if self.monitor ~= nil and type(self.monitor.Destroy) == "function" then
			call(self.monitor, "Destroy")
		end
		for _, view in ipairs({ self.title, self.healthBar, self.timerLabel, self.weaponLabel, self.statusLabel }) do
			if view ~= nil then
				call(view, "Destroy")
			end
		end
		if self.root ~= nil then
			pcall(function()
				self.root:Destroy()
			end)
		end
		self.root = nil
		self.built = false
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "CombatHUD",
			enabled = self.enabled,
			destroyed = self.destroyed,
			built = self.built,
			health = self.snapshot.health,
			maxHealth = self.snapshot.maxHealth,
			weapon = self.weaponName,
			sessionElapsed = self:GetSessionElapsed(),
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
	end

	function self:SetSessionStart(timestamp)
		self.sessionStart = tonumber(timestamp) or now()
		return self.sessionStart
	end

	function self:GetSessionElapsed()
		return math.max(0, now() - self.sessionStart)
	end

	function self:SetWeaponName(name)
		self.weaponName = type(name) == "string" and name or "None"
		if self.weaponLabel ~= nil then
			self.weaponLabel:SetText("Weapon: " .. self.weaponName)
		end
		return self.weaponName
	end

	function self:SetHealth(health, maxHealth)
		local current = tonumber(health) or 0
		local maximum = tonumber(maxHealth) or math.max(current, 1)
		self.snapshot = {
			health = current,
			maxHealth = maximum,
			percent = maximum > 0 and current / maximum or 0,
			available = true,
			source = "SetHealth",
		}
		return self.snapshot
	end

	function self:Update(snapshot)
		if snapshot == nil and self.monitor ~= nil then
			snapshot = call(self.monitor, "Update") or call(self.monitor, "GetSnapshot")
		end
		if type(snapshot) == "table" then
			self.snapshot = snapshot
		end
		local health = self.snapshot.health or 0
		local maxHealth = self.snapshot.maxHealth or 0
		if self.healthBar ~= nil then
			local ratio = maxHealth > 0 and health / maxHealth or 0
			self.healthBar:SetValue(ratio)
			self.healthBar:SetLabel(string.format("Health: %s / %s", tostring(math.floor(health)), tostring(math.floor(maxHealth))))
		end
		if self.timerLabel ~= nil then
			local elapsed = math.floor(self:GetSessionElapsed())
			self.timerLabel:SetText(string.format("Session: %02d:%02d", math.floor(elapsed / 60), elapsed % 60))
		end
		if self.weaponLabel ~= nil then
			self.weaponLabel:SetText("Weapon: " .. self.weaponName)
		end
		if self.statusLabel ~= nil then
			self.statusLabel:SetText("Informational only - " .. (self.snapshot.source or "none"))
		end
		self:SetVisible(self.enabled and readConfig(self.context, "pvp.showHud", false) == true)
		return self.snapshot
	end

	self.Tick = self.Update
	return self
end

CombatHUD.Create = CombatHUD.new
CombatHUD.FindWeaponName = findWeaponName

return CombatHUD
