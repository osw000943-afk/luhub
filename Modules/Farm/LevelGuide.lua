local NPCDatabase = require(script.Parent.NPCDatabase)
local EnemyDatabase = require(script.Parent.EnemyDatabase)
local SeaManager = require(script.Parent.SeaManager)

local LevelGuide = {}

local NA = "N/A"

local function requireCandidate(builders)
	for _, builder in ipairs(builders) do
		local ok, module = pcall(builder)
		if ok and type(module) == "table" then
			return module
		end
	end
	return nil
end

local questData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.QuestData)
	end,
	function()
		return require(script.Parent.Parent.Data.QuestData)
	end,
})

local npcData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.NPCData)
	end,
	function()
		return require(script.Parent.Parent.Data.NPCData)
	end,
})

local enemyData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.EnemyData)
	end,
	function()
		return require(script.Parent.Parent.Data.EnemyData)
	end,
})

local seaData = requireCandidate({
	function()
		return require(script.Parent.Parent.Parent.Data.SeaData)
	end,
	function()
		return require(script.Parent.Parent.Data.SeaData)
	end,
})

local function shallowCopy(value)
	if type(value) ~= "table" then
		return nil
	end
	local result = {}
	for key, child in pairs(value) do
		result[key] = child
	end
	return result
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

local function recordsFrom(source)
	local result = {}
	local function add(key, record)
		if type(record) ~= "table" then
			return
		end
		local copy = shallowCopy(record)
		if type(copy.id) ~= "string" and type(key) == "string" then
			copy.id = key
		end
		table.insert(result, copy)
	end
	if type(source) ~= "table" then
		return result
	end
	local entries = source.entries
	if type(entries) == "table" then
		for key, record in pairs(entries) do
			add(key, record)
		end
	else
		for key, record in pairs(source) do
			if key ~= "version" and key ~= "lastUpdated" and key ~= "source" then
				add(key, record)
			end
		end
	end
	table.sort(result, function(a, b)
		return tostring(a.id) < tostring(b.id)
	end)
	return result
end

local questRecords = recordsFrom(questData)
local npcRecords = recordsFrom(npcData)
local enemyRecords = recordsFrom(enemyData)
local seaRecords = recordsFrom(seaData)

local function addMissing(missing, name)
	if not table.find(missing, name) then
		table.insert(missing, name)
	end
	missing[name] = true
end

local function snapshotOf(input)
	if type(input) ~= "table" then
		return nil
	end
	for _, method in ipairs({ "GetSnapshot", "Snapshot", "GetData", "GetPlayerData" }) do
		if type(input[method]) == "function" then
			local ok, value = pcall(input[method], input)
			if ok and type(value) == "table" then
				return value
			end
		end
	end
	for _, field in ipairs({ "snapshot", "data", "profile", "values" }) do
		if type(input[field]) == "table" then
			return input[field]
		end
	end
	return input
end

local function readLevel(snapshot)
	local value = lookup(snapshot, {
		"level", "Level", "currentLevel", "playerLevel", "lvl",
		"stats.level", "stats.Level", "player.level", "data.level",
		"combat.level", "character.level", "profile.level",
	})
	if type(value) == "string" then
		value = tonumber(string.match(value, "%d+"))
	end
	if type(value) == "number" and value == value and value >= 0 then
		return math.floor(value)
	end
	return nil
end

local function findRecord(records, id)
	if id == nil then
		return nil
	end
	if type(id) == "table" then
		return shallowCopy(id)
	end
	local wanted = string.lower(tostring(id))
	for _, record in ipairs(records) do
		if string.lower(tostring(record.id)) == wanted then
			return record
		end
		if string.lower(tostring(lookup(record, { "name", "Name", "title" }))) == wanted then
			return record
		end
	end
	return nil
end

local function findByQuest(records, questId)
	if questId == nil then
		return nil
	end
	local wanted = string.lower(tostring(questId))
	for _, record in ipairs(records) do
		if string.lower(tostring(lookup(record, { "questId", "quest_id", "quest.id", "quest", "questName" }))) == wanted then
			return record
		end
	end
	return nil
end

local function recordName(record)
	if record == nil then
		return NA
	end
	local name = lookup(record, { "name", "Name", "title", "id" })
	return name ~= nil and tostring(name) or NA
end

local function islandOf(...)
	for _, record in ipairs({ ... }) do
		if type(record) == "table" then
			local island = lookup(record, { "island", "islandName", "island.name", "location", "location.name", "area" })
			if type(island) == "table" then
				island = lookup(island, { "name", "id" })
			end
			if island ~= nil and island ~= false and island ~= "" then
				return tostring(island)
			end
		end
	end
	return nil
end

local function seaOf(...)
	for _, record in ipairs({ ... }) do
		if type(record) == "table" then
			local value = lookup(record, { "sea", "seaNumber", "sea.number", "sea.id", "sea.name", "world", "region" })
			local number = SeaManager.Resolve(value)
			if number ~= nil then
				return number
			end
		end
	end
	return nil
end

local function seaInfoOf(number)
	if type(number) ~= "number" then
		return nil
	end
	for _, record in ipairs(seaRecords) do
		if SeaManager.Resolve(lookup(record, { "number", "index", "order", "sea", "id", "name" })) == number then
			return shallowCopy(record)
		end
	end
	return nil
end

local function rangeScore(level, minLevel, maxLevel)
	if type(minLevel) == "number" and type(maxLevel) == "number" then
		if level < minLevel or level > maxLevel then
			return nil
		end
		return math.abs(level - ((minLevel + maxLevel) / 2))
	end
	if type(minLevel) == "number" then
		if level < minLevel then
			return nil
		end
		return level - minLevel
	end
	if type(maxLevel) == "number" then
		if level > maxLevel then
			return nil
		end
		return maxLevel - level
	end
	return nil
end

local function bestTarget(records, level, sea, questId)
	local best = nil
	local bestScore = nil
	for _, record in ipairs(records) do
		if questId ~= nil then
			local recordQuest = lookup(record, { "questId", "quest_id", "quest.id", "quest", "questName" })
			if tostring(recordQuest or "") ~= tostring(questId) then
				continue
			end
		end
		local minLevel, maxLevel = NPCDatabase.LevelRange(record)
		local score = rangeScore(level, minLevel, maxLevel)
		if score ~= nil and sea ~= nil then
			local recordSea = seaOf(record)
			if recordSea ~= sea then
				score = nil
			end
		end
		if score ~= nil and (bestScore == nil or score < bestScore) then
			best = record
			bestScore = score
		end
	end
	return best
end

local function makeRecommendation(quest, level, options)
	local minLevel, maxLevel = NPCDatabase.LevelRange(quest)
	local score = rangeScore(level, minLevel, maxLevel)
	if score == nil then
		return nil
	end
	local questSea = seaOf(quest)
	if type(options.sea) == "number" and questSea ~= nil and questSea ~= options.sea then
		return nil
	end
	if options.includeUnverified == false and quest.verified ~= true then
		return nil
	end

	local enemyId = lookup(quest, { "enemyId", "enemy_id", "enemy.id", "targetEnemy", "targetEnemyId", "enemy" })
	local npcId = lookup(quest, { "npcId", "npc_id", "npc.id", "giverId", "giver.id", "targetNpc", "npc" })
	local enemy = findRecord(enemyRecords, enemyId)
	local npc = findRecord(npcRecords, npcId)
	local enemyFromQuest = enemy ~= nil
	local npcFromQuest = npc ~= nil
	if enemy == nil then
		enemy = bestTarget(enemyRecords, level, questSea, quest.id)
	end
	if npc == nil then
		npc = findByQuest(npcRecords, quest.id)
	end
	if npc == nil then
		npc = bestTarget(npcRecords, level, questSea, nil)
	end

	local island = islandOf(quest, enemy, npc)
	local sea = questSea
	if sea == nil then
		sea = seaOf(enemy, npc)
	end
	local info = seaInfoOf(sea)
	local missing = {}
	if enemy == nil then
		addMissing(missing, "enemy")
	end
	if npc == nil then
		addMissing(missing, "npc")
	end
	if island == nil then
		addMissing(missing, "island")
	end
	if sea == nil then
		addMissing(missing, "sea")
	end

	local questName = recordName(quest)
	local reason = "Level " .. tostring(level) .. " fits quest " .. questName
	if type(minLevel) == "number" and type(maxLevel) == "number" then
		reason ..= " (levels " .. tostring(minLevel) .. "-" .. tostring(maxLevel) .. ")"
	end
	if not enemyFromQuest and enemy ~= nil then
		reason ..= "; enemy matched by level"
	end
	if not npcFromQuest and npc ~= nil then
		reason ..= "; NPC matched by quest or level"
	end
	if quest.verified ~= true then
		reason ..= "; record is unverified"
	end

	return {
		quest = shallowCopy(quest),
		enemy = shallowCopy(enemy),
		npc = shallowCopy(npc),
		island = island,
		sea = sea,
		seaInfo = info,
		seaName = info ~= nil and recordName(info) or (type(sea) == "number" and ("Sea " .. tostring(sea)) or nil),
		minLevel = type(minLevel) == "number" and minLevel or nil,
		maxLevel = type(maxLevel) == "number" and maxLevel or nil,
		score = score,
		reason = reason,
		missing = missing,
	}
end

local function unknownResult(reason)
	local missing = {}
	addMissing(missing, "level")
	return {
		quest = nil,
		enemy = nil,
		npc = nil,
		island = nil,
		sea = nil,
		seaInfo = nil,
		seaName = nil,
		level = nil,
		status = "unknown",
		missing = missing,
		explanation = reason,
		recommendations = {},
	}
end

function LevelGuide.Recommend(playerDataSnapshot, options)
	options = type(options) == "table" and options or {}
	local snapshot = snapshotOf(playerDataSnapshot)
	local level = options.level
	if type(level) == "string" then
		level = tonumber(string.match(level, "%d+"))
	end
	if type(level) ~= "number" then
		level = readLevel(snapshot)
	end
	if level == nil then
		return unknownResult("Level is unavailable from the player snapshot; no recommendation can be verified.")
	end

	local seaFilter = SeaManager.Resolve(options.sea)
	local candidates = {}
	for _, quest in ipairs(questRecords) do
		local recommendation = makeRecommendation(quest, level, {
			sea = seaFilter,
			includeUnverified = options.includeUnverified ~= false,
		})
		if recommendation ~= nil then
			table.insert(candidates, recommendation)
		end
	end
	table.sort(candidates, function(a, b)
		if a.score ~= b.score then
			return a.score < b.score
		end
		local aVerified = a.quest and a.quest.verified == true
		local bVerified = b.quest and b.quest.verified == true
		if aVerified ~= bVerified then
			return aVerified
		end
		return recordName(a.quest) < recordName(b.quest)
	end)

	local limit = type(options.limit) == "number" and math.max(1, math.floor(options.limit)) or 5
	local recommendations = {}
	for index, candidate in ipairs(candidates) do
		if index > limit then
			break
		end
		table.insert(recommendations, candidate)
	end

	local best = recommendations[1]
	if best == nil then
		local missing = {}
		addMissing(missing, "quest")
		local explanation = "No suitable quest with level data was found for level " .. tostring(level) .. "."
		if seaFilter ~= nil then
			explanation ..= " Sea filter: " .. tostring(SeaManager.GetName(seaFilter)) .. "."
		end
		return {
			quest = nil,
			enemy = nil,
			npc = nil,
			island = nil,
			sea = nil,
			seaInfo = nil,
			seaName = nil,
			level = level,
			status = "missing",
			missing = missing,
			explanation = explanation,
			recommendations = {},
		}
	end

	local explanation = best.reason
	if best.sea ~= nil then
		explanation ..= " in " .. tostring(best.seaName or ("Sea " .. tostring(best.sea)))
	end
	if best.island ~= nil then
		explanation ..= " at " .. best.island
	end
	if best.enemy ~= nil then
		explanation ..= " against " .. recordName(best.enemy)
	end
	explanation ..= "."

	return {
		quest = best.quest,
		enemy = best.enemy,
		npc = best.npc,
		island = best.island,
		sea = best.sea,
		seaInfo = best.seaInfo,
		seaName = best.seaName,
		level = level,
		status = "ok",
		missing = best.missing,
		explanation = explanation,
		recommendations = recommendations,
	}
end

function LevelGuide.GetQuests()
	local result = {}
	for index, record in ipairs(questRecords) do
		result[index] = shallowCopy(record)
	end
	return result
end

function LevelGuide.GetEnemies()
	local result = {}
	for index, record in ipairs(enemyRecords) do
		result[index] = shallowCopy(record)
	end
	return result
end

function LevelGuide.GetNPCs()
	local result = {}
	for index, record in ipairs(npcRecords) do
		result[index] = shallowCopy(record)
	end
	return result
end

function LevelGuide.GetSeas()
	local result = {}
	for index, record in ipairs(seaRecords) do
		result[index] = shallowCopy(record)
	end
	return result
end

function LevelGuide.IsAvailable()
	return {
		quests = #questRecords,
		enemies = #enemyRecords,
		npcs = #npcRecords,
		seas = #seaRecords,
	}
end

return LevelGuide
