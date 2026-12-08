local ok, Luhub = pcall(require, script.Parent.Main)
if not ok or type(Luhub) ~= "table" or type(Luhub.start) ~= "function" then
	error("Luhub: could not load Main.lua: " .. tostring(Luhub))
end

local function autoStart()
	local started, result = pcall(Luhub.start)
	if not started then
		warn("Luhub: startup failed: " .. tostring(result))
		return
	end
	if type(result) == "table" and result.ok ~= true then
		warn("Luhub: startup completed with " .. tostring(#(result.startupErrors or {})) .. " error(s)")
	end
end

task.defer(autoStart)
return Luhub
