-- Attack warnings and sonar.
local M = {}

local kinds = logic.parseKinds(import 'kinds.lua')
local SOUND = { swing = "Swing", shot = "Shot", slam = "Slam" }
local REACH = { swing = 800, shot = 1600, slam = 1600 }

-- Sound events in tracking_beacon.bank from HadesIIAccess (MIT).
local PING = {
	High = "{cb919672-4850-46ed-b501-0ba4f9b515ed}",
	Normal = "{40f54a8d-17a4-4d33-b03e-6fe020dac116}",
	Low = "{1463e33d-d26e-4974-a53d-f01ef54357ba}",
}
local MARKER = {
	High = "{d5d100a1-3424-4580-83c2-1ad7f317260a}",
	Normal = "{f7cda469-1321-4ef7-9222-d6cc027541a4}",
	Low = "{0c98f543-3e48-417f-b357-92983dfaeadd}",
}

local function targetsPlayer(enemy, aiData)
	if enemy.AlwaysTraitor or enemy.Charmed then return false end
	local target = aiData.TargetId
	return target == nil or target == enemy.ObjectId or ActiveEnemies[target] == nil
end

function M.warn(enemy, aiData)
	if not config.AttackWarnings or not CurrentRun or CurrentRun.Hero.IsDead or not targetsPlayer(enemy, aiData) then return end
	local slot = aiData.AttackSlots and aiData.AttackSlots[1]
	local projectile = aiData.ProjectileName or slot and slot.ProjectileName
	-- No projectile means a summon, howl or reposition, unless it is aimed at the player.
	if not projectile and aiData.TargetId ~= CurrentRun.Hero.ObjectId then return end
	local kind = kinds[projectile] or "swing"
	if GetDistance({ Id = CurrentRun.Hero.ObjectId, DestinationId = enemy.ObjectId }) > REACH[kind] then return end
	PlaySound({ Name = config.Sounds[SOUND[kind]], Id = enemy.ObjectId, ManagerCap = 100 })
end

-- Every sound the mod makes, and what to do about it.
local function lessons()
	local sounds = config.Sounds
	return {
		{ sounds.Swing, "Close swing. An enemy near you is about to hit. Dash away from the sound" },
		{ sounds.Shot, "Shot or beam. It comes from the enemy firing at you. Dash to the side" },
		{ sounds.Slam, "Ground slam. An area is about to be hit. Get away from it" },
		{ sounds.MoveAway, "Move away. You are standing in a blast or on burning ground. Go away from the sound until it stops" },
		{ sounds.GetClose, "Get close. Only the middle of this attack is safe. Go toward the sound until it stops. With the Vow of Return, it is a Revenant about to come back: reach it and use it" },
		{ sounds.Dash, "Dash now. A shockwave or blast is about to reach you" },
		{ sounds.Opening, "Boss is open. It is recovering from an attack, so hit back" },
		{ sounds.PoisonCure, "Poison cure. A steady tone from the nearest ready curing pool while you are poisoned. Follow it and use the pool" },
		{ PING.Normal, "Enemy, or a cocoon when no enemy is near, level with you. All enemy pings repeat faster as the enemy gets closer" },
		{ PING.High, "Enemy, up the screen" },
		{ PING.Low, "Enemy, down the screen" },
		{ MARKER.Normal, "Item you chose, level with you. It repeats faster as you get closer. With the Argent Skull, it is also the nearest shell once you have none left" },
		{ MARKER.High, "Item you chose, up the screen" },
		{ MARKER.Low, "Item you chose, down the screen" },
	}
end

function M.learn()
	local rows = {}
	for i, lesson in ipairs(lessons()) do
		rows[i] = { text = lesson[2], press = function()
			rom.tolk.silence()
			PlaySound({ Name = lesson[1], Id = CurrentRun.Hero.ObjectId })
		end }
	end
	list.open("NightsightSounds", rows, 1)
end

local nextPing = {}
local cureTarget, cureNext, cureHandles = nil, 0, {}

local function stopCure()
	for _, handle in ipairs(cureHandles) do
		StopSound({ Id = handle, Duration = 0.1 })
	end
	cureTarget, cureNext, cureHandles = nil, 0, {}
end

local function updateCure()
	if not config.DangerZones or not CurrentRun.Hero.CurrentlyPoisoned then
		stopCure()
		return
	end
	local cures = objects.poisonCures()
	local target = cures[1]
	if not target then
		stopCure()
		return
	end
	if target ~= cureTarget then
		stopCure()
		cureTarget = target
	end
	if _worldTimeUnmodified >= cureNext then
		cureNext = _worldTimeUnmodified + 1.35
		local handle = PlaySound({ Name = config.Sounds.PoisonCure, Id = target, ManagerCap = 100 })
		if handle then
			if #cureHandles >= 2 then table.remove(cureHandles, 1) end
			cureHandles[#cureHandles + 1] = handle
		end
	end
end

local function ping(id, distance, sounds)
	if _worldTimeUnmodified < (nextPing[id] or 0) then return end
	nextPing[id] = _worldTimeUnmodified + logic.interval(distance, config.SonarRange)
	local angle = GetAngleBetween({ Id = CurrentRun.Hero.ObjectId, DestinationId = id })
	PlaySound({ Name = sounds[logic.pitch(angle)], Id = id, ManagerCap = 100 })
end

local function sonar()
	if not canReview() then stopCure() return end
	local tracked = review.current()
	if tracked and (ActiveEnemies[tracked] or objects.cocoon(tracked) or not config.QuietInFights or not IsCombatEncounterActive(CurrentRun)) then
		ping(tracked, GetDistance({ Id = CurrentRun.Hero.ObjectId, DestinationId = tracked }), MARKER)
	end
	if config.DangerZones then
		local eggs, away = objects.eggs()
		local sound = config.Sounds.GetClose
		if eggs[1] then ping(eggs[1], away[eggs[1]], { High = sound, Normal = sound, Low = sound }) end
	end
	updateCure()
	if not config.EnemySonar then return end
	if (CurrentRun.Hero.Weapons or {}).WeaponLob and GetCurrentAmmo("WeaponLob") <= 0 then
		local shells, away = objects.shells()
		if shells[1] and shells[1] ~= tracked then ping(shells[1], away[shells[1]], MARKER) end
	end
	local ids, distance = objects.enemies(config.SonarRange)
	-- Up to 14 cocoons would drown out the enemies that come out of them.
	if #ids == 0 then ids, distance = objects.cocoons() end
	for i = 1, math.min(#ids, config.SonarEnemies) do
		if ids[i] ~= tracked then ping(ids[i], distance[ids[i]], PING) end
	end
end

local THREAD = "NightsightSonar"

function M.start()
	nextPing = {}
	stopCure()
	-- Rooms reuse the same id numbers, so an old target can seem to be in the new room.
	review.target = nil
	objects.forgetMarkers()
	danger.start()
	bosses.start()
	for _, bank in ipairs({ "tracking_beacon.bank", "attack_sounds.bank", "cure_tone.bank" }) do
		rom.audio.load_bank(rom.path.combine(_PLUGIN.plugins_mod_folder_path, bank))
	end
	if HasThread(THREAD) then return end
	thread(function()
		while true do
			-- Looked up each time so a hot reload replaces the running code.
			safely("review", review.releaseIfNeeded)
			safely("sonar", combat.tick)
			safely("health", health.tick)
			safely("danger", danger.tick)
			safely("bosses", bosses.tick)
			wait(0.05, THREAD)
		end
	end)
end

M.tick = sonar

return M
