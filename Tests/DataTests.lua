-- Luhub v6 Data Tests
-- Tests: quest lookup, missing data, sea filtering, database expansion

local passed, failed = 0, 0
local function check(cond, msg)
    if cond then passed = passed + 1
    else failed = failed + 1; print("FAIL: " .. tostring(msg)) end
end

print("=== Data Tests ===")
local QuestData = {}
local f = io.open("/workspaces/luhub/Data/QuestData.lua", "r")
if f then local src = f:read("*a"); f:close(); local chunk = loadstring(src, "QuestData"); if chunk then setfenv(chunk, {_G=_G, table=table, string=string}); QuestData = chunk() end end
local DataUtils = {}
f = io.open("/workspaces/luhub/Data/DataUtils.lua", "r")
if f then local src = f:read("*a"); f:close(); local chunk = loadstring(src, "DataUtils"); if chunk then setfenv(chunk, {_G=_G, table=table, string=string}); DataUtils = chunk() end end

local entries = DataUtils.All(QuestData.entries)
check(#entries > 0, "quest entries present")
local idx = DataUtils.Index(QuestData.entries, "id")
check(type(idx.jungle_bandit_hunt) == "table", "index by id works")
local found = DataUtils.Find(QuestData.entries, function(r) return r.id == "desert_scorpion_hunt" end)
check(type(found) == "table", "find predicate works")
local searched = DataUtils.Search(QuestData.entries, "bandit", { "title", "description" })
check(#searched >= 1, "search works")
local sea1 = DataUtils.Filter(QuestData.entries, function(r) return r.seaId == "first_sea" end)
check(#sea1 >= 1, "filter by sea works")
for _, r in pairs(QuestData.entries) do
    check(r.verified ~= true or type(r.source) == "string", "verified records have source")
end
local SeaData = {}
f = io.open("/workspaces/luhub/Data/SeaData.lua", "r")
if f then local src = f:read("*a"); f:close(); local chunk = loadstring(src, "SeaData"); if chunk then setfenv(chunk, {_G=_G, table=table, string=string}); SeaData = chunk() end end
local ids = {}
for k in pairs(SeaData.entries) do table.insert(ids, k) end
check(#ids >= 3, "three seas defined")
check(SeaData.entries.first_sea.name == "First Sea", "first sea name correct")
print("\nDATA TESTS passed=" .. passed .. " failed=" .. failed)
os.exit(failed > 0 and 1 or 0)
