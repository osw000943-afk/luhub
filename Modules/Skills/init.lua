local Skills = {}

local function getChild(node, key)
	if node == nil then
		return nil
	end
	if type(node) == "table" then
		return node[key]
	end
	return nil
end

local function findNode(name, depth)
	local node = script
	for _ = 1, depth or 6 do
		if node == nil then
			break
		end
		local found = getChild(node, name)
		if found ~= nil then
			return found
		end
		node = getChild(node, "Parent")
	end
	return nil
end

local function requireNode(node)
	if node == nil then
		return nil
	end
	local ok, result = pcall(require, node)
	if ok then
		return result
	end
	return nil
end

local function requireSibling(name)
	return requireNode(findNode(name, 3))
end

local WeaponDatabase = requireSibling("WeaponDatabase")
local SkillDatabase = requireSibling("SkillDatabase")
local WeaponDetector = requireSibling("WeaponDetector")
local SkillInformation = requireSibling("SkillInformation")

local function call(object, method, ...)
	if object == nil or type(object[method]) ~= "function" then
		return nil
	end
	local results = table.pack(pcall(object[method], object, ...))
	if not results[1] then
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function udim2(xScale, xOffset, yScale, yOffset)
	if type(UDim2) == "table" and type(UDim2.new) == "function" then
		local ok, value = pcall(UDim2.new, xScale, xOffset, yScale, yOffset)
		if ok then
			return value
		end
	end
	return { xScale = xScale, xOffset = xOffset, yScale = yScale, yOffset = yOffset }
end

local function makeInstance(className, props, parent)
	local constructor = type(Instance) == "table" and Instance.new or nil
	if type(constructor) ~= "function" then
		return nil
	end
	local ok, instance = pcall(constructor, className)
	if not ok or instance == nil then
		return nil
	end
	for key, value in pairs(props or {}) do
		if value ~= nil then
			pcall(function()
				instance[key] = value
			end)
		end
	end
	if parent ~= nil then
		pcall(function()
			instance.Parent = parent
		end)
	end
	return instance
end

local state = {
	context = nil,
	enabled = false,
	initialised = false,
	destroyed = false,
	root = nil,
	listContent = nil,
	weaponDatabase = nil,
	skillDatabase = nil,
	detector = nil,
	information = nil,
	controls = {},
	views = {},
	callbacks = {},
	category = "All",
	search = "",
	favoritesOnly = false,
	selected = nil,
	compareLeft = nil,
	compareRight = nil,
	configSubscription = nil,
}

local function readConfig(path, fallback)
	local value = call(state.context and state.context.config, "Get", path, fallback)
	return value == nil and fallback or value
end

local function themeColor(context, name, fallback)
	local theme = context and context.ui and context.ui.theme
	if type(name) == "string" then
		local value = call(theme, "Get", name)
		if value ~= nil then
			return value
		end
	end
	return fallback
end

local function uiHelper(name)
	local ui = state.context and state.context.ui
	if type(ui) ~= "table" then
		return nil
	end
	local helper = ui[name]
	if type(helper) == "table" and type(helper.new) == "function" then
		return helper
	end
	return nil
end

local function newText(parent, text, name, color)
	local components = state.context and state.context.ui and state.context.ui.components
	if type(components) == "table" and type(components.Label) == "function" then
		local ok, object = pcall(components.Label, components, parent, { text = text, Text = text, name = name })
		if ok and object ~= nil then
			return {
				instance = object,
				SetText = function(_, value)
					return call(object, "SetText", value)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
			}
		end
	end
	local label = makeInstance("TextLabel", {
		Name = name or "Label",
		Size = udim2(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Text = text or "",
		TextColor3 = color or themeColor(state.context, "Text"),
		TextSize = 13,
	}, parent)
	return {
		instance = label,
		SetText = function(_, value)
			if label ~= nil then
				pcall(function()
					label.Text = tostring(value)
				end)
			end
		end,
		Destroy = function()
			if label ~= nil then
				pcall(function()
					label:Destroy()
				end)
			end
		end,
	}
end

local function newButton(parent, text, name, onClick)
	local components = state.context and state.context.ui and state.context.ui.components
	if type(components) == "table" and type(components.Button) == "function" then
		local ok, object = pcall(components.Button, components, parent, { text = text, Text = text, name = name })
		if ok and object ~= nil then
			call(object, "SetCallback", onClick)
			return {
				instance = object,
				SetText = function(_, value)
					return call(object, "SetText", value)
				end,
				SetCallback = function(_, callback)
					return call(object, "SetCallback", callback)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
			}
		end
	end
	local button = makeInstance("TextButton", {
		Name = name or "Button",
		Size = udim2(1, -8, 0, 26),
		Position = udim2(0, 4, 0, 0),
		BackgroundColor3 = themeColor(state.context, "SecondarySurface"),
		Text = text or "",
		TextSize = 13,
	}, parent)
	local callback = onClick
	if button ~= nil and button.MouseButton1Click ~= nil then
		pcall(function()
			button.MouseButton1Click:Connect(function()
				if callback then
					callback()
				end
			end)
		end)
	end
	return {
		instance = button,
		SetText = function(_, value)
			if button ~= nil then
				pcall(function()
					button.Text = tostring(value)
				end)
			end
		end,
		SetCallback = function(_, value)
			callback = value
		end,
		Fire = function()
			if callback then
				callback()
			end
		end,
		Destroy = function()
			if button ~= nil then
				pcall(function()
					button:Destroy()
				end)
			end
		end,
	}
end

local function makeDropdown(parent, opts)
	opts = opts or {}
	local helper = uiHelper("Dropdown")
	if helper ~= nil then
		local ok, object = pcall(helper.new, helper, parent, {
			label = opts.label,
			items = opts.items or {},
			value = opts.value,
			onChange = opts.onChange,
		})
		if ok and object ~= nil then
			return {
				instance = call(object, "GetInstance") or object,
				SetItems = function(_, items)
					return call(object, "SetItems", items)
				end,
				SetValue = function(_, value)
					return call(object, "SetValue", value)
				end,
				GetValue = function()
					return call(object, "GetValue")
				end,
				SetCallback = function(_, callback)
					return call(object, "SetCallback", callback)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
				Fire = function(_, value)
					return call(object, "SetValue", value)
				end,
			}
		end
	end
	local items = opts.items or {}
	local value = opts.value or items[1] or "All"
	local callback = opts.onChange
	local wrapper = {}
	local button = newButton(parent, tostring(value), opts.label or "Dropdown", function()
		local index = table.find(items, value) or 0
		value = items[index + 1] or items[1]
		button:SetText(opts.label and (opts.label .. ": " .. tostring(value)) or tostring(value))
		if callback then
			callback(value)
		end
	end)
	function wrapper:SetItems(nextItems)
		items = type(nextItems) == "table" and nextItems or {}
		if not table.find(items, value) then
			value = items[1]
		end
		return items
	end
	function wrapper:SetValue(nextValue)
		value = nextValue
		button:SetText(opts.label and (opts.label .. ": " .. tostring(value)) or tostring(value))
		if callback then
			callback(value)
		end
		return value
	end
	function wrapper:GetValue()
		return value
	end
	function wrapper:SetCallback(nextCallback)
		callback = nextCallback
	end
	function wrapper:GetInstance()
		return button.instance
	end
	function wrapper:Destroy()
		button:Destroy()
	end
	function wrapper:Fire(nextValue)
		return wrapper:SetValue(nextValue)
	end
	return wrapper
end

local function makeSearch(parent, opts)
	opts = opts or {}
	local helper = uiHelper("SearchBar")
	if helper ~= nil then
		local ok, object = pcall(helper.new, helper, parent, {
			placeholder = opts.placeholder,
			onChange = opts.onChange,
		})
		if ok and object ~= nil then
			return {
				instance = call(object, "GetInstance") or object,
				GetText = function()
					return call(object, "GetText") or ""
				end,
				SetText = function(_, text)
					return call(object, "SetText", text)
				end,
				SetCallback = function(_, callback)
					return call(object, "SetCallback", callback)
				end,
				Clear = function()
					return call(object, "Clear")
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
				Fire = function(_, text)
					return call(object, "SetText", text)
				end,
			}
		end
	end
	local text = ""
	local callback = opts.onChange
	local box = makeInstance("TextBox", {
		Name = "SearchBar",
		Size = udim2(1, -8, 0, 28),
		Position = udim2(0, 4, 0, 0),
		PlaceholderText = opts.placeholder or "Search",
		Text = "",
	}, parent)
	if box ~= nil and type(box.GetPropertyChangedSignal) == "function" then
		pcall(function()
			box:GetPropertyChangedSignal("Text"):Connect(function()
				text = box.Text
				if callback then
					callback(text)
				end
			end)
		end)
	end
	return {
		instance = box,
		GetText = function()
			return text
		end,
		SetText = function(_, value)
			text = tostring(value)
			if box ~= nil then
				pcall(function()
					box.Text = text
				end)
			end
			if callback then
				callback(text)
			end
			return text
		end,
		SetCallback = function(_, value)
			callback = value
		end,
		Clear = function()
			text = ""
			if box ~= nil then
				pcall(function()
					box.Text = ""
				end)
			end
			if callback then
				callback("")
			end
		end,
		Destroy = function()
			if box ~= nil then
				pcall(function()
					box:Destroy()
				end)
			end
		end,
		Fire = function(_, value)
			text = tostring(value)
			if callback then
				callback(text)
			end
		end,
	}
end

local function makeToggle(parent, opts)
	opts = opts or {}
	local helper = uiHelper("Toggle")
	if helper ~= nil then
		local ok, object = pcall(helper.new, helper, parent, {
			label = opts.label,
			description = opts.description,
			value = opts.value,
			onChange = opts.onChange,
		})
		if ok and object ~= nil then
			return {
				instance = call(object, "GetInstance") or object,
				SetState = function(_, value)
					return call(object, "SetState", value)
				end,
				GetState = function()
					return call(object, "GetState")
				end,
				SetCallback = function(_, callback)
					return call(object, "SetCallback", callback)
				end,
				Destroy = function()
					return call(object, "Destroy")
				end,
				Fire = function(_, value)
					return call(object, "SetState", value)
				end,
			}
		end
	end
	local value = opts.value == true
	local callback = opts.onChange
	local button = newButton(parent, (value and "[x] " or "[ ] ") .. tostring(opts.label or "Toggle"), "Toggle", function()
		value = not value
		button:SetText((value and "[x] " or "[ ] ") .. tostring(opts.label or "Toggle"))
		if callback then
			callback(value)
		end
	end)
	return {
		instance = button.instance,
		SetState = function(_, nextValue)
			value = nextValue == true
			button:SetText((value and "[x] " or "[ ] ") .. tostring(opts.label or "Toggle"))
			if callback then
				callback(value)
			end
			return value
		end,
		GetState = function()
			return value
		end,
		SetCallback = function(_, nextCallback)
			callback = nextCallback
		end,
		Destroy = function()
			button:Destroy()
		end,
		Fire = function(_, nextValue)
			value = nextValue == true
			if callback then
				callback(value)
			end
		end,
	}
end

local function track(connection)
	if connection ~= nil then
		call(state.context and state.context.cleanup, "TrackConnection", "Skills", connection)
	end
	return connection
end

local function applyFilters()
	if state.weaponDatabase == nil then
		return {}
	end
	local records
	if state.category == "Skills" or state.category == "Skills & Fruits" then
		records = call(state.skillDatabase, "Filter", state.category) or {}
	else
		records = call(state.weaponDatabase, "Filter", state.category) or {}
	end
	if state.search ~= "" then
		local fields = { "id", "name", "description", "category", "type", "source" }
		local matched = call((state.category == "Skills" and state.skillDatabase or state.weaponDatabase), "Search", state.search, fields) or {}
		local seen = {}
		for _, record in ipairs(matched) do
			seen[record.id] = true
		end
		local filtered = {}
		for _, record in ipairs(records) do
			if seen[record.id] then
				table.insert(filtered, record)
			end
		end
		records = filtered
	end
	if state.favoritesOnly then
		local favorites = {}
		for _, record in ipairs(Skills.GetFavorites()) do
			favorites[record.id] = true
		end
		local filtered = {}
		for _, record in ipairs(records) do
			if favorites[record.id] then
				table.insert(filtered, record)
			end
		end
		records = filtered
	end
	Skills.RenderList(records)
	return records
end

function Skills.RenderList(records)
	for _, view in ipairs(state.views) do
		call(view, "Destroy")
	end
	state.views = {}
	if state.listContent == nil then
		return
	end
	for index, record in ipairs(records or {}) do
		local label = tostring(record.name or record.id or "Unknown")
		if record.verified ~= true then
			label = label .. " (unverified)"
		end
		local button = newButton(state.listContent, label, "Record" .. tostring(index), function()
			Skills.Select(record.id)
		end)
		table.insert(state.views, button)
	end
	if #(records or {}) == 0 then
		table.insert(state.views, newText(state.listContent, "No matching records", "EmptyState"))
	end
end

function Skills.Select(id)
	local record = call(state.weaponDatabase, "Get", id) or call(state.skillDatabase, "Get", id)
	if record == nil then
		return nil
	end
	state.selected = record
	if state.information ~= nil then
		state.information:Show(record)
	end
	return record
end

function Skills.SetCategory(category)
	state.category = category
	call(state.context and state.context.config, "Set", "skills.category", category)
	applyFilters()
	return state.category
end

function Skills.SetSearch(text)
	state.search = type(text) == "string" and text or ""
	applyFilters()
	return state.search
end

function Skills.SetFavoritesOnly(value)
	state.favoritesOnly = value == true
	call(state.context and state.context.config, "Set", "skills.showFavoritesOnly", state.favoritesOnly)
	applyFilters()
	return state.favoritesOnly
end

function Skills.Compare(a, b)
	state.compareLeft = a
	state.compareRight = b
	local left = type(a) == "table" and a or call(state.weaponDatabase, "Get", a)
	local right = type(b) == "table" and b or call(state.weaponDatabase, "Get", b)
	local result = call(state.weaponDatabase, "Compare", left or {}, right or {})
	if state.controls.comparison ~= nil then
		local lines = {}
		for _, field in ipairs(result and result.fields or {}) do
			table.insert(lines, string.format("%s: %s vs %s", field.field, tostring(field.a), tostring(field.b)))
		end
		state.controls.comparison:SetText(table.concat(lines, "\n"))
	end
	return result
end

local function buildUI()
	if state.root ~= nil then
		return true
	end
	state.root = call(state.context and state.context.ui and state.context.ui.window, "GetContentFrame", "skills")
	if state.root == nil then
		return false
	end
	local categories = call(state.weaponDatabase, "GetCategories") or { "All" }
	local skillCategories = call(state.skillDatabase, "GetCategories") or {}
	for _, category in ipairs(skillCategories) do
		if not table.find(categories, category) then
			table.insert(categories, category)
		end
	end
	state.callbacks = {
		onCategory = Skills.SetCategory,
		onSearch = Skills.SetSearch,
		onFavoriteFilter = Skills.SetFavoritesOnly,
		onSelect = Skills.Select,
		onCompare = Skills.Compare,
	}
	state.controls.category = makeDropdown(state.root, {
		label = "Category",
		items = categories,
		value = state.category,
		onChange = Skills.SetCategory,
	})
	state.controls.search = makeSearch(state.root, {
		placeholder = "Search weapons and skills",
		onChange = Skills.SetSearch,
	})
	state.controls.favorites = makeToggle(state.root, {
		label = "Favorites only",
		value = state.favoritesOnly,
		onChange = Skills.SetFavoritesOnly,
	})
	local listFrame = makeInstance("Frame", {
		Name = "SkillList",
		Size = udim2(0, 340, 1, -120),
		Position = udim2(0, 16, 0, 110),
		BackgroundTransparency = 1,
	}, state.root)
	local scroll = uiHelper("ScrollContainer")
	if scroll ~= nil then
		local ok, object = pcall(scroll.new, scroll, listFrame, {})
		if ok and object ~= nil then
			state.listContent = call(object, "GetContent") or listFrame
			state.controls.scroll = object
		else
			state.listContent = listFrame
		end
	else
		state.listContent = listFrame
	end
	state.information = SkillInformation.new(state.context, state.root, { database = state.skillDatabase })
	call(state.information, "Init", state.context)
	state.controls.comparison = newText(state.root, "Select two weapons to compare", "Comparison")
	local weaponIds = {}
	for _, record in ipairs(call(state.weaponDatabase, "GetAll") or {}) do
		table.insert(weaponIds, record.id)
	end
	if #weaponIds == 0 then
		table.insert(weaponIds, "All")
	end
	state.controls.compareLeft = makeDropdown(state.root, {
		label = "Compare A",
		items = weaponIds,
		value = weaponIds[1],
		onChange = function(value)
			state.compareLeft = value
			Skills.Compare(state.compareLeft, state.compareRight)
		end,
	})
	state.controls.compareRight = makeDropdown(state.root, {
		label = "Compare B",
		items = weaponIds,
		value = weaponIds[1],
		onChange = function(value)
			state.compareRight = value
			Skills.Compare(state.compareLeft, state.compareRight)
		end,
	})
	applyFilters()
	return true
end

local function readSettings()
	state.category = readConfig("skills.category", "All")
	state.favoritesOnly = readConfig("skills.showFavoritesOnly", false) == true
	call(state.controls.category, "SetValue", state.category)
	call(state.controls.favorites, "SetState", state.favoritesOnly)
end

function Skills.Init(context)
	if type(context) ~= "table" then
		return false, "context must be a table"
	end
	if state.initialised and not state.destroyed then
		return true
	end
	state.destroyed = false
	state.enabled = false
	state.context = context
	state.weaponDatabase = WeaponDatabase.new(context)
	state.skillDatabase = SkillDatabase.new(context)
	state.detector = WeaponDetector.new(context, state.weaponDatabase, { autoTick = false })
	call(state.weaponDatabase, "Init", context)
	call(state.skillDatabase, "Init", context)
	call(state.detector, "Init", context)
	readSettings()
	buildUI()
	state.configSubscription = track(call(context.config, "Subscribe", "skills", readSettings))
	if context.signals ~= nil and type(context.signals.ConfigChanged) == "table" then
		local bus = call(context.events, "ForModule", "Skills")
		track(call(bus, "Connect", context.signals.ConfigChanged, readSettings))
	end
	state.initialised = true
	return true
end

function Skills.Enable()
	if state.destroyed then
		return false, "module destroyed"
	end
	if not state.initialised then
		local ok, err = Skills.Init(state.context)
		if not ok then
			return false, err
		end
	end
	if state.enabled then
		return true
	end
	state.enabled = true
	call(state.weaponDatabase, "Enable")
	call(state.skillDatabase, "Enable")
	call(state.detector, "Enable")
	call(state.information, "Enable")
	readSettings()
	applyFilters()
	return true
end

function Skills.Disable()
	if not state.enabled then
		return true
	end
	state.enabled = false
	call(state.detector, "Disable")
	call(state.information, "Disable")
	return true
end

function Skills.Destroy()
	Skills.Disable()
	call(state.configSubscription, "Disconnect")
	state.configSubscription = nil
	call(state.weaponDatabase, "Destroy")
	call(state.skillDatabase, "Destroy")
	call(state.detector, "Destroy")
	call(state.information, "Destroy")
	call(state.controls.scroll, "Destroy")
	for name, control in pairs(state.controls) do
		call(control, "Destroy")
		state.controls[name] = nil
	end
	for _, view in ipairs(state.views) do
		call(view, "Destroy")
	end
	state.views = {}
	state.listContent = nil
	state.root = nil
	local bus = call(state.context and state.context.events, "ForModule", "Skills")
	if bus ~= nil then
		call(bus, "DisconnectAll")
	end
	call(state.context and state.context.cleanup, "CleanupModule", "Skills")
	state.destroyed = true
	state.initialised = false
	return true
end

function Skills.GetStatus()
	return {
		name = "Skills",
		enabled = state.enabled,
		initialised = state.initialised,
		destroyed = state.destroyed,
		details = {
			weapons = Skills.GetWeaponsCount(),
			skills = Skills.GetSkillsCount(),
			category = state.category,
			search = state.search,
			favoritesOnly = state.favoritesOnly,
			favorites = #Skills.GetFavorites(),
			detected = state.detector and call(state.detector, "GetStatus") or nil,
		},
	}
end

function Skills.GetWeapons()
	return state.weaponDatabase and call(state.weaponDatabase, "GetAll") or {}
end

function Skills.GetSkills()
	return state.skillDatabase and call(state.skillDatabase, "GetAll") or {}
end

function Skills.GetWeaponsCount()
	return #Skills.GetWeapons()
end

function Skills.GetSkillsCount()
	return #Skills.GetSkills()
end

function Skills.GetFavorites()
	local records = state.weaponDatabase and call(state.weaponDatabase, "GetFavorites") or {}
	local ids = {}
	for _, record in ipairs(records) do
		table.insert(ids, record.id)
	end
	records.ids = ids
	return records
end

function Skills.ToggleFavorite(id)
	if id == nil then
		return false
	end
	if state.weaponDatabase ~= nil and call(state.weaponDatabase, "Get", id) ~= nil then
		state.weaponDatabase:ToggleFavorite(id)
	elseif state.skillDatabase ~= nil and call(state.skillDatabase, "Get", id) ~= nil then
		state.skillDatabase:ToggleFavorite(id)
	elseif state.weaponDatabase ~= nil then
		state.weaponDatabase:ToggleFavorite(id)
	end
	call(state.skillDatabase, "RefreshFavorites")
	call(state.weaponDatabase, "RefreshFavorites")
	applyFilters()
	return state.weaponDatabase and state.weaponDatabase:IsFavorite(id) or false
end

function Skills.GetCallbacks()
	return state.callbacks
end

function Skills.GetCategory()
	return state.category
end

function Skills.GetSearch()
	return state.search
end

function Skills.GetDetectedWeapons()
	return state.detector and call(state.detector, "GetDetected") or {}
end

return Skills
