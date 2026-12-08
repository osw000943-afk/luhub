local WeaponDetector = {}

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
	if type(os) == "table" and type(os.time) == "function" then
		local ok, value = pcall(os.time)
		if ok and type(value) == "number" then
			return value
		end
	end
	return 0
end

local function isContext(value)
	return type(value) == "table" and (type(value.ui) == "table" or type(value.services) == "table" or type(value.config) == "table")
end

local function lower(value)
	if value == nil then
		return ""
	end
	return tostring(value):lower()
end

local function getPlayer(context)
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
	return player
end

local function isTool(child)
	if child == nil then
		return false
	end
	local okClass, className = pcall(function()
		return child.ClassName
	end)
	if okClass and className == "Tool" then
		return true
	end
	if type(child.IsA) == "function" then
		local ok, value = pcall(child.IsA, child, "Tool")
		if ok and value == true then
			return true
		end
	end
	return false
end

local function toolName(tool)
	if tool == nil then
		return nil
	end
	local ok, name = pcall(function()
		return tool.Name
	end)
	if ok and type(name) == "string" and name ~= "" then
		return name
	end
	return nil
end

local function childrenOf(container)
	if container == nil or type(container.GetChildren) ~= "function" then
		return {}
	end
	local ok, children = pcall(container.GetChildren, container)
	if ok and type(children) == "table" then
		return children
	end
	return {}
end

local function matchRecord(name, record)
	if type(record) ~= "table" then
		return false
	end
	local candidates = { record.name, record.id, record.displayName, record.toolName, record.weaponName }
	if type(record.aliases) == "table" then
		for _, alias in pairs(record.aliases) do
			table.insert(candidates, alias)
		end
	end
	local wanted = lower(name)
	for _, candidate in ipairs(candidates) do
		local value = lower(candidate)
		if value ~= "" and value == wanted then
			return true
		end
	end
	for _, candidate in ipairs(candidates) do
		local value = lower(candidate)
		if #value >= 3 and #wanted >= 3 and string.find(wanted, value, 1, true) then
			return true
		end
	end
	return false
end

function WeaponDetector.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.database = nil
	self.enabled = false
	self.destroyed = false
	self.autoTick = true
	self.detected = {}
	self.lastScan = 0
	self.connection = nil

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif type(value) == "table" and (type(value.GetAll) == "function" or type(value.GetWeapons) == "function" or type(value.All) == "function") then
			self.database = value
		elseif type(value) == "table" and value.autoTick ~= nil then
			self.autoTick = value.autoTick == true
		end
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		self:Scan()
		return true
	end

	function self:Enable()
		self.enabled = true
		if self.autoTick and self.connection == nil then
			local services = self.context and self.context.services
			local runService = services and services.RunService
			local signal = type(runService) == "table" and (runService.Heartbeat or runService.RenderStepped or runService.Stepped) or nil
			if signal ~= nil then
				self.connection = call(self.context and self.context.events and call(self.context.events, "ForModule", "Skills"), "Connect", signal, function()
					self:Scan()
				end)
			end
		end
		self:Scan()
		return true
	end

	function self:Disable()
		self.enabled = false
		call(self.connection, "Disconnect")
		self.connection = nil
		return true
	end

	function self:Destroy()
		self:Disable()
		self.detected = {}
		self.database = nil
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "WeaponDetector",
			enabled = self.enabled,
			destroyed = self.destroyed,
			detected = #self.detected,
			lastScan = self.lastScan,
			names = self:GetNames(),
		}
	end

	function self:SetDatabase(database)
		self.database = database
		self:Scan()
		return database
	end

	function self:GetNames()
		local names = {}
		for _, entry in ipairs(self.detected) do
			table.insert(names, entry.name)
		end
		return names
	end

	function self:GetDetected()
		return self.detected
	end

	self.GetTools = self.GetDetected
	self.GetEquipped = self.GetDetected

	function self:GetCurrent()
		return self.detected[1]
	end

	function self:Scan()
		self.detected = {}
		self.lastScan = now()
		local records = {}
		if self.database ~= nil then
			records = call(self.database, "GetAll") or call(self.database, "GetWeapons") or call(self.database, "All") or {}
		end
		if type(records) ~= "table" then
			records = {}
		end
		local player = getPlayer(self.context)
		local containers = {}
		if player ~= nil then
			local okCharacter, character = pcall(function()
				return player.Character
			end)
			local okBackpack, backpack = pcall(function()
				return player.Backpack
			end)
			if okCharacter then
				table.insert(containers, { container = character, source = "Character" })
			end
			if okBackpack then
				table.insert(containers, { container = backpack, source = "Backpack" })
			end
		end
		for _, item in ipairs(containers) do
			for _, tool in ipairs(childrenOf(item.container)) do
				if isTool(tool) then
					local name = toolName(tool)
					if name ~= nil then
						local record = nil
						for _, candidate in ipairs(records) do
							if matchRecord(name, candidate) then
								record = candidate
								break
							end
						end
						table.insert(self.detected, {
							name = name,
							tool = tool,
							record = record,
							id = record and record.id or nil,
							verified = record and record.verified == true,
							source = item.source,
						})
					end
				end
			end
		end
		return self.detected
	end

	self.Update = self.Scan
	return self
end

WeaponDetector.Create = WeaponDetector.new
WeaponDetector.MatchRecord = matchRecord

return WeaponDetector
