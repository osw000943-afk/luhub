local Equipment = {}

local NA = "N/A"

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

local function setTile(tile, title, body)
	callMethod(tile, "SetTitle", title)
	callMethod(tile, "SetBody", body)
	callMethod(tile, "SetText", title .. ": " .. body)
end

function Equipment.new(context, parent, opts)
	opts = opts or {}
	local objects = {}
	local tiles = {}
	local function remember(object)
		if object ~= nil then
			table.insert(objects, object)
		end
		return object
	end

	local section = remember(makeComponent(context, "Section", parent, {
		title = "Race & Equipment",
		Title = "Race & Equipment",
	}))
	local definitions = {
		{ key = "race", title = "Race" },
		{ key = "raceProgression", title = "Race Progression" },
		{ key = "melee", title = "Melee" },
		{ key = "sword", title = "Sword" },
		{ key = "gun", title = "Gun" },
		{ key = "fruit", title = "Fruit" },
		{ key = "equipped", title = "Equipped Weapon" },
	}
	for _, definition in ipairs(definitions) do
		local tile = remember(makeComponent(context, "StatTile", parent, {
			title = definition.title,
			Title = definition.title,
			label = definition.title,
			Label = definition.title,
			text = definition.title .. ": " .. NA,
			Text = definition.title .. ": " .. NA,
		}))
		tiles[definition.key] = tile
		setTile(tile, definition.title, NA)
	end

	local self = {}
	self.snapshot = nil

	function self:SetData(snapshot)
		self.snapshot = type(snapshot) == "table" and snapshot or nil
		local source = self.snapshot
		local race = lookup(source, { "race", "Race", "stats.race", "data.race", "race.name", "raceName" })
		local raceProgression = lookup(source, { "raceProgress", "RaceProgress", "race.progress", "race.awakening", "raceAwakening", "raceLevel", "racialProgress", "race.v2" })
		local melee = lookup(source, { "melee", "Melee", "stats.melee", "combat.melee", "fightingStyle" })
		local sword = lookup(source, { "sword", "Sword", "stats.sword", "combat.sword", "equippedSword" })
		local gun = lookup(source, { "gun", "Gun", "stats.gun", "combat.gun", "equippedGun" })
		local fruit = lookup(source, { "fruit", "Fruit", "stats.fruit", "combat.fruit", "fruitName", "currentFruit" })
		local equipped = lookup(source, { "equippedWeapon", "EquippedWeapon", "weapon", "Weapon", "equipped.weapon", "currentWeapon", "combat.equipped" })

		setTile(tiles.race, "Race", displayValue(race))
		setTile(tiles.raceProgression, "Race Progression", displayValue(raceProgression))
		setTile(tiles.melee, "Melee", displayValue(melee))
		setTile(tiles.sword, "Sword", displayValue(sword))
		setTile(tiles.gun, "Gun", displayValue(gun))
		setTile(tiles.fruit, "Fruit", displayValue(fruit))
		setTile(tiles.equipped, "Equipped Weapon", displayValue(equipped))
	end

	function self:GetInstance()
		return section
	end

	function self:GetStatus()
		return {
			tiles = #definitions,
			hasSnapshot = self.snapshot ~= nil,
		}
	end

	function self:Destroy()
		for index = #objects, 1, -1 do
			callMethod(objects[index], "Destroy")
		end
		objects = {}
		tiles = {}
		self.snapshot = nil
	end

	return self
end

return Equipment
