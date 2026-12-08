local HealthMonitor = {}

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

local function requireData(name)
	return requireNode(getChild(findNode("Data", 6), name))
end

local PlayerData = requireData("PlayerData")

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

local function copy(value, seen)
	seen = seen or {}
	if type(value) ~= "table" then
		return value
	end
	if seen[value] then
		return seen[value]
	end
	local result = {}
	seen[value] = result
	for key, child in pairs(value) do
		result[copy(key, seen)] = copy(child, seen)
	end
	return result
end

local function numberValue(value)
	if type(value) == "number" and value == value then
		return value
	end
	if type(value) == "string" then
		local ok, converted = pcall(tonumber, value)
		if ok and converted ~= nil then
			return converted
		end
	end
	return nil
end

local function pick(record, keys)
	if type(record) ~= "table" then
		return nil
	end
	for _, key in ipairs(keys) do
		local ok, value = pcall(function()
			return record[key]
		end)
		if ok and value ~= nil then
			return value
		end
	end
	return nil
end

local HEALTH_KEYS = { "Health", "health", "CurrentHealth", "currentHealth", "HP", "hp" }
local MAX_KEYS = { "MaxHealth", "maxHealth", "MaximumHealth", "maximumHealth", "MaxHP", "maxHP" }

local function healthFromRecord(record, source)
	if type(record) ~= "table" then
		return nil
	end
	local health = pick(record, HEALTH_KEYS)
	local maxHealth = pick(record, MAX_KEYS)
	local humanoid = pick(record, { "Humanoid", "humanoid" })
	if type(humanoid) == "table" then
		if health == nil then
			health = pick(humanoid, HEALTH_KEYS)
		end
		if maxHealth == nil then
			maxHealth = pick(humanoid, MAX_KEYS)
		end
	end
	health = numberValue(health)
	maxHealth = numberValue(maxHealth)
	if health == nil then
		return nil
	end
	if maxHealth == nil or maxHealth <= 0 then
		maxHealth = health
	end
	return {
		health = math.clamp and math.clamp(health, 0, maxHealth) or math.max(0, math.min(health, maxHealth)),
		maxHealth = maxHealth,
		source = source or "PlayerData",
	}
end

local function findRecordHealth(data)
	if type(data) ~= "table" then
		return nil
	end
	local entries = data.entries
	local candidates = {}
	if type(entries) == "table" then
		table.insert(candidates, entries.player)
		table.insert(candidates, entries.localPlayer)
		table.insert(candidates, entries.local_player)
		table.insert(candidates, entries.snapshot)
		table.insert(candidates, entries[1])
		for _, record in pairs(entries) do
			table.insert(candidates, record)
		end
	end
	table.insert(candidates, data.player)
	table.insert(candidates, data.localPlayer)
	table.insert(candidates, data.snapshot)
	table.insert(candidates, data[1])
	for _, record in pairs(data) do
		if record ~= entries then
			table.insert(candidates, record)
		end
	end
	for _, candidate in ipairs(candidates) do
		local result = healthFromRecord(candidate, "PlayerData")
		if result then
			return result
		end
	end
	return nil
end

local function findHumanoid(character)
	if character == nil then
		return nil
	end
	local ok, humanoid = pcall(function()
		return character.Humanoid
	end)
	if ok and humanoid ~= nil then
		return humanoid
	end
	if type(character.FindFirstChild) == "function" then
		local found, child = pcall(character.FindFirstChild, character, "Humanoid", true)
		if found and child ~= nil then
			return child
		end
		local foundSimple, simple = pcall(character.FindFirstChild, character, "Humanoid")
		if foundSimple and simple ~= nil then
			return simple
		end
	end
	return nil
end

local function healthFromCharacter(context)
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
	local character
	if player ~= nil then
		local ok, value = pcall(function()
			return player.Character
		end)
		if ok then
			character = value
		end
	end
	local humanoid = findHumanoid(character)
	if humanoid == nil then
		return nil
	end
	local ok, health = pcall(function()
		return humanoid.Health
	end)
	local maxOk, maxHealth = pcall(function()
		return humanoid.MaxHealth
	end)
	if not ok or not maxOk then
		return nil
	end
	health = numberValue(health)
	maxHealth = numberValue(maxHealth)
	if health == nil or maxHealth == nil then
		return nil
	end
	if maxHealth <= 0 then
		maxHealth = health
	end
	return {
		health = math.clamp and math.clamp(health, 0, maxHealth) or math.max(0, math.min(health, maxHealth)),
		maxHealth = maxHealth,
		source = "Character.Humanoid",
	}
end

function HealthMonitor.new(...)
	local args = table.pack(...)
	local self = {}
	self.context = nil
	self.character = nil
	self.snapshot = { health = 0, maxHealth = 0, percent = 0, available = false, source = "none", timestamp = 0 }
	self.previous = nil
	self.lastDelta = 0
	self.listeners = {}
	self.enabled = false
	self.destroyed = false

	for index = 1, args.n do
		local value = args[index]
		if type(value) == "table" and (type(value.ui) == "table" or type(value.services) == "table" or type(value.config) == "table") then
			self.context = value
		elseif value ~= nil and self.character == nil then
			self.character = value
		end
	end

	local function notify(snapshot, delta)
		for index = #self.listeners, 1, -1 do
			local entry = self.listeners[index]
			if entry ~= nil then
				pcall(entry.callback, snapshot, delta)
			end
		end
	end

	function self:Init(context)
		if context ~= nil then
			self.context = context
		end
		self:Update()
		return true
	end

	function self:Enable()
		self.enabled = true
		self:Update()
		return true
	end

	function self:Disable()
		self.enabled = false
		return true
	end

	function self:Destroy()
		self:Disable()
		self.listeners = {}
		self.destroyed = true
		return true
	end

	function self:GetStatus()
		return {
			name = "HealthMonitor",
			enabled = self.enabled,
			destroyed = self.destroyed,
			available = self.snapshot.available,
			health = self.snapshot.health,
			maxHealth = self.snapshot.maxHealth,
			source = self.snapshot.source,
			listeners = #self.listeners,
		}
	end

	function self:SetCharacter(character)
		self.character = character
		self.previous = nil
		return self:Update()
	end

	function self:Update()
		local result = findRecordHealth(PlayerData)
		if result == nil then
			result = healthFromCharacter(self.context)
		end
		if result == nil and self.character ~= nil then
			local humanoid = findHumanoid(self.character)
			if humanoid ~= nil then
				local ok, health = pcall(function()
					return humanoid.Health
				end)
				local maxOk, maxHealth = pcall(function()
					return humanoid.MaxHealth
				end)
				if ok and maxOk then
					health = numberValue(health)
					maxHealth = numberValue(maxHealth)
					if health ~= nil and maxHealth ~= nil then
						if maxHealth <= 0 then
							maxHealth = health
						end
						result = {
							health = math.clamp and math.clamp(health, 0, maxHealth) or health,
							maxHealth = maxHealth,
							source = "Character.Humanoid",
						}
					end
				end
			end
		end
		local snapshot = {
			health = result and result.health or 0,
			maxHealth = result and result.maxHealth or 0,
			percent = result and result.maxHealth > 0 and (result.health / result.maxHealth) or 0,
			available = result ~= nil,
			source = result and result.source or "none",
			timestamp = now(),
		}
		self.lastDelta = self.previous and (snapshot.health - self.previous) or 0
		self.previous = snapshot.health
		self.snapshot = snapshot
		notify(copy(snapshot), self.lastDelta)
		return snapshot
	end

	self.Sample = self.Update
	self.Read = self.Update
	self.Poll = self.Update

	function self:GetSnapshot()
		return copy(self.snapshot)
	end

	function self:GetHealth()
		return self.snapshot.health
	end

	function self:GetMaxHealth()
		return self.snapshot.maxHealth
	end

	function self:GetPercent()
		return self.snapshot.percent
	end

	function self:GetDelta()
		return self.lastDelta
	end

	function self:GetHistory()
		return {
			{ health = self.snapshot.health, delta = self.lastDelta, timestamp = self.snapshot.timestamp },
		}
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil
		end
		local entry = { callback = callback }
		table.insert(self.listeners, entry)
		return {
			Disconnect = function()
				for index, item in ipairs(self.listeners) do
					if item == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	self.OnChange = self.Subscribe
	return self
end

HealthMonitor.Create = HealthMonitor.new

return HealthMonitor
