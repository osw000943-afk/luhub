local Defaults = {}

Defaults.CONFIG_VERSION = 6

Defaults.Values = {
	version = 6,
	app = { name = "Luhub", build = "Blox Fruits", version = "6.0.0" },
	assets = {
		menu = "",
		background = "",
		useMenuImage = true,
		useBackgroundImage = true,
		backgroundOverlay = 0.55,
		preload = true,
	},
	ui = {
		theme = "Purple Premium",
		scale = 1,
		animationSpeed = 1,
		transparency = 0.06,
		cornerRadius = 16,
		mobileLayout = "auto",
		sidebarCompact = false,
		showFpsInHeader = true,
	},
	notifications = {
		enabled = true,
		duration = 4,
		maxVisible = 5,
		position = "TopRight",
		sound = false,
	},
	farm = {
		autoRefresh = true,
		refreshInterval = 15,
		showUnverified = true,
		notes = "",
		lastQuest = nil,
		trackedLevel = nil,
	},
	pvp = {
		showHud = false,
		showCrosshair = false,
		crosshairSize = 20,
		crosshairColor = "Accent",
		hudPosition = "BottomLeft",
		showCooldowns = true,
	},
	skills = {
		category = "Swords",
		showFavoritesOnly = false,
		favorites = {},
	},
	visuals = {
		showHealthHud = false,
		showNpcInformation = false,
		showQuestMarkers = false,
		showCrosshair = false,
		size = 1,
		transparency = 0.1,
		color = "Accent",
		textScale = 1,
		position = "TopLeft",
	},
	performance = {
		preset = "Balanced",
		showOverlay = false,
		historySize = 120,
		trackMemory = true,
		debugMode = false,
	},
	movement = {
		showHud = false,
		showInputGuide = false,
		position = "BottomRight",
	},
	server = { showDetails = true },
	settings = {
		debug = false,
		logLevel = "INFO",
		confirmDestructive = true,
	},
	profiles = {
		active = "Default",
		list = { "Default" },
	},
}

Defaults.Schema = {
	["app.version"] = { type = "string" },
	["assets.backgroundOverlay"] = { type = "number", min = 0, max = 0.95 },
	["assets.useMenuImage"] = { type = "boolean" },
	["assets.useBackgroundImage"] = { type = "boolean" },
	["ui.theme"] = { type = "string" },
	["ui.scale"] = { type = "number", min = 0.6, max = 1.8 },
	["ui.animationSpeed"] = { type = "number", min = 0, max = 4 },
	["ui.transparency"] = { type = "number", min = 0, max = 1 },
	["ui.cornerRadius"] = { type = "number", min = 0, max = 40 },
	["notifications.enabled"] = { type = "boolean" },
	["notifications.duration"] = { type = "number", min = 0, max = 60 },
	["notifications.maxVisible"] = { type = "number", min = 1, max = 12 },
	["farm.autoRefresh"] = { type = "boolean" },
	["farm.refreshInterval"] = { type = "number", min = 1, max = 300 },
	["pvp.showHud"] = { type = "boolean" },
	["pvp.showCrosshair"] = { type = "boolean" },
	["pvp.crosshairSize"] = { type = "number", min = 6, max = 80 },
	["visuals.size"] = { type = "number", min = 0.5, max = 3 },
	["visuals.transparency"] = { type = "number", min = 0, max = 1 },
	["visuals.textScale"] = { type = "number", min = 0.5, max = 3 },
	["performance.preset"] = { type = "string", enum = { "Quality", "Balanced", "Performance", "Ultra Performance" } },
	["performance.historySize"] = { type = "number", min = 10, max = 1000 },
	["settings.debug"] = { type = "boolean" },
	["settings.logLevel"] = { type = "string", enum = { "DEBUG", "INFO", "WARN", "ERROR" } },
	["profiles.active"] = { type = "string" },
}

Defaults.Migrations = {
	[5] = function(data)
		local legacy = {}
		if type(data.theme) == "string" then
			legacy.ui = { theme = data.theme }
			data.theme = nil
		end
		if type(data.scale) == "number" then
			legacy.ui = legacy.ui or {}
			legacy.ui.scale = data.scale
			data.scale = nil
		end
		if type(data.notifications) == "boolean" then
			legacy.notifications = { enabled = data.notifications }
			data.notifications = nil
		end
		for key, value in pairs(legacy) do
			if type(data[key]) ~= "table" then
				data[key] = {}
			end
			for child, childValue in pairs(value) do
				if data[key][child] == nil then
					data[key][child] = childValue
				end
			end
		end
		data.version = 6
		return data
	end,
}

return Defaults
