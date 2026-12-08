local CombatStats = {}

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

local function isContext(value)
	return type(value) == "table" and (type(value.ui) == "table" or type(value.services) == "table" or type(value.config) == "table")
end

local function isMonitor(value)
	return type(value) == "table" and (type(value.GetSnapshot) == "function" or type(value.Subscribe) == "function" or type(value.Update) == "function")
end

function CombatStats.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.monitor = nil
	self.damageTaken = 0
	self.healing = 0
	self.samples = 0
	self.lastHealth = nil
	self.lastDelta = 0
	self.lastSource = "none"
	self.enabled = false
	self.destroyed = false
	self.subscription = nil
	self.listeners = {}

	for index = 1, args.n do
		local value = args[index]
		if isContext(value) then
			self.context = value
		elseif isMonitor(value) then
			self.monitor = value
		end
	end
	if self.monitor == nil and HealthMonitor ~= nil and type(HealthMonitor.new) == "function" then
		self.monitor = HealthMonitor.new(self.context)
	end

	function self:Reset()
		self.damageTaken = 0
		self.healing = 0
		self.samples = 0
		self.lastHealth = nil
		self.lastDelta = 0
		self.lastSource = "none"
		return true
	end

	function self:GetStats()
		return {
			damageTaken = self.damageTaken,
			healing = self.healing,
			samples = self.samples,
			lastDelta = self.lastDelta,
			lastHealth = self.lastHealth,
			source = self.lastSource,
			verified = false,
		}
	end

	self.GetSnapshot = self.GetStats
	self.GetTotals = self.GetStats

	function self:GetDamageTaken()
		return self.damageTaken
	end

	function self:GetHealing()
		return self.healing
	end

	function self:Subscribe(callback)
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

	self.OnChange = self.Subscribe

	function self:Observe(snapshot, delta)
		if type(snapshot) ~= "table" then
			return self:GetStats()
		end
		local current = tonumber(snapshot.health)
		local provided = tonumber(delta)
		if self.lastHealth == nil and current ~= nil and provided ~= nil then
			self.lastHealth = current - provided
		end
		if current ~= nil and self.lastHealth ~= nil then
			local change = current - self.lastHealth
			self.lastDelta = change
			if change < 0 then
				self.damageTaken += -change
			elseif change > 0 then
				self.healing += change
			end
		end
		if current ~= nil then
			self.lastHealth = current
		end
		self.samples += 1
		self.lastSource = snapshot.source or self.lastSource
		local stats = self:GetStats()
		for _, callback in ipairs(table.move(self.listeners, 1, #self.listeners, 1, {})) do
			pcall(callback, stats)
		end
		return stats
	end

	self.Record = self.Observe

	function self:Update()
		if self.monitor ~= nil then
			local snapshot = call(self.monitor, "Update") or call(self.monitor, "GetSnapshot")
			if type(snapshot) == "table" then
				self:Observe(snapshot, call(self.monitor, "GetDelta"))
			end
		end
		return self:GetStats()
	end

	local function attach(self)
		if self.subscription ~= nil or self.monitor == nil or type(self.monitor.Subscribe) ~= "function" then
			return
		end
		self.subscription = self.monitor:Subscribe(function(snapshot, delta)
			self:Observe(snapshot, delta)
		end)
		if self.subscription ~= nil and self.context ~= nil then
			call(self.context.cleanup, "TrackConnection", "PvP", self.subscription)
		end
	end

	local function detach(self)
		if self.subscription ~= nil then
			call(self.subscription, "Disconnect")
			self.subscription = nil
		end
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		if self.monitor ~= nil and type(self.monitor.Init) == "function" then
			call(self.monitor, "Init", self.context)
		end
		self:Update()
		return true
	end

	function self:Enable()
		self.enabled = true
		if self.monitor ~= nil and type(self.monitor.Enable) == "function" then
			call(self.monitor, "Enable")
		end
		attach(self)
		self:Update()
		return true
	end

	function self:Disable()
		self.enabled = false
		detach(self)
		return true
	end

	function self:Destroy()
		self:Disable()
		self.listeners = {}
		self.monitor = nil
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "CombatStats",
			enabled = self.enabled,
			destroyed = self.destroyed,
			damageTaken = self.damageTaken,
			healing = self.healing,
			samples = self.samples,
		}
	end

	return self
end

CombatStats.Create = CombatStats.new

return CombatStats
