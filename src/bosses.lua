-- For bosses and mini-bosses: names their moves, sounds when one leaves them open, and says when they cannot be hurt.
local M = {}

local moves = import 'moves.lua'
local SHORTEST_OPENING = 1.0
local shielded, said = {}, {}

local function big(unit) return unit.IsBoss or unit.UseBossHealthBar end
local function name(unit) return logic.clean(GetDisplayName({ Text = unit.HealthBarTextId or unit.Name })) end
local function ally(unit) return unit.AlwaysTraitor or unit.Charmed end

function M.move(enemy, aiData)
	if not config.BossMoves or not big(enemy) or ally(enemy) then return end
	local move = logic.longest(moves, aiData.WeaponName or enemy.WeaponName or "")
	local last = said[enemy.ObjectId]
	-- Parts of one combo share a name.
	if not move or move == "" or last and last.move == move and _worldTimeUnmodified - last.time < 3 then return end
	said[enemy.ObjectId] = { move = move, time = _worldTimeUnmodified }
	speak(move, true)
end

-- Called when an attack has finished, before the enemy waits to recover.
function M.opening(enemy, aiData)
	if not config.Openings or not big(enemy) or ally(enemy) or enemy.IsDead or enemy.ForcedWeaponInterrupt or not canReview() then return end
	local wait = CalcEnemyWait(enemy, aiData.PostAttackDuration or aiData.PostAttackDurationMin, { MinWaitTime = aiData.PostAttackMinWaitTime })
	if wait < SHORTEST_OPENING or IsInvulnerable({ Id = enemy.ObjectId }) or IsUntargetable({ Id = enemy.ObjectId }) then return end
	PlaySound({ Name = config.Sounds.Opening, Id = enemy.ObjectId, ManagerCap = 100 })
end

function M.tick()
	if not config.BossMoves or not canReview() or not IsCombatEncounterActive(CurrentRun) then return end
	for id, unit in pairs(ActiveEnemies) do
		if big(unit) and unit.HasHealthBar and not unit.IsDead and not ally(unit) then
			local state = shielded[id]
			if IsInvulnerable({ Id = id }) then
				if not state then shielded[id] = { since = _worldTimeUnmodified }
				-- Many moves protect a boss for an instant.
				elseif not state.said and _worldTimeUnmodified - state.since >= 1 then
					state.said = true
					speak(name(unit) .. " can't be hurt", true)
				end
			elseif state then
				shielded[id] = nil
				if state.said then speak(name(unit) .. " can be hurt", true) end
			end
		end
	end
end

function M.start() shielded, said = {}, {} end

return M
