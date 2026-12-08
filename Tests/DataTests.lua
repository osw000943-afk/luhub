local Data = script.Parent.Parent.Data
local QuestData = require(Data.QuestData)
local SeaData = require(Data.SeaData)
local FruitData = require(Data.FruitData)
local WeaponData = require(Data.WeaponData)
local SkillData = require(Data.SkillData)
local EnemyData = require(Data.EnemyData)
local NPCData = require(Data.NPCData)
local DataUtils = require(Data.DataUtils)

local passed, failed = 0, 0
local function check(condition, message)
	if condition then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. tostring(message))
	end
end

local entries = DataUtils.All(QuestData.entries)
check(#entries > 0, "quest entries present")
check(#DataUtils.All(SeaData.entries) > 0, "map-shaped sea entries convert to an array")
check(#DataUtils.All(FruitData.entries) > 0, "map-shaped fruit entries convert to an array")
check(#DataUtils.All(WeaponData.entries) > 0, "map-shaped weapon entries convert to an array")
check(#DataUtils.All(SkillData.entries) > 0, "map-shaped skill entries convert to an array")
check(#DataUtils.All(EnemyData.entries) > 0, "map-shaped enemy entries convert to an array")
check(#DataUtils.All(NPCData.entries) > 0, "map-shaped NPC entries convert to an array")
local index = DataUtils.Index(QuestData.entries, "id")
check(type(index.jungle_bandit_hunt) == "table", "index by id")
check(type(DataUtils.Find(QuestData.entries, function(record)
	return record.id == "desert_scorpion_hunt"
end)) == "table", "find record")
check(#DataUtils.Search(QuestData.entries, "bandit", { "title", "description" }) >= 1, "search records")
check(#DataUtils.Filter(QuestData.entries, function(record)
	return record.seaId == "first_sea"
end) >= 1, "filter by sea")

for _, record in pairs(QuestData.entries) do
	check(record.verified ~= true or type(record.source) == "string", "verified record has a source")
end
local seaCount = 0
for _ in pairs(SeaData.entries) do
	seaCount += 1
end
check(seaCount >= 3, "sea records present")
check(SeaData.entries.first_sea.name == "First Sea", "first sea name")

print(string.format("DATA TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Data tests failed")
