-- Sounds for blasts that are about to land on the player, and for shockwaves about to reach them.
local M = {}

local shapes = import 'zones.lua'
local DASH_LEAD = 0.4 -- seconds before a shockwave arrives, to leave time to react
local LARGEST_TO_LEAVE = 900 -- a ring wider than this can only be dashed through
local zones, nextPulse = {}, 0

local function hostile(unit)
	if not unit then return true end
	if unit == CurrentRun.Hero or unit.AlwaysTraitor or unit.Charmed then return false end
	return config.TrapDamage or not UnitSetData.Traps[unit.Name]
end

-- shortcut: the info lines show in the log whether a fight had dangers, remove them once the sounds are confirmed in the game.
local function add(name, shape, fuse, lasts, source)
	rom.log.info("Nightsight danger " .. name)
	zones[#zones + 1] = { name = name, shape = shape, fuse = fuse, ends = _worldTime + lasts, start = _worldTime, source = source }
end

-- The ground marker of a blast that is still counting down. SetAnimation is the first to know where it is.
local firing
function M.aim(enemy, aiData)
	firing = hostile(enemy) and aiData.ProjectileName or nil
end
local function marked(name, id, fuse)
	local shape = shapes[name]
	if not shape or shape.speed and shape.radius > LARGEST_TO_LEAVE then return end
	local blast = { radius = shape.radius, x = shape.x, y = shape.y, inner = shape.inner }
	-- One that follows the player cannot be walked out of.
	add(name, blast, fuse, fuse, { Id = id, dash = ProjectileData[name].AttachToTarget })
end
function M.marker(args)
	local data = firing and ProjectileData[firing]
	if not data or not args.ScaleRadius or args.Name ~= data.ReticleAnimation then return end
	marked(firing, args.DestinationId, data.Fuse)
	firing = nil
end
-- Polyphemus's falling boulders are the only marker made another way.
function M.effect(args)
	if args.Name == "PolyphemusBoulderWarningDecal" then marked("PolyphemusBoulderSky", args.DestinationId, 5) end
end

function M.created(args)
	local shape = shapes[args.name]
	-- Lava can outlive whatever made it, so its owner does not tell.
	if not config.TrapDamage and args.name:find("^Lava") then return end
	if not shape or args.triggeredById == CurrentRun.Hero.ObjectId or not hostile(args.TriggeredByTable) then return end
	local fuse = shape.fuse or 0
	if shape.kind == "wave" then
		add(args.name, shape, fuse, 15, { ProjectileId = args.ProjectileId, X = args.LocationX, Y = args.LocationY })
	elseif shape.kind == "pool" or shape.kind == "blast" and not shape.warned then
		add(args.name, shape, fuse, shape.total or fuse, { ProjectileId = args.ProjectileId })
	end
end

-- Attacks that cover most of the arena charge for seconds before the blast exists.
function M.windup(enemy, aiData)
	if not hostile(enemy) then return end
	local names = { aiData.ProjectileName }
	for _, slot in ipairs(aiData.AttackSlots or {}) do names[#names + 1] = slot.ProjectileName end
	local conditional = aiData.ConditionalProjectiles and aiData.ConditionalProjectiles[1]
	if conditional then names[#names + 1] = conditional.ProjectileName end
	for _, name in ipairs(names) do
		local shape = shapes[name]
		if shape and shape.kind == "windup" then
			local fuse = CalcEnemyWait(enemy, aiData.PreAttackDuration or 0.5) + (aiData.FireProjectileStartDelay or 0) + (shape.fuse or 0)
			add(name, shape, fuse, fuse, { Id = aiData.TargetId or enemy.ObjectId, owner = enemy })
		end
	end
end

local function locate(source)
	if source.owner and source.owner.IsDead then return end
	if source.Id then return IdExists({ Id = source.Id }) and GetLocation({ Id = source.Id }) end
	-- A shockwave spreads from where it began.
	if source.X then return source end
	return ProjectileExists({ Id = source.ProjectileId }) and GetLocation({ Id = source.ProjectileId, IsProjectile = true })
end

local SOUND = { away = "MoveAway", close = "GetClose" }

function M.tick()
	if #zones == 0 then return end
	local hero = GetLocation({ Id = CurrentRun.Hero.ObjectId })
	local soonest, act, x, y, kept = math.huge, nil, nil, nil, {}
	for _, zone in ipairs(zones) do
		local at = _worldTime <= zone.ends and locate(zone.source)
		if at and at.X then
			kept[#kept + 1] = zone
			local dx, dy = at.X - hero.X, at.Y - hero.Y
			local action, left = logic.threat(zone.shape, dx, dy, zone.fuse, _worldTime - zone.start)
			if action and zone.source.dash then action = "dash" end
			if action == "dash" then
				if left <= DASH_LEAD and not zone.dashed then
					zone.dashed = true
					if config.DangerZones and canReview() then
						rom.log.info("Nightsight dash sound " .. zone.name)
						PlaySound({ Name = config.Sounds.Dash, Id = CurrentRun.Hero.ObjectId, ManagerCap = 100 })
					end
				end
			elseif action and left < soonest then
				soonest, act, x, y = left, action, dx, dy
			end
		end
	end
	zones = kept
	if not act or not config.DangerZones or not canReview() or _worldTimeUnmodified < nextPulse then return end
	nextPulse = _worldTimeUnmodified + math.max(0.15, math.min(0.4, soonest * 0.25))
	rom.log.info("Nightsight danger sound " .. act)
	objects.soundAt("danger", config.Sounds[SOUND[act]], x, y)
end

function M.start() zones, nextPulse, firing = {}, 0, nil end

return M
