local Data = script.Parent.Parent.Data
local QuestData = require(Data.QuestData)
local SeaData = require(Data.SeaData)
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
