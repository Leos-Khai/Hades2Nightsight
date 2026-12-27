-- The settings menu. Writing to config also saves it to the mod's file.
local M = {}

local function steps(range) return math.floor(range / 100) .. " steps" end

-- Name in config, label, and for numbers the values to go through and how to say them.
local OPTIONS = {
	{ "AttackWarnings", "Attack warning sounds" },
	{ "DangerZones", "Danger zone and shockwave sounds" },
	{ "Openings", "Boss opening sound" },
	{ "BossMoves", "Boss move names" },
	{ "EnemySonar", "Enemy sonar" },
	{ "SonarEnemies", "How many enemies sound at once", { 1, 2, 3, 4, 5 }, tostring },
	{ "SonarRange", "How far the sonar reaches", { 600, 900, 1200, 1600, 2000 }, steps },
	{ "QuietInFights", "Quiet item beacons during fights" },
	{ "HealthWarnings", "Health warnings" },
	{ "BossHealth", "Boss health" },
	{ "MiniBossHealth", "Mini-boss health" },
	{ "DamageNumbers", "Damage numbers" },
	{ "TrapDamage", "Trap and lava damage" },
	{ "SpokenLines", "Lines outside conversations" },
}

local function describe(option)
	local value, say = config[option[1]], option[4]
	return option[2] .. ", " .. (say and say(value) or value and "on" or "off")
end

local function change(option)
	local name, values = option[1], option[3]
	if not values then
		config[name] = not config[name]
		return
	end
	-- The file can hold a number that is not in the list, so this looks for the next higher one.
	local new = values[1]
	for i = #values, 1, -1 do if values[i] > config[name] then new = values[i] end end
	config[name] = new
end

function M.open()
	local rows = { { text = "Learn the sounds", press = function(screen)
		list.close(screen)
		combat.learn()
	end } }
	for _, option in ipairs(OPTIONS) do
		rows[#rows + 1] = { text = describe(option), press = function(_, button)
			change(option)
			ModifyTextBox({ Id = button.Id, Text = describe(option) })
		end }
	end
	list.open("NightsightSettings", rows, 1)
end

-- Opens one of the mod's menus from a keyboard key.
function M.key(menu)
	if not canReview() then return end
	if IsCombatEncounterActive(CurrentRun) then return speak("Not during a fight") end
	-- A keyboard callback is not a game thread, and the menu has to wait for input.
	thread(menu)
end

return M
