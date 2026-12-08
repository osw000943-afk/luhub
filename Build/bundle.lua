local ROOTS = { "Core", "UI", "Modules", "Data" }
local ENTRY = "Main.lua"
local OUTPUT = "dist/Luhub-Standalone.lua"
local REPORT = "dist/BUILD_REPORT.md"

local function shellQuote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function readFile(path)
	local file, err = io.open(path, "r")
	if not file then
		error("cannot read " .. path .. ": " .. tostring(err))
	end
	local content = file:read("*a")
	file:close()
	return content
end

local function writeFile(path, content)
	local file, err = io.open(path, "w")
	if not file then
		error("cannot write " .. path .. ": " .. tostring(err))
	end
	local ok, writeErr = file:write(content)
	local closeOk, closeErr = file:close()
	if not ok then
		error("cannot write " .. path .. ": " .. tostring(writeErr))
	end
	if not closeOk then
		error("cannot close " .. path .. ": " .. tostring(closeErr))
	end
end

local function ensureDirectory(path)
	local ok, reason, code = os.execute("mkdir -p " .. shellQuote(path))
	if ok ~= true and ok ~= 0 then
		error("cannot create " .. path .. ": " .. tostring(reason) .. " " .. tostring(code))
	end
end

local function normalisePath(path)
	path = path:gsub("\\", "/")
	path = path:gsub("^%./", "")
	return path
end

local function relativePath(path, root)
	path = path:gsub("\\", "/")
	root = root:gsub("\\", "/"):gsub("/+$", "")
	if root == "" then
		root = "."
	end
	local prefix = root .. "/"
	if path:sub(1, #prefix) == prefix then
		path = path:sub(#prefix + 1)
	elseif root == "." and path:sub(1, 2) == "./" then
		path = path:sub(3)
	end
	return normalisePath(path)
end

local function listSources(root)
	local files = {}
	for _, directory in ipairs(ROOTS) do
		local searchPath = root:gsub("/+$", "") .. "/" .. directory
		local pipe, err = io.popen("find " .. shellQuote(searchPath) .. " -type f -name '*.lua' -print")
		if not pipe then
			error("cannot list " .. searchPath .. ": " .. tostring(err))
		end
		for path in pipe:lines() do
			table.insert(files, relativePath(path, root))
		end
		local ok, closeReason, closeCode = pipe:close()
		if ok ~= true and ok ~= 0 then
			error("cannot finish listing " .. searchPath .. ": " .. tostring(closeReason) .. " " .. tostring(closeCode))
		end
	end
	table.insert(files, ENTRY)
	table.sort(files)
	return files
end

local function splitPath(path)
	local parts = {}
	for part in path:gmatch("[^/]+") do
		table.insert(parts, part)
	end
	return parts
end

local function resolveScriptPath(sourcePath, expression, sourceFiles)
	local tokens = splitPath(expression:gsub("%.", "/"))
	if tokens[1] ~= "script" or tokens[2] ~= "Parent" then
		error("unsupported internal require in " .. sourcePath .. ": " .. expression)
	end

	local sourceParts = splitPath(sourcePath)
	table.remove(sourceParts, #sourceParts)
	for index = 3, #tokens do
		local token = tokens[index]
		if token == "Parent" then
			if #sourceParts == 0 then
				error("require path escapes project root in " .. sourcePath .. ": " .. expression)
			end
			table.remove(sourceParts)
		else
			table.insert(sourceParts, token)
		end
	end

	local target = table.concat(sourceParts, "/")
	local candidates = { target .. ".lua", target .. "/init.lua" }
	for _, candidate in ipairs(candidates) do
		if sourceFiles[candidate] then
			return candidate
		end
	end
	return nil, target
end

local function staticRequireExpressions(source)
	local expressions = {}
	for expression in source:gmatch("require%s*%(%s*(script[%w_%.]+)%s*%)") do
		table.insert(expressions, expression)
	end
	for expression in source:gmatch("pcall%s*%(%s*require%s*,%s*(script[%w_%.]+)") do
		table.insert(expressions, expression)
	end
	return expressions
end

local function luaString(value)
	return string.format("%q", value)
end

local function topologicalOrder(files, contents, sourceFiles)
	local dependencies = {}
	local dependencyCount = 0
	local optionalFallbackCount = 0
	for _, path in ipairs(files) do
		local deps = {}
		local seen = {}
		local missing = {}
		for _, expression in ipairs(staticRequireExpressions(contents[path])) do
			local target, unresolvedPath = resolveScriptPath(path, expression, sourceFiles)
			if target then
				if not seen[target] then
					seen[target] = true
					table.insert(deps, target)
					dependencyCount = dependencyCount + 1
				end
			else
				table.insert(missing, { expression = expression, path = unresolvedPath })
			end
		end
		local resolvedNames = {}
		for target in pairs(seen) do
			local name = target:match("([^/]+)%.lua$")
			resolvedNames[name] = true
		end
		for _, unresolved in ipairs(missing) do
			local name = unresolved.path:match("([^/]+)$")
			if not resolvedNames[name] then
				error(
					"missing internal dependency in "
						.. path
						.. ": "
						.. unresolved.expression
						.. " resolved to "
						.. unresolved.path
				)
			end
			optionalFallbackCount = optionalFallbackCount + 1
		end
		table.sort(deps)
		dependencies[path] = deps
	end

	local state = {}
	local order = {}
	local function visit(path)
		if state[path] == 1 then
			error("internal dependency cycle involving " .. path)
		end
		if state[path] == 2 then
			return
		end
		state[path] = 1
		for _, dependency in ipairs(dependencies[path]) do
			visit(dependency)
		end
		state[path] = 2
		table.insert(order, path)
	end
	for _, path in ipairs(files) do
		visit(path)
	end
	return order, dependencyCount, optionalFallbackCount
end

local function rewriteRequires(path, source, sourceFiles)
	return source:gsub("require%s*%(%s*(script[%w_%.]+)%s*%)", function(expression)
		local target = resolveScriptPath(path, expression, sourceFiles)
		if not target then
			return "__bundleRequire(nil)"
		end
		return "__bundleRequire(" .. luaString(target) .. ")"
	end)
end

local function compilerStatus(outputPath)
	local pipe = io.popen("command -v luau-compile 2>/dev/null")
	if not pipe then
		return "NOT RUN (luau-compile unavailable)"
	end
	local compiler = pipe:read("*l")
	pipe:close()
	if not compiler or compiler == "" then
		return "NOT RUN (luau-compile unavailable)"
	end

	local ok, reason, code = os.execute(shellQuote(compiler) .. " " .. shellQuote(outputPath) .. " > /dev/null")
	if ok == true or ok == 0 then
		return "PASS (luau-compile)"
	end
	error("Luau syntax check failed: " .. tostring(reason) .. " " .. tostring(code))
end

local function build(root, outputPath, reportPath)
	local files = listSources(root)
	local sourceFiles = {}
	local contents = {}
	for _, path in ipairs(files) do
		sourceFiles[path] = true
		contents[path] = readFile(root:gsub("/+$", "") .. "/" .. path)
	end

	local order, dependencyCount, optionalFallbackCount = topologicalOrder(files, contents, sourceFiles)
	local mainSource = contents[ENTRY]
	local featureRegistrations = 0
	for _ in mainSource:gmatch("{%s*name%s*=%s*\"") do
		featureRegistrations = featureRegistrations + 1
	end

	local output = {
		"-- Luhub v6 standalone bundle; generated by Build/bundle.lua.",
		"-- Use only as a LocalScript in a Roblox Studio experience you own or manage.",
		"-- Source modules are scoped factories; internal requires use this bundle's registry.",
		"",
		"local __factories, __cache, __loading = {}, {}, {}",
		"local __root = { Name = \"Luhub\" }",
		"local __nodes = { [\"\"] = __root }",
		"local function __findFirstChild(node, name)",
		"\treturn node and rawget(node, name) or nil",
		"end",
		"local function __registerNode(id)",
		"\tlocal parts = {}",
		"\tfor part in string.gmatch(id, \"[^/]+\") do table.insert(parts, part) end",
		"\tlocal fileName = table.remove(parts)",
		"\tlocal parent, folderPath = __root, \"\"",
		"\tfor _, name in ipairs(parts) do",
		"\t\tfolderPath = folderPath == \"\" and name or (folderPath .. \"/\" .. name)",
		"\t\tlocal folder = __nodes[folderPath]",
		"\t\tif not folder then",
		"\t\t\tfolder = { Name = name, Parent = parent, FindFirstChild = __findFirstChild }",
		"\t\t\tparent[name], __nodes[folderPath] = folder, folder",
		"\t\tend",
		"\t\tparent = folder",
		"\tend",
		"\tlocal name = string.gsub(fileName, \"%.lua$\", \"\")",
		"\tlocal node = { Name = name, Parent = parent, __moduleId = id, FindFirstChild = __findFirstChild }",
		"\tparent[name], __nodes[id] = node, node",
		"end",
	}

	for _, path in ipairs(order) do
		table.insert(output, "__registerNode(" .. luaString(path) .. ")")
	end
	table.insert(output, "")
	table.insert(output, "local function __bundleRequire(target)")
	table.insert(output, "\tlocal id = type(target) == \"table\" and target.__moduleId or target")
	table.insert(output, "\tif type(id) ~= \"string\" or type(__factories[id]) ~= \"function\" then")
	table.insert(output, "\t\terror(\"Luhub bundle: unresolved module \" .. tostring(id), 2)")
	table.insert(output, "\tend")
	table.insert(output, "\tif __cache[id] ~= nil then return __cache[id] end")
	table.insert(output, "\tif __loading[id] then error(\"Luhub bundle: cyclic require of \" .. id, 2) end")
	table.insert(output, "\t__loading[id] = true")
	table.insert(output, "\tlocal ok, result = pcall(__factories[id])")
	table.insert(output, "\t__loading[id] = nil")
	table.insert(output, "\tif not ok then error(\"Luhub module \" .. id .. \" failed: \" .. tostring(result), 2) end")
	table.insert(output, "\tif result == nil then error(\"Luhub module \" .. id .. \" returned nil\", 2) end")
	table.insert(output, "\t__cache[id] = result")
	table.insert(output, "\treturn result")
	table.insert(output, "end")
	table.insert(output, "")

	for _, path in ipairs(order) do
		table.insert(output, "-- Source: " .. path)
		table.insert(output, "__factories[" .. luaString(path) .. "] = function()")
		table.insert(output, "\tlocal script = __nodes[" .. luaString(path) .. "]")
		table.insert(output, "\tlocal require = __bundleRequire")
		local rewrittenSource = rewriteRequires(path, contents[path], sourceFiles)
		table.insert(output, rewrittenSource)
		table.insert(output, "end")
		table.insert(output, "")
	end

	table.insert(output, "local __entryOk, __entryResult = pcall(function()")
	table.insert(output, "\tlocal app = __bundleRequire(\"Main.lua\")")
	table.insert(output, "\tif type(app) ~= \"table\" or type(app.start) ~= \"function\" then")
	table.insert(output, "\t\terror(\"Luhub bundle: Main.lua has no start entry point\")")
	table.insert(output, "\tend")
	table.insert(output, "\treturn app.start()")
	table.insert(output, "end)")
	table.insert(output, "if not __entryOk then")
	table.insert(output, "\tlocal message = \"Luhub startup failed: \" .. tostring(__entryResult)")
	table.insert(output, "\tif type(warn) == \"function\" then warn(message) else print(message) end")
	table.insert(output, "elseif type(__entryResult) == \"table\" and __entryResult.ok ~= true then")
	table.insert(output, "\tlocal errors = __entryResult.startupErrors or {}")
	table.insert(output, "\tlocal message = \"Luhub started with \" .. tostring(#errors) .. \" startup error(s)\"")
	table.insert(output, "\tif type(warn) == \"function\" then warn(message) else print(message) end")
	table.insert(output, "end")
	table.insert(output, "return __entryResult")

	local outputContent = table.concat(output, "\n") .. "\n"
	local outputDirectory = outputPath:match("^(.*)/[^/]+$")
	local reportDirectory = reportPath:match("^(.*)/[^/]+$")
	if outputDirectory then ensureDirectory(outputDirectory) end
	if reportDirectory and reportDirectory ~= outputDirectory then ensureDirectory(reportDirectory) end
	writeFile(outputPath, outputContent)

	local syntaxStatus = compilerStatus(outputPath)
	local report = {
		"# Luhub Standalone Build Report",
		"",
		"Generated from the modular Roblox Luau source by `Build/bundle.lua`.",
		"",
		"## Build",
		"",
		"- Output: `" .. outputPath .. "`",
		"- Lua source files bundled: " .. tostring(#files) .. " (all Core/UI/Modules/Data sources plus `Main.lua`).",
		"- Feature module registrations: " .. tostring(featureRegistrations) .. " (as declared in `Main.lua`).",
		"- Static internal dependency edges resolved: " .. tostring(dependencyCount) .. ".",
		"- Missing dependencies: none.",
		"- Optional alternate-layout require paths: " .. tostring(optionalFallbackCount) .. " (the primary path for each module resolves).",
		"- Dependency cycles: none; module factories are cached and loaded on demand.",
		"- Dynamic sibling/data lookups use the embedded virtual module tree.",
		"- Syntax test: " .. syntaxStatus .. ".",
		"- Runtime initialization/UI test: not run; this build environment is not Roblox Studio.",
		"",
		"## Assets",
		"",
		"`Assets/Images/*.png` are import-time Roblox image assets, not executable source. They are intentionally not embedded in the Lua file; import them in Studio and configure their published `rbxassetid://` values as described in `Assets/ASSET_MANIFEST.md`.",
		"",
		"## Entry point and safety",
		"",
		"The bundle has one entry point: it loads `Main.lua` and calls `Luhub.start()` once. The entry point adapts the existing factory-style and static lifecycle modules to Bootstrap's instance lifecycle contract. Startup is protected and reported with `warn`; the embedded Bootstrap, ErrorHandler, and CleanupManager remain the source implementations. Use only as a LocalScript in Roblox Studio experiences you own or manage. The bundle does not use executor APIs or remote-code loading.",
		"",
	}
	writeFile(reportPath, table.concat(report, "\n"))
	print(string.format(
		"Bundle written: %s (%d Lua files, %d internal dependency edges, %s)",
		outputPath,
		#files,
		dependencyCount,
		syntaxStatus
	))
end

local args = { ... }
local root = args[1] or "."
local outputPath = args[2] or OUTPUT
local reportPath = args[3] or REPORT
build(root, outputPath, reportPath)
