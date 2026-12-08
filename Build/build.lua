-- Luhub v6 Build Script
-- Generates a single-file release bundle from the modular source.
-- The modular source remains the canonical development format.

local fs = {}
function fs.read(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local c = f:read("*a")
	f:close()
	return c
end

local function bundle(sourceDir, entryFile, outputFile)
	local seen = {}

	local function inline(path)
		if seen[path] then return "-- already inlined: " .. path .. "\n" end
		seen[path] = true
		local src = fs.read(path)
		if not src then return "-- missing: " .. path .. "\n" end
		-- Replace require(script.Parent.X) with inline content
		local result = src:gsub("require%(script%.Parent%.([%w_]+)%)", function(modName)
			local modPath = sourceDir .. "/" .. modName .. ".lua"
			local initPath = sourceDir .. "/" .. modName .. "/init.lua"
			local content = fs.read(modPath) or fs.read(initPath)
			if content then
				return "(" .. inline(modPath) .. ")"
			end
			return "nil"
		end)
		return "-- begin: " .. path .. "\n" .. result .. "\n-- end: " .. path .. "\n"
	end

	local entry = fs.read(entryFile)
	if not entry then
		error("Entry file not found: " .. entryFile)
	end
	local result = inline(entryFile) .. "\n-- bundle complete\n"
	local f = io.open(outputFile, "w")
	f:write(result)
	f:close()
	print("Bundle written to " .. outputFile)
end

-- Usage: luau build.lua <sourceDir> <entryFile> <outputFile>
local args = {...}
if #args >= 3 then
	bundle(args[1], args[2], args[3])
else
	print("Usage: luau build.lua <sourceDir> <entryFile> <outputFile>")
	print("Example: luau build.lua . Main.lua Build/luhub_release.lua")
end
