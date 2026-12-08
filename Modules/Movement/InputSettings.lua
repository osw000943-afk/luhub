local InputSettings = {}

local GUIDE = {
	"Mobile: use the left on-screen joystick to move.",
	"Tap the jump button to jump; no speed changes are applied.",
	"Drag on the right side of the screen to move the camera.",
	"Use the action buttons for equipped skills and tools.",
}

local TOGGLES = {
	{ path = "movement.showHud", label = "Show Movement HUD", description = "Display speed, jump power, position and velocity." },
	{ path = "movement.showInputGuide", label = "Show Input Guide", description = "Display the mobile control guide." },
}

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

local function configGet(config, path, fallback)
	if not hasMethod(config, "Get") then
		return fallback
	end
	local ok, value = pcall(config.Get, config, path, fallback)
	if ok and value ~= nil then
		return value
	end
	return fallback
end

function InputSettings.new(first, second)
	local context, options = resolveArgs(first, second)
	local self = {}
	self.context = context
	self.options = options
	self.destroyed = false

	function self:GetGuide()
		return table.move(GUIDE, 1, #GUIDE, 1, {})
	end

	function self:GetToggles()
		local result = {}
		for _, entry in ipairs(TOGGLES) do
			table.insert(result, {
				path = entry.path,
				label = entry.label,
				description = entry.description,
				value = configGet(context and context.config, entry.path, false) == true,
			})
		end
		return result
	end

	function self:IsHudVisible()
		return configGet(context and context.config, "movement.showHud", false) == true
	end

	function self:IsGuideVisible()
		return configGet(context and context.config, "movement.showInputGuide", false) == true
	end

	function self:Refresh()
		return self:GetToggles()
	end

	function self:Destroy()
		self.destroyed = true
		self.context = nil
		return true
	end

	return self
end

InputSettings.GUIDE = GUIDE
InputSettings.TOGGLES = TOGGLES

return InputSettings
