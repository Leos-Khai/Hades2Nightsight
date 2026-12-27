-- Reads the menus the game draws with its Lua scripts: shops, boons, Arcana, inventory, quests and so on.
-- All of them show details by changing the text of other components while a button's hover function runs,
-- so the text changed there is what belongs to the button. That covers every menu without a list of panels.
local M = {}

local hovered -- { id =, button = }
local last = {} -- what was spoken last, to speak only the difference after a press
local prefix, watched = {}, nil
local request = 0
local recording -- text boxes changed by the hover function that is running
local details = setmetatable({}, { __mode = "k" }) -- the same, kept for each button
local hidden = {} -- by id, from the last SetAlpha

local NAMES = {
	Codex = "Book of Shadows", GhostAdmin = "Cauldron", InventoryScreen = "Inventory", QuestLog = "Fated List",
	MarketScreen = "Broker", Shrine = "Oath of the Unseen", MetaUpgradeCardLayout = "Arcana cards",
	MetaUpgradeCardUpgradeLayout = "Upgrade Arcana cards", BountyBoard = "Chaos Trials", RunHistory = "Past nights",
	GameStats = "Statistics", MusicPlayer = "Music", TraitTrayScreen = "Your boons", WeaponShop = "Weapons and tools",
	CosmeticsShop = "Decorations", FamiliarCostumeShop = "Familiar costumes", SellTraits = "Sell boons",
	WellShop = "Well of Charon", SurfaceShop = "Hermes shop", NightsightTeleport = "Teleport",
	NightsightSettings = "Nightsight settings", NightsightSounds = "Learn the sounds, press one to hear it",
}

-- What is read when a screen opens. "Name*" is every component whose name starts so, from top to bottom.
local TITLE = { "TitleText", "ShopTitle", "SpellText", "SpellDescription", "TalentPointText", "CategoryTitleText", "RoomCount" }
local OPENING = {
	Shrine = { "TitleText", "ActiveShrinePoints", "BountyHeader", "BountyAvailable*", "SkellyHeader", "SkellyQuest*" },
	WeaponUpgradeScreen = { "TitleText", "Kills*", "Clears*", "UnderworldClear*", "UnderworldShrine*", "SurfaceClear*", "SurfaceShrine*" },
	RunClear = { "TitleText", "RunClearMessageText", "ClearTime*", "ShrinePoints*", "DamageDealt*", "DamageTaken*" },
	TradeScreen = { "TitleText", "SubtitleText", "GiveHintText", "GiveInfoBoxName", "GiveInfoBoxBacking", "GiveInfoBoxSubText",
		"GetHintText", "GetInfoBoxName", "GetInfoBoxBacking", "GetInfoBoxSubText", "*" },
}
-- Prompts have nothing to hover, so all of their text is read, with the buttons last.
local PROMPT = { "TitleText", "DescriptionText", "*" }

local function lines(id)
	return logic.sentence(rom.tolk.get_lines_from_thing(id))
end

local function display(name)
	return type(name) == "string" and HasDisplayName({ Text = name }) and GetDisplayName({ Text = name }) or nil
end

local function isAction(component)
	return component.OnMouseOverFunctionName == "MouseOverContextualAction" or component.ControlHotkey ~= nil
		or component.ControlHotkeys ~= nil or component.MouseControlHotkeys ~= nil
end

local function isButton(component)
	return component.OnMouseOverFunctionName ~= nil or component.OnPressedFunctionName ~= nil
end

local function isVisible(component)
	local state = hidden[component.Id]
	if state ~= nil then return not state end
	return not (type(component.Data) == "table" and component.Data.Alpha == 0)
end

local function componentsOf(screen)
	local found = {}
	for key, component in pairs(screen and screen.Components or {}) do
		if type(key) == "string" and type(component) == "table" and component.Id then found[key] = component end
	end
	return found
end

-- Resource icons become the name of the resource.
local iconsNamed = false
local function nameIcons()
	if iconsNamed then return end
	iconsNamed = true
	for name, data in pairs(ResourceData) do
		if type(data) == "table" then
			local label = display(data.CostTextId) or display(name)
			for _, path in pairs({ data.TextIconPath or false, data.IconPath or false }) do
				if path and label then logic.nameIcon(path, logic.clean(label)) end
			end
		end
	end
end

M.nameIcons = nameIcons

function M.resource(name)
	return logic.clean(display(ResourceData[name].CostTextId) or display(name) or name)
end

local function sorted(components, wanted)
	local list = {}
	for key, component in pairs(components) do
		if wanted(key, component) then
			local at = GetLocation({ Id = component.Id }) or {}
			list[#list + 1] = { key = key, component = component, y = math.floor((at.Y or 0) / 20), x = at.X or 0 }
		end
	end
	table.sort(list, function(a, b)
		if a.y ~= b.y then return a.y < b.y end
		if a.x ~= b.x then return a.x < b.x end
		return a.key < b.key
	end)
	return list
end

-- A price panel: name, amount, then an icon with how many the player owns.
local function price(id, resource)
	local text = rom.tolk.get_lines_from_thing(id)
	if #text < 3 then return logic.sentence(text) end
	local name = {}
	for i = 1, #text - 2 do name[i] = text[i] end
	return text[#text - 1] .. " " .. logic.sentence(name) .. ", you have " .. (GameState.Resources[resource] or 0)
end

-- A testament only shows pictures of its weapon and boss. Its encounter is named like "BossHecate01".
local function testament(component)
	local boss = component.BountyData.Encounters[1]:gsub("^Boss", ""):gsub("%d+$", "")
	return logic.join({ display(component.WeaponName) or "", display(boss) or boss, lines(component.Id) })
end

local function textOf(key, component)
	local resource = key and key:match("^ResourceIcon(.+)")
	if resource and ResourceData[resource] then return price(component.Id, resource) end
	if component.BountyData then return testament(component) end
	return lines(component.Id)
end

local function order(key)
	if key:find("ResourceIcon") or key:find("Sell") or key:find("Cost") or key:find("Amount") then return 7 end
	if key:find("Title") or key:find("Name") then return 1 end
	if key:find("Rarity") then return 3 end
	if key:find("Flavor") then return 9 end
	return 5
end

local function grasp()
	return GetCurrentMetaUpgradeCost() .. " of " .. GetMaxMetaUpgradeCost() .. " Grasp used"
end

-- What the game shows only with colours, frames and icons.
local function state(button, screen)
	local out, data = {}, type(button.Data) == "table" and button.Data or {}
	local function say(text) out[#out + 1] = text end
	local name = screen and screen.Name
	if button.Purchased then say("Purchased") end
	if button.Blocked then say("Locked") end
	if button.CategoryIndex and screen and button.CategoryIndex == screen.ActiveCategoryIndex then say("Selected") end
	if button.ChapterName and not button.EntryName and button.ChapterName == CodexStatus.SelectedChapterName then say("Selected") end
	if name == "KeepsakeRack" and button.ButtonKey and not data.Unlocked then say("Locked") end
	if (name == "KeepsakeRack" or name == "WeaponUpgradeScreen") and button.TraitData and HeroHasTrait(button.TraitData.Name) then say("Equipped") end
	if name == "QuestLog" and data.Name then
		if GameState.QuestStatus[data.Name] == "CashedOut" then say("Completed")
		elseif IsGameStateEligible(data, data.CompleteGameStateRequirements) then say("Reward ready") end
	end
	if name == "Shrine" and data.Name then say("Total Fear " .. GetTotalSpentShrinePoints()) end
	if button.TalentColumn then
		if data.Invested or data.QueuedInvested then say("Taken")
		elseif not button.Valid then say("Not available") end
	end
	if button.MetaUpgradeLayoutNum then
		say("Layout " .. button.MetaUpgradeLayoutNum)
		if button.MetaUpgradeLayoutNum == GameState.CurrentMetaUpgradeLayout then say("Selected") end
	end
	if button.CardName then
		local card, saved = MetaUpgradeCardData[button.CardName] or {}, GameState.MetaUpgradeState[button.CardName] or {}
		if button.CardState == "UNLOCKED" then
			say(saved.Equipped and "Equipped" or "Not equipped")
			say("Costs " .. (card.Cost or 0) .. " Grasp")
			say(grasp())
		else
			say("Locked")
		end
		say("Row " .. button.Row .. " column " .. button.Column)
	elseif screen and button == screen.Components.MemCostModule then
		say(grasp())
	end
	return out
end

-- Tabs and arrows that are only a picture.
local function fallbackName(button, screen, key)
	local category = button.Category
	if type(category) == "table" then category = category.Name end
	return display(button.ChapterName) or display(category) or type(button.Data) == "table" and display(button.Data.Name)
		or button.TraitData and display(button.TraitData.Name)
		or not button.MetaUpgradeLayoutNum and key and key:gsub("Button", ""):gsub("(%l)(%u)", "%1 %2") or nil
end

local function reading(button, id)
	local screen = button.Screen
	local components, keys = componentsOf(screen), {}
	for key, component in pairs(components) do keys[component.Id] = key end
	local parts, seen = {}, { [id] = true }
	local function add(rank, text) parts[#parts + 1] = { rank = rank, at = #parts, text = logic.clean(text) } end

	add(2, lines(id))
	if not isAction(button) then
		for _, detail in ipairs(details[button] or {}) do
			local key = keys[detail]
			local component = key and components[key] or { Id = detail }
			if not seen[detail] and not isButton(component) and isVisible(component) then
				seen[detail] = true
				local rank = key and order(key) or 4
				add(rank == 5 and 4 or rank, textOf(key, component))
			end
		end
		-- The rest of the row: "PurchaseButton2" goes with "PurchaseButtonTitle2", "SellText2" and so on.
		local row = keys[id] and keys[id]:match("^%a+(%d+)%a*$")
		if row then
			for _, item in ipairs(sorted(components, function(key, component)
				return key:match("^%a+(%d+)%a*$") == row and not seen[component.Id] and not isButton(component)
			end)) do add(order(item.key), textOf(item.key, item.component)) end
		end
	end
	table.sort(parts, function(a, b) if a.rank ~= b.rank then return a.rank < b.rank end return a.at < b.at end)
	local texts = {}
	for _, part in ipairs(parts) do texts[#texts + 1] = part.text end
	texts = logic.merge(texts)
	if #texts == 0 then texts[1] = fallbackName(button, screen, keys[id]) end
	-- After the name, so that it is heard early.
	for i, text in ipairs(state(button, screen)) do table.insert(texts, math.min(i + 1, #texts + 1), text) end
	return texts
end

local function statistics(screen)
	local out = {}
	for i = 1, screen.NumItems or 0 do
		for _, column in ipairs(screen.WeaponColumnHeaders) do
			local cell = screen.Components[column.ColumnName .. i]
			local text = cell and cell.Id and lines(cell.Id) or ""
			if text ~= "" then out[#out + 1] = (display(column.Text) or "") .. " " .. text end
		end
	end
	return out
end

local function opening(screen)
	local components = componentsOf(screen)
	local wanted = OPENING[screen.Name]
	if not wanted then
		wanted = PROMPT
		for _, component in pairs(components) do
			if component.OnMouseOverFunctionName and not isAction(component) then wanted = TITLE break end
		end
	end
	local out, seen, actions = {}, {}, {}
	local function add(key, component)
		if seen[component.Id] or not isVisible(component) then return end
		seen[component.Id] = true
		local target = isButton(component) and actions or out
		target[#target + 1] = textOf(key, component)
	end
	for _, name in ipairs(wanted) do
		local start = name:match("^(.*)%*$")
		if not start then
			if components[name] then add(name, components[name]) end
		else
			for _, item in ipairs(sorted(components, function(key) return key:sub(1, #start) == start end)) do add(item.key, item.component) end
		end
	end
	for _, text in ipairs(actions) do out[#out + 1] = text end
	local titled = components.TitleText or components.ShopTitle
	if not (titled and lines(titled.Id) ~= "") and NAMES[screen.Name] then table.insert(out, 1, NAMES[screen.Name]) end
	if screen.Name == "GameStats" then for _, text in ipairs(statistics(screen)) do out[#out + 1] = text end end
	return out
end

-- Text that shows which tab or page is open.
local function page(screen)
	local out = {}
	for _, key in ipairs({ "CategoryTitleText", "PageNumber", "TalentPointText" }) do
		local component = screen.Components[key]
		if component and component.Id then out[#out + 1] = lines(component.Id) end
	end
	if screen.Name == "GameStats" then for _, text in ipairs(statistics(screen)) do out[#out + 1] = text end end
	return out
end

local function flush(changesOnly)
	nameIcons()
	local out = prefix
	prefix = {}
	if watched then
		for _, text in ipairs(logic.added(watched.before, page(watched.screen))) do out[#out + 1] = text end
		watched = nil
	end
	if hovered and IdExists({ Id = hovered.id }) then
		local now = reading(hovered.button, hovered.id)
		-- Nothing opened or turned a page, so repeating the whole button after a press would only be noise.
		local texts = changesOnly and #out == 0 and last.id == hovered.id and logic.added(last.texts, now) or now
		last = { id = hovered.id, texts = now }
		for _, text in ipairs(texts) do out[#out + 1] = text end
	end
	speak(logic.join(out))
end

local function schedule(delay, changesOnly)
	request = request + 1
	local mine = request
	thread(function()
		waitUnmodified(delay)
		-- Most screens place the cursor before they have filled in their text.
		local screen, waited = hovered and hovered.button.Screen, 0
		while mine == request and screen and not screen.NightsightReady and screen.Name ~= "Dialog" and waited < 3 do
			waitUnmodified(0.05)
			waited = waited + 0.05
		end
		if mine == request then safely("menu text", flush, changesOnly) end
	end)
end

function M.hover(id, button)
	hovered = id and { id = id, button = button or {} }
	if hovered then schedule(0.05) end
end

function M.unhover(id)
	if hovered and hovered.id == id then hovered = nil end
end

-- HandleScreenInput starts once a screen is complete.
function M.ready(screen)
	if screen.NightsightReady or not screen.Components then return end
	screen.NightsightReady = true
	if hovered and hovered.button.Screen ~= screen then hovered = nil end
	nameIcons()
	for _, text in ipairs(opening(screen)) do prefix[#prefix + 1] = text end
	schedule(0.1)
end

-- Runs a game function that fills in the details of a button, and remembers which text it changed.
function M.record(button, base, ...)
	local outer, mine = recording, {}
	recording = mine
	local result = base(button, ...)
	if recording == mine then recording = outer end
	safely("details", function()
		local actions, kept, seen = {}, {}, {}
		for _, component in pairs(componentsOf(button.Screen)) do if isAction(component) then actions[component.Id] = true end end
		for _, item in ipairs(mine) do
			if outer then outer[#outer + 1] = item end
			seen[item.id] = item.shown
		end
		for _, item in ipairs(mine) do
			if seen[item.id] and not actions[item.id] then
				seen[item.id] = false
				kept[#kept + 1] = item.id
			end
		end
		-- A quest or codex entry that is already open is not filled in again.
		if #kept > 0 then details[button] = kept end
	end)
	return result
end

function M.text(args)
	if not recording or type(args) ~= "table" then return end
	local shown = args.FadeTarget ~= 0
	if shown and args.Text == nil and args.LuaKey == nil then return end
	for _, id in pairs(args.Ids or { args.Id }) do recording[#recording + 1] = { id = id, shown = shown } end
end

function M.alpha(args)
	if type(args) ~= "table" then return end
	if next(ActiveScreens or {}) == nil then
		if next(hidden) ~= nil then hidden = {} end
		return
	end
	for _, id in pairs(args.Ids or { args.Id }) do hidden[id] = args.Fraction == 0 end
end

-- Every hover and every press in a script menu goes through CallFunctionName.
function M.call(base, name, first, second, ...)
	if type(first) == "table" and name ~= nil then
		if name == first.OnMouseOverFunctionName then
			return M.record(first, function(button, ...) return base(name, button, ...) end, second, ...)
		end
		if first.Components and type(second) == "table" and name == second.OnPressedFunctionName then
			local before = safely("page", page, first)
			local result = base(name, first, second, ...)
			if before and ActiveScreens[first.Name] == first and not first.Closing then
				watched = { screen = first, before = before }
				schedule(0.15, true)
			end
			return result
		end
	end
	return base(name, first, second, ...)
end

return M
