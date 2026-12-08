local args = { ... }
local root = args[1] or "."
local outputPath = args[2] or "dist/Luhub-Standalone.lua"
local reportPath = args[3] or "dist/BUILD_REPORT.md"

local builderPath = root:gsub("/+$", "") .. "/Build/bundle.lua"
local chunk, err = loadfile(builderPath)
if not chunk then
	error("cannot load canonical bundle builder: " .. tostring(err))
end

chunk(root, outputPath, reportPath)
