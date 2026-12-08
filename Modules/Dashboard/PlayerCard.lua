local PlayerCard = {}

local NA = "N/A"

function PlayerCard.AvatarImage(userId, fallbackId)
	if type(fallbackId) == "string" and fallbackId ~= "" then
		return fallbackId
	end
	if type(userId) == "number" and userId == userId and userId > 0 then
		return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(math.floor(userId)) .. "&w=150&h=150"
	end
	if type(userId) == "string" and string.match(userId, "^%d+$") then
		return "rbxthumb://type=AvatarHeadShot&id=" .. userId .. "&w=150&h=150"
	end
	return nil
end

local function callMethod(object, method, ...)
	if type(object) ~= "table" or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function makeComponent(context, kind, parent, opts)
	local ui = type(context) == "table" and context.ui or nil
	if type(ui) ~= "table" or type(ui.components) ~= "table" or parent == nil then
		return nil
	end
	local factory = ui.components[kind]
	if type(factory) ~= "function" then
		return nil
	end
	local ok, object = pcall(factory, parent, opts)
	if not ok or object == nil then
		return nil
	end
	return object
end

local function themeColor(context, key)
	local ui = type(context) == "table" and context.ui or nil
	if type(ui) ~= "table" or type(ui.theme) ~= "table" or type(ui.theme.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(ui.theme.Get, ui.theme, key)
	if ok then
		return value
	end
	return nil
end

local function configValue(context, path)
	local config = type(context) == "table" and context.config or nil
	if type(config) ~= "table" or type(config.Get) ~= "function" then
		return nil
	end
	local ok, value = pcall(config.Get, config, path)
	if ok then
		return value
	end
	return nil
end

local function getKey(source, key)
	if type(source) ~= "table" then
		return nil
	end
	local direct = source[key]
	if direct ~= nil then
		return direct
	end
	for candidate, value in pairs(source) do
		if type(candidate) == "string" and string.lower(candidate) == string.lower(key) then
			return value
		end
	end
	return nil
end

local function getPath(source, path)
	local node = source
	for part in string.gmatch(path, "[^%.]+") do
		node = getKey(node, part)
		if node == nil then
			return nil
		end
	end
	return node
end

local function lookup(source, paths)
	for _, path in ipairs(paths) do
		local value = getPath(source, path)
		if value ~= nil and value ~= false and value ~= "" then
			return value
		end
	end
	return nil
end

local function displayValue(value)
	if value == nil or value == false or value == "" then
		return NA
	end
	if type(value) == "table" then
		local name = lookup(value, { "name", "Name", "title", "Title" })
		if name ~= nil then
			return tostring(name)
		end
		return NA
	end
	return tostring(value)
end

local function formatNumber(value)
	if type(value) ~= "number" or value ~= value then
		return NA
	end
	return string.format("%d", math.floor(value))
end

local function destroyObject(object)
	callMethod(object, "Destroy")
end

function PlayerCard.new(context, parent, opts)
	opts = opts or {}
	local objects = {}
	local function remember(object)
		if object ~= nil then
			table.insert(objects, object)
		end
		return object
	end

	local card = remember(makeComponent(context, "Card", parent, {
		title = "Player",
		Title = "Player",
		body = NA,
		Body = NA,
		accent = themeColor(context, "Accent"),
	}))
	local avatarCard = remember(makeComponent(context, "Card", parent, {
		title = "Avatar",
		Title = "Avatar",
		body = NA,
		Body = NA,
	}))
	local image
	local imageOk, imageInstance = pcall(function()
		return Instance.new("ImageLabel")
	end)
	if imageOk and imageInstance ~= nil then
		image = imageInstance
		table.insert(objects, image)
		pcall(function()
			image.Name = "PlayerAvatar"
			image.Size = UDim2.new(0, 96, 0, 96)
			image.Image = ""
			image.BackgroundTransparency = 1
			image.Parent = parent
		end)
	end
	local fallbackLabel = remember(makeComponent(context, "Label", parent, {
		text = NA,
		Text = NA,
	}))
	local usernameLabel = remember(makeComponent(context, "Label", parent, {
		text = "Username: " .. NA,
		Text = "Username: " .. NA,
		textColor3 = themeColor(context, "Text"),
		TextColor3 = themeColor(context, "Text"),
	}))
	local displayLabel = remember(makeComponent(context, "Label", parent, {
		text = "Display name: " .. NA,
		Text = "Display name: " .. NA,
	}))
	local levelLabel = remember(makeComponent(context, "Label", parent, {
		text = "Level: " .. NA,
		Text = "Level: " .. NA,
	}))
	local expLabel = remember(makeComponent(context, "Label", parent, {
		text = "EXP: " .. NA,
		Text = "EXP: " .. NA,
	}))
	local expProgress = remember(makeComponent(context, "Progress", parent, {
		label = "EXP",
		Label = "EXP",
		value = 0,
		Value = 0,
	}))
	local statusBadge = remember(makeComponent(context, "Badge", parent, {
		text = "Checking data",
		Text = "Checking data",
	}))

	local self = {}
	self.snapshot = nil

	function self:SetData(snapshot)
		self.snapshot = type(snapshot) == "table" and snapshot or nil
		local source = self.snapshot
		local userId = lookup(source, { "userId", "UserId", "player.UserId", "player.userId", "id", "user.id" })
		local fallbackId = configValue(context, "assets.avatar")
		if type(fallbackId) ~= "string" or fallbackId == "" then
			fallbackId = nil
		end
		if userId == nil and fallbackId == nil and image ~= nil then
			pcall(function()
				image.Image = ""
			end)
		end
		if image ~= nil then
			local primary = PlayerCard.AvatarImage(userId, nil)
			local applied = false
			if primary ~= nil then
				applied = pcall(function()
					image.Image = primary
				end)
			end
			if not applied and type(userId) ~= "nil" then
				pcall(function()
					image.Image = "rbxassetid://" .. tostring(userId)
				end)
			end
			if not applied and fallbackId ~= nil then
				pcall(function()
					image.Image = fallbackId
				end)
			end
		end

		local username = lookup(source, { "username", "Username", "playerName", "PlayerName", "player.name", "user.name", "identity.username" })
		local displayName = lookup(source, { "displayName", "DisplayName", "player.DisplayName", "display", "characterName" })
		local level = lookup(source, { "level", "Level", "stats.level", "stats.Level", "player.level", "data.level", "currentLevel", "lvl" })
		local exp = lookup(source, { "exp", "Exp", "experience", "Experience", "stats.exp", "data.exp" })
		local expNeeded = lookup(source, { "expNeeded", "ExpNeeded", "expToNext", "expRequired", "nextLevelExp", "stats.expNeeded", "data.expNeeded" })

		callMethod(fallbackLabel, "SetText", displayValue(displayName or username))
		callMethod(usernameLabel, "SetText", "Username: " .. displayValue(username))
		callMethod(displayLabel, "SetText", "Display name: " .. displayValue(displayName))
		callMethod(levelLabel, "SetText", "Level: " .. displayValue(level))
		callMethod(card, "SetTitle", "Player")
		callMethod(card, "SetBody", displayValue(displayName or username))
		callMethod(avatarCard, "SetTitle", "Avatar")

		local progress = nil
		if type(exp) == "number" and type(expNeeded) == "number" and expNeeded > 0 then
			progress = math.max(0, math.min(1, exp / expNeeded))
			callMethod(expLabel, "SetText", string.format("EXP: %s / %s (%d%%)", formatNumber(exp), formatNumber(expNeeded), math.floor(progress * 100)))
			callMethod(expProgress, "SetLabel", "EXP " .. formatNumber(exp) .. " / " .. formatNumber(expNeeded))
			callMethod(expProgress, "SetValue", progress)
		else
			callMethod(expLabel, "SetText", "EXP: " .. NA)
			callMethod(expProgress, "SetLabel", "EXP: " .. NA)
			callMethod(expProgress, "SetValue", 0)
		end
		return progress
	end

	function self:SetStatus(text, isLive)
		local value = type(text) == "string" and text or NA
		callMethod(statusBadge, "SetText", value)
		callMethod(card, "SetAccent", isLive and themeColor(context, "Success") or themeColor(context, "Error"))
	end

	function self:GetInstance()
		return card
	end

	function self:GetStatus()
		return {
			hasSnapshot = self.snapshot ~= nil,
			hasAvatar = image ~= nil,
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			destroyObject(objects[index])
		end
		objects = {}
		image = nil
		self.snapshot = nil
	end

	return self
end

return PlayerCard
