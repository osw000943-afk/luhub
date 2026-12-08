local ThemeManager = {}

local THEMES = {
	["Purple Premium"] = {
		Background = "#0B0912",
		Surface = "#171222",
		SecondarySurface = "#211932",
		Accent = "#9B5CFF",
		AccentHighlight = "#B17AFF",
		Text = "#F5F0FF",
		SecondaryText = "#A79CB8",
		Success = "#50DC78",
		Error = "#F03C50",
		Border = "#342944",
	},
	Midnight = {
		Background = "#070A12",
		Surface = "#111827",
		SecondarySurface = "#1B263B",
		Accent = "#4F8CFF",
		AccentHighlight = "#7BA7FF",
		Text = "#EAF0FF",
		SecondaryText = "#93A4BF",
		Success = "#3BD17A",
		Error = "#FF4D5E",
		Border = "#233149",
	},
	["Cyber Blue"] = {
		Background = "#050D1A",
		Surface = "#0B1B2E",
		SecondarySurface = "#12304A",
		Accent = "#00C8FF",
		AccentHighlight = "#5BE3FF",
		Text = "#E6FAFF",
		SecondaryText = "#8FB6C8",
		Success = "#3CE6A3",
		Error = "#FF4D6D",
		Border = "#1A4A66",
	},
	Crimson = {
		Background = "#120608",
		Surface = "#21090E",
		SecondarySurface = "#3A0F18",
		Accent = "#E63946",
		AccentHighlight = "#FF6B75",
		Text = "#FFF0F1",
		SecondaryText = "#C79AA0",
		Success = "#57D98A",
		Error = "#FF3B3B",
		Border = "#5A1C26",
	},
}

local THEME_ORDER = { "Purple Premium", "Midnight", "Cyber Blue", "Crimson" }

local COLOUR_KEYS = {
	"Background",
	"Surface",
	"SecondarySurface",
	"Accent",
	"AccentHighlight",
	"Text",
	"SecondaryText",
	"Success",
	"Error",
	"Border",
}

local DEFAULT_THEME = "Purple Premium"
local colourCache = {}

local function colorFromHex(hex)
	if type(hex) ~= "string" then
		return nil
	end
	local cached = colourCache[hex]
	if cached ~= nil then
		return cached
	end
	local clean = hex:gsub("^#", "")
	if type(Color3) == "table" and type(Color3.fromHex) == "function" then
		local ok, value = pcall(Color3.fromHex, clean)
		if ok and value ~= nil then
			colourCache[hex] = value
			return value
		end
	end
	local r = tonumber(clean:sub(1, 2), 16) or 0
	local g = tonumber(clean:sub(3, 4), 16) or 0
	local b = tonumber(clean:sub(5, 6), 16) or 0
	if type(Color3) == "table" and type(Color3.new) == "function" then
		local ok, value = pcall(Color3.new, r / 255, g / 255, b / 255)
		if ok and value ~= nil then
			colourCache[hex] = value
			return value
		end
	end
	local fallback = { R = r / 255, G = g / 255, B = b / 255 }
	colourCache[hex] = fallback
	return fallback
end

function ThemeManager.new(context)
	context = context or {}
	local self = {}
	self.context = context
	self.listeners = {}
	self.destroyed = false

	local initial = DEFAULT_THEME
	local config = context.config
	if type(config) == "table" and type(config.Get) == "function" then
		local ok, value = pcall(config.Get, config, "ui.theme")
		if ok and type(value) == "string" and THEMES[value] then
			initial = value
		end
	end
	self.theme = initial

	function self:Get(name, themeName)
		local theme = THEMES[themeName or self.theme] or THEMES[self.theme] or THEMES[DEFAULT_THEME]
		local hex = theme[name]
		if hex == nil then
			hex = THEMES[DEFAULT_THEME][name] or "#FFFFFF"
		end
		return colorFromHex(hex)
	end

	function self:GetTheme(name)
		local themeName = THEMES[name] and name or self.theme
		local source = THEMES[themeName] or THEMES[DEFAULT_THEME]
		local result = { Name = themeName }
		for _, key in ipairs(COLOUR_KEYS) do
			result[key] = colorFromHex(source[key])
		end
		return result
	end

	function self:GetThemes()
		return table.move(THEME_ORDER, 1, #THEME_ORDER, 1, {})
	end

	function self:SetTheme(name)
		if self.destroyed or type(name) ~= "string" or not THEMES[name] then
			return false
		end
		if type(config) == "table" and type(config.Set) == "function" then
			local ok, result, detail = pcall(config.Set, config, "ui.theme", name)
			if not ok then
				return false, tostring(result)
			elseif result == false then
				return false, tostring(detail or "could not save theme preference")
			end
		end
		self.theme = name
		local theme = self:GetTheme(name)
		for index = #self.listeners, 1, -1 do
			local entry = self.listeners[index]
			if entry and entry.active then
				pcall(entry.callback, name, theme)
			end
		end
		return true
	end

	function self:Subscribe(callback)
		if type(callback) ~= "function" then
			return nil
		end
		local entry = { callback = callback, active = true }
		table.insert(self.listeners, entry)
		return {
			Connected = function()
				return entry.active and not self.destroyed
			end,
			Disconnect = function()
				entry.active = false
				for index, item in ipairs(self.listeners) do
					if item == entry then
						table.remove(self.listeners, index)
						break
					end
				end
			end,
		}
	end

	function self:Destroy()
		self.destroyed = true
		self.listeners = {}
		self.context = nil
	end

	return self
end

ThemeManager.Themes = THEMES
ThemeManager.ColourKeys = COLOUR_KEYS

return ThemeManager
