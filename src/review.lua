-- Browse what is in the room by category. The chosen target keeps sounding until it is gone or the room changes.
local M = { category = 1, target = nil, layer = false }

local FLAG = "Nightsight"

local function exists(id) return IdExists({ Id = id }) end
local function useable(id) return exists(id) and IsUseable({ Id = id }) end

-- Name, what is listed, and whether a chosen target is still worth sounding.
local CATEGORIES = {
	{ "Enemies", objects.enemiesAndCocoons, exists },
	{ "Rewards", objects.rewards, useable },
	{ "Exits", objects.exits, exists },
	{ "People and objects", objects.others, useable },
	{ "Traps", objects.traps, exists },
}

function canReview()
	return CurrentRun and CurrentRun.Hero and SessionMapState and not SessionMapState.IsPaused
		and IsInputAllowed({}) and IsEmpty(ActiveScreens)
end

-- step 0 picks the nearest; 1 and -1 move through the list, nearest first.
function M.move(step)
	if not canReview() then return end
	local label, collect = table.unpack(CATEGORIES[M.category])
	local ids = collect()
	if #ids == 0 then
		M.target = nil
		return speak("No " .. label:lower())
	end
	local index = step < 0 and 0 or 1
	if step ~= 0 then
		for i, id in ipairs(ids) do
			if id == M.target then index = i + step end
		end
	end
	index = (index - 1) % #ids + 1
	M.target, M.isPresent = ids[index], CATEGORIES[M.category][3]
	speak(objects.describe(M.target) .. ", " .. index .. " of " .. #ids)
end

function M.switch(step)
	if not canReview() then return end
	M.category = (M.category - 1 + step) % #CATEGORIES + 1
	speak(CATEGORIES[M.category][1] .. ", " .. #CATEGORIES[M.category][2]())
end

-- A used fountain or an emptied chest stays in the room, so existing is not enough.
function M.current()
	if M.target and not M.isPresent(M.target) then M.target = nil end
	return M.target
end

function M.again()
	if not canReview() then return end
	if not M.current() then return speak("No target") end
	speak(objects.describe(M.target))
end

-- Moves the player beside the chosen target, on the side they are already on if there is room.
function M.go()
	if not canReview() then return end
	if not M.current() then return speak("No target") end
	if IsCombatEncounterActive(CurrentRun) then return speak("Not during a fight") end
	local heroId = CurrentRun.Hero.ObjectId
	local toHero = GetAngleBetween({ Id = M.target, DestinationId = heroId })
	local point = SpawnObstacle({ Name = "InvisibleTarget", DestinationId = M.target, Group = "Scripting" })
	local free = false
	-- Most things can be used from 170 away.
	for _, distance in ipairs({ 120, 80, 160 }) do
		for _, turn in ipairs({ 0, 45, -45, 90, -90, 135, -135, 180 }) do
			local offset = CalcOffset(math.rad(toHero + turn), distance)
			Teleport({ Id = point, DestinationId = M.target, OffsetX = offset.X, OffsetY = offset.Y * 0.6 })
			free = not IsLocationBlocked({ Id = point })
			if free then break end
		end
		if free then break end
	end
	if free then
		Teleport({ Id = heroId, DestinationId = point })
		AngleTowardTarget({ Id = heroId, DestinationId = M.target })
	end
	Destroy({ Id = point })
	speak(free and "Teleported" or "No room there")
	return free
end

-- From the teleport menu. Sounds only when it could not teleport there.
function M.choose(id)
	M.target, M.isPresent = id, objects.door(id) and exists or useable
	if M.go() then M.target = nil end
end

local DOUBLE_PRESS = 0.6
local pressed

-- The controller has no button left over, so a double press teleports.
function M.againOrGo()
	local now = _worldTimeUnmodified
	if pressed and now >= pressed and now - pressed < DOUBLE_PRESS then
		pressed = nil
		return M.go()
	end
	pressed = now
	M.again()
end

function M.hold()
	if not canReview() then return end
	M.layer, M.used = true, false
	AddControlBlock("Use", FLAG)
	AddControlBlock("SpecialInteract", FLAG)
	FreezePlayerUnit(FLAG, { AllowedKeys = { MODIFIER } })
	TogglePlayerMove(true, FLAG)
end

-- Also polled, because a release during a room change or a menu is never reported.
function M.releaseIfNeeded()
	if not M.layer or IsControlDown({ Name = MODIFIER }) then return end
	M.layer = false
	UnfreezePlayerUnit(FLAG)
	RemoveControlBlock("Use", FLAG)
	RemoveControlBlock("SpecialInteract", FLAG)
	-- A tap without another button. Every button is taken while it is held.
	if not M.used and canReview() then health.status() end
end

return M
