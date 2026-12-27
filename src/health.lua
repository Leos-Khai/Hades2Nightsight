-- Says the player's and bosses' health as it drops, and on request.
local M = {}

local heard = setmetatable({}, { __mode = "k" }) -- the last tenth of each health bar

local function name(id) return id and logic.clean(GetDisplayName({ Text = id })) or "" end

local function boss(bar, title, health, maxHealth)
	local percent = logic.dropped(heard, bar, (health or 0) / maxHealth)
	if percent then speak(title .. " " .. percent .. " percent", true) end
end

function M.tick()
	local hero = CurrentRun and CurrentRun.Hero
	if not hero or hero.IsDead or not hero.Health then return end
	if config.HealthWarnings then
		local percent = logic.dropped(heard, hero, hero.Health / GetHeroMaxAvailableHealth())
		if percent and not IsHealthHidden() then speak("Health " .. percent .. " percent") end
	end
	local encounter = CurrentRun.CurrentRoom and CurrentRun.CurrentRoom.Encounter
	for _, unit in pairs(ActiveEnemies or {}) do
		local wanted
		if unit.IsBoss then wanted = config.BossHealth else wanted = config.MiniBossHealth end
		if wanted and unit.UseBossHealthBar and unit.HasHealthBar and not unit.IsDead then
			if not unit.UseGroupHealthBar then
				boss(unit, name(unit.HealthBarTextId or unit.Name), unit.Health, unit.MaxHealth)
			elseif encounter and encounter.GroupMaxHealth then
				boss(encounter, name(encounter.HealthBarTextId or unit.Name), encounter.GroupHealth, encounter.GroupMaxHealth)
			end
		end
	end
end

local function vitals(hero)
	local hidden = IsHealthHidden()
	return hidden and "Health hidden" or "Health " .. math.ceil(hero.Health) .. " of " .. GetHeroMaxAvailableHealth(),
		not hidden and (hero.HealthBuffer or 0) > 0 and "armor " .. math.ceil(hero.HealthBuffer) or "",
		GetResourceAmount("Money") .. " Gold"
end

function M.status()
	local hero = CurrentRun and CurrentRun.Hero
	if not hero or not hero.Health then return end
	speak(logic.join({ vitals(hero) }))
end

-- For the teleport menu. Nothing between nights, when none of it applies.
function M.rows()
	local hero = CurrentRun.Hero
	if hero.IsDead then return {} end
	local health, armor, gold = vitals(hero)
	local rows = { health }
	if armor ~= "" then rows[#rows + 1] = armor end
	rows[#rows + 1] = "Magick " .. math.floor(hero.Mana or 0) .. " of " .. math.floor(GetHeroMaxAvailableMana())
	rows[#rows + 1] = "Death Defiance " .. TableLength(hero.LastStands or {})
	rows[#rows + 1] = gold
	if (CurrentRun.NumRerolls or 0) > 0 then rows[#rows + 1] = "Rerolls " .. CurrentRun.NumRerolls end
	return rows
end

return M
