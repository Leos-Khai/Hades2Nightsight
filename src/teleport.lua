-- A menu of what is in the room. Choosing something teleports the player to it. Only a button press opens it.
local M = {}

local function everything()
	local ids = {}
	for _, list in ipairs({ objects.rewards(), objects.exits(), objects.others() }) do
		for _, id in ipairs(list) do ids[#ids + 1] = id end
	end
	return ids
end

local function rewardsAndObjects()
	local ids = objects.rewards()
	for _, id in ipairs(objects.others()) do ids[#ids + 1] = id end
	return ids
end

-- The settings and status come above the items, and the cursor starts on the first item.
local function open(ids, rows)
	local above = #rows
	for _, id in ipairs(ids) do
		rows[#rows + 1] = { text = objects.describe(id), press = function(screen)
			list.close(screen)
			review.choose(id)
		end }
	end
	list.open("NightsightTeleport", rows, above + 1)
end

local function header()
	local rows = { { text = "Nightsight settings", press = function(screen)
		list.close(screen)
		settings.open()
	end } }
	for _, text in ipairs(health.rows()) do rows[#rows + 1] = { text = text } end
	return rows
end

-- Without an empty message, the settings and status are always listed.
local function fromBoons(collect, empty)
	local tray = ActiveScreens.TraitTrayScreen
	if not tray or not tray.KeepOpen or tray.Closing or next(ActiveScreens, next(ActiveScreens)) then return end
	if IsCombatEncounterActive(CurrentRun) then return speak("Not during a fight") end
	local ids = collect()
	if empty and #ids == 0 then return speak(empty) end
	TraitTrayScreenClose(tray)
	open(ids, empty and {} or header())
end

function M.objects() fromBoons(rewardsAndObjects) end
function M.exits() fromBoons(objects.exits, "No exits") end

-- Where fighting is off, such as the Crossroads, the game does nothing with the boons button.
function M.everything()
	if review.layer or not canReview() then return end
	if not SessionMapState.WeaponsDisabled and not SessionState.InFlashback then return end
	open(everything(), header())
end

return M
