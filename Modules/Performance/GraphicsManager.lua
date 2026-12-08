local GraphicsManager = {}

local MODULE_NAME = "Performance"
local PROPERTIES = {
	"Brightness",
	"FogStart",
	"FogEnd",
	"GlobalShadows",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
}
local PRESETS = {
	Quality = {
		Brightness = 2,
		FogStart = 100,
		FogEnd = 100000,
		GlobalShadows = true,
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
	},
	Balanced = {
		Brightness = 1.5,
		FogStart = 50,
		FogEnd = 100000,
		GlobalShadows = true,
		EnvironmentDiffuseScale = 0.7,
		EnvironmentSpecularScale = 0.7,
	},
	Performance = {
		Brightness = 1.25,
		FogStart = 20,
		FogEnd = 60000,
		GlobalShadows = false,
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.25,
	},
	["Ultra Performance"] = {
		Brightness = 1,
		FogStart = 10,
		FogEnd = 30000,
		GlobalShadows = false,
		EnvironmentDiffuseScale = 0,
		EnvironmentSpecularScale = 0,
	},
}
local PRESET_ORDER = { "Quality", "Balanced", "Performance", "Ultra Performance" }

local function hasMethod(value, name)
	if type(value) ~= "table" then
		if typeof and typeof(value) == "Instance" then
			return type(value[name]) == "function"
		end
		return false
	end
	return type(value[name]) == "function"
end

local function resolveArgs(first, second)
	local context = nil
	local options = {}
	if type(first) == "table" then
		if first.config or first.services or first.ui or first.events or first.logger or first.errors or first.cleanup or first.context then
			context = first
		else
			options = first
		end
	end
	if type(second) == "table" then
		options = second
	end
	if context == nil and type(options.context) == "table" then
		context = options.context
	end
	return context, options
end

function GraphicsManager.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.originals = {}
	self.hasOriginal = {}
	self.preset = nil
	self.applied = false
	self.destroyed = false
	self.lighting = options.lighting or options.Lighting or nil

	if self.lighting == nil then
		local services = context and context.services
		if services and services.Lighting ~= nil then
			self.lighting = services.Lighting
		else
			local ok, service = pcall(function()
				if game == nil then
					return nil
				end
				return game:GetService("Lighting")
			end)
			if ok then
				self.lighting = service
			end
		end
	end

	local function trackProperty(property, original)
		local cleanup = context and context.cleanup
		if hasMethod(cleanup, "RestoreProperty") then
			pcall(cleanup.RestoreProperty, cleanup, options.moduleName or MODULE_NAME, self.lighting, property, original)
		end
	end

	function self:SetLighting(instance)
		if self.applied then
			self:Restore()
		end
		self.lighting = instance
		table.clear(self.originals)
		table.clear(self.hasOriginal)
		return true
	end

	function self:GetLighting()
		return self.lighting
	end

	function self:Snapshot()
		if self.lighting == nil then
			return false, "Lighting is unavailable"
		end
		for _, property in ipairs(PROPERTIES) do
			if not self.hasOriginal[property] then
				local ok, value = pcall(function()
					return self.lighting[property]
				end)
				if ok then
					self.originals[property] = value
					self.hasOriginal[property] = true
				end
			end
		end
		return true
	end

	function self:GetOriginals()
		local result = {}
		for property, value in pairs(self.originals) do
			result[property] = value
		end
		return result
	end

	function self:GetPresets()
		return table.move(PRESET_ORDER, 1, #PRESET_ORDER, 1, {})
	end

	function self:GetPresetValues(name)
		local values = PRESETS[name]
		if type(values) ~= "table" then
			return nil
		end
		local result = {}
		for key, value in pairs(values) do
			result[key] = value
		end
		return result
	end

	function self:GetProperties()
		return table.move(PROPERTIES, 1, #PROPERTIES, 1, {})
	end

	function self:Apply(name)
		if self.destroyed then
			return false, "graphics manager is destroyed"
		end
		if type(name) ~= "string" or PRESETS[name] == nil then
			return false, "unknown preset: " .. tostring(name)
		end
		if self.lighting == nil then
			return false, "Lighting is unavailable"
		end
		self:Snapshot()
		local values = PRESETS[name]
		local changed = 0
		for _, property in ipairs(PROPERTIES) do
			local value = values[property]
			if value ~= nil and self.hasOriginal[property] then
				local ok, err = pcall(function()
					self.lighting[property] = value
				end)
				if ok then
					if self.originals[property] ~= value then
						changed += 1
					end
					trackProperty(property, self.originals[property])
				end
			end
		end
		self.preset = name
		self.applied = true
		return true, changed
	end

	function self:SetPreset(name)
		return self:Apply(name)
	end

	function self:ApplyPreset(name)
		return self:Apply(name)
	end

	function self:GetPreset()
		return self.preset
	end

	function self:IsApplied()
		return self.applied
	end

	function self:Restore()
		if self.lighting == nil then
			self.applied = false
			self.preset = nil
			return false, "Lighting is unavailable"
		end
		local restored = 0
		for _, property in ipairs(PROPERTIES) do
			if self.hasOriginal[property] then
				local ok = pcall(function()
					self.lighting[property] = self.originals[property]
				end)
				if ok then
					restored += 1
				end
			end
		end
		self.applied = false
		self.preset = nil
		return true, restored
	end

	function self:Disable()
		return self:Restore()
	end

	function self:Reset()
		return self:Restore()
	end

	function self:GetSnapshot()
		return {
			preset = self.preset,
			applied = self.applied,
			lightingAvailable = self.lighting ~= nil,
			originals = self:GetOriginals(),
		}
	end

	function self:Destroy()
		self:Restore()
		self.destroyed = true
		self.context = nil
		table.clear(self.originals)
		table.clear(self.hasOriginal)
		return true
	end

	return self
end

GraphicsManager.PRESETS = PRESETS
GraphicsManager.PROPERTIES = PROPERTIES
GraphicsManager.PRESET_ORDER = PRESET_ORDER

return GraphicsManager
