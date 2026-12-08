local StateManager = {}

local function splitPath(path)
	local parts = {}
	if type(path) ~= "string" then
		return parts
	end
	for part in string.gmatch(path, "[^%.]+") do
		table.insert(parts, part)
	end
	return parts
end

local function getPath(source, path)
	local node = source
	for _, key in ipairs(splitPath(path)) do
		if type(node) ~= "table" then
			return nil
		end
		node = node[key]
	end
	return node
end

local function setPath(source, path, value)
	local parts = splitPath(path)
	if #parts == 0 then
		return false
	end
	local node = source
	for index = 1, #parts - 1 do
		local key = parts[index]
		if type(node[key]) ~= "table" then
			node[key] = {}
		end
		node = node[key]
	end
	node[parts[#parts]] = value
	return true
end

local function matches(path, subscription)
	if subscription == path then
		return true
	end
	if subscription == "*" then
		return true
	end
	local prefix = subscription .. "."
	return string.sub(path, 1, #prefix) == prefix
end

function StateManager.new(options)
	options = options or {}
	local self = {}
	self.logger = options.logger
	self.values = {}
	self.listeners = {}
	self.owners = {}

	local function log(level, message, detail)
		if self.logger and self.logger[level] then
			self.logger[level](self.logger, message, detail)
		end
	end

	local function notify(path, value, oldValue)
		for subscription, callbacks in pairs(self.listeners) do
			if matches(path, subscription) then
				for index = #callbacks, 1, -1 do
					local entry = callbacks[index]
					if entry == nil then
						table.remove(callbacks, index)
					elseif not entry.dead then
						local ok, err = pcall(entry.callback, value, path, oldValue)
						if not ok then
							log("Warn", string.format("state listener failed on %s: %s", path, tostring(err)))
						end
					end
				end
			end
		end
	end

	function self:Get(path, fallback)
		local value = getPath(self.values, path)
		if value == nil then
			return fallback
		end
		return value
	end

	function self:Set(path, value, owner)
		if type(path) ~= "string" or path == "" then
			return false, "invalid path"
		end
		local old = getPath(self.values, path)
		if old == value then
			return true
		end
		if not setPath(self.values, path, value) then
			return false, "could not set path"
		end
		if owner then
			self.owners[path] = owner
		end
		notify(path, value, old)
		return true
	end

	function self:Update(path, transform, owner)
		local current = self:Get(path)
		local ok, result = pcall(transform, current)
		if not ok then
			return false, tostring(result)
		end
		return self:Set(path, result, owner)
	end

	function self:Delete(path)
		local parts = splitPath(path)
		if #parts == 0 then
			return false
		end
		local node = self.values
		for index = 1, #parts - 1 do
			node = node and node[parts[index]]
			if type(node) ~= "table" then
				return false
			end
		end
		local old = node[parts[#parts]]
		node[parts[#parts]] = nil
		self.owners[path] = nil
		notify(path, nil, old)
		return true
	end

	function self:Subscribe(path, callback, immediate)
		if type(callback) ~= "function" then
			return nil, "callback is required"
		end
		local entry = { callback = callback, dead = false }
		self.listeners[path] = self.listeners[path] or {}
		table.insert(self.listeners[path], entry)
		if immediate then
			pcall(callback, self:Get(path), path, nil)
		end
		return {
			Disconnect = function()
				entry.dead = true
			end,
			Connected = function()
				return not entry.dead
			end,
		}
	end

	function self:Snapshot()
		return table.clone(self.values)
	end

	function self:ClearOwner(owner)
		for path, pathOwner in pairs(self.owners) do
			if pathOwner == owner then
				self:Delete(path)
			end
		end
	end

	function self:Clear()
		local old = self.values
		self.values = {}
		self.owners = {}
		notify("*", self.values, old)
	end

	function self:Destroy()
		self:Clear()
		self.listeners = {}
		self.logger = nil
	end

	return self
end

return StateManager
