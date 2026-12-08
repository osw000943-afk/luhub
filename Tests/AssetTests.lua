local AssetManager = require(script.Parent.Parent.UI.AssetManager)

local passed, failed = 0, 0
local function check(condition, message)
	if condition then
		passed += 1
	else
		failed += 1
		warn("FAIL: " .. tostring(message))
	end
end

local assetId = "rbxassetid://12345678"
local configValues = {
	["assets.menu"] = assetId,
	["assets.background"] = assetId,
	["assets.preload"] = true,
}
local config = {
	Get = function(_, path)
		return configValues[path]
	end,
}
local preloadCount = 0
local provider = {
	PreloadAsync = function(_, content, callback)
		preloadCount += 1
		check(content[1] == assetId, "preloader receives configured Roblox asset ID")
		callback(content[1], "Success")
	end,
}
local context = {
	config = config,
	services = { ContentProvider = provider },
	ui = {},
}
local manager = AssetManager.new(context, {
	spawn = function(callback)
		callback()
	end,
	delay = function() end,
})

check(AssetManager.IsValidAssetId(assetId), "accept Roblox asset ID")
check(not AssetManager.IsValidAssetId("https://cdn.phototourl.com/image.png"), "reject arbitrary image URL")
check(AssetManager.IsValidSourceUrl(AssetManager.Assets.menu.source), "validate official source URL")
check(manager:GetImage("menu") == assetId, "resolve configured menu image")
check(manager:GetImage("background") == assetId, "reuse the same cached image for background")
check(preloadCount == 1, "preload a shared image ID only once")
check(manager:GetStatus("menu").status == "loaded", "report successful preload")

local preloadDisabledCalls = 0
local disabledManager = AssetManager.new({
	config = {
		Get = function(_, path)
			if path == "assets.menu" then return assetId end
			if path == "assets.preload" then return false end
			return nil
		end,
	},
	ui = {},
	services = {
		ContentProvider = {
			PreloadAsync = function()
				preloadDisabledCalls += 1
			end,
		},
	},
}, {
	spawn = function(callback) callback() end,
	delay = function() end,
})
check(disabledManager:GetImage("menu") == assetId, "resolve an asset while preload is disabled")
check(preloadDisabledCalls == 0, "respect assets.preload=false")

local invalidContext = {
	config = {
		Get = function(_, path)
			return path == "assets.menu" and AssetManager.Assets.menu.source or nil
		end,
	},
	ui = {},
	services = {},
}
local invalidManager = AssetManager.new(invalidContext)
local invalidId, invalidError = invalidManager:GetImage("menu")
check(invalidId == nil and string.find(invalidError, "arbitrary URLs are unsupported", 1, true) ~= nil, "reject CDN URL for runtime image use")
check(invalidManager:GetStatus("menu").status == "unconfigured", "report invalid runtime asset as unconfigured")

local pendingWorker
local pendingTimeout
local timeoutManager = AssetManager.new({
	config = config,
	ui = {},
	services = { ContentProvider = provider },
}, {
	timeout = 1,
	spawn = function(callback) pendingWorker = callback end,
	delay = function(_, callback) pendingTimeout = callback end,
})
check(timeoutManager:Preload("menu"), "start non-blocking preload")
pendingTimeout()
check(timeoutManager:GetStatus("menu").status == "timed_out", "timeout does not block the caller")
pendingWorker()
check(timeoutManager:GetStatus("menu").status == "timed_out", "late completion does not overwrite timeout result")

manager:Destroy()
disabledManager:Destroy()
invalidManager:Destroy()
timeoutManager:Destroy()

print(string.format("ASSET TESTS passed=%d failed=%d", passed, failed))
assert(failed == 0, "Asset tests failed")
