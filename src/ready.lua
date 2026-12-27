-- Runs once. Everything here calls through the globals set in reload.lua so hot reload works.

-- HadesIIAccess has its own beacons on the same keys, so leave those to it when it is installed.
hasOtherBeacons = rom.mods['FlatArther-HadesIIAccess'] ~= nil

modutil.mod.Path.Wrap("DoAttack", function(base, enemy, aiData, ...)
	safely("attack warning", combat.warn, enemy, aiData or enemy)
	if not hasOtherBeacons then
		safely("boss move", bosses.move, enemy, aiData or enemy)
		safely("windup", danger.windup, enemy, aiData or enemy)
	end
	return base(enemy, aiData, ...)
end)

-- A game bug: with a Chaos curse that makes boons Common, this fails on any reward that is not a boon.
modutil.mod.Path.Wrap("IsRarityForcedCommon", function(base, name, args)
	if not LootData[name] and not FieldLootData[name] then args = { IgnoreCurse = true } end
	return base(name, args)
end)

-- These kill outright unless you stand in a safe spot that is only drawn on the floor.
local chronosFloor = { ChronosCircle = true, ChronosCircleInverted = true, ChronosCircleInvertedSmall = true }
-- Lava can outlive whatever made it, so it is also known by its own name.
local function isTrap(args)
	local name = args.AttackerTable and args.AttackerTable.Name or args.AttackerName
	return name and UnitSetData.Traps[name] or (args.SourceProjectile or ""):find("^Lava")
end
modutil.mod.Path.Wrap("Damage", function(base, victim, args, ...)
	if victim == CurrentRun.Hero then
		if config.TrapDamage == false and isTrap(args) then return end
		if chronosFloor[args.SourceProjectile] and args.DamageAmount then
			args.DamageAmount = math.min(args.DamageAmount, 50)
		end
	end
	return base(victim, args, ...)
end)

-- The golden ring moves and is only drawn on the floor, so the whole map counts as inside it.
for _, name in ipairs({ "TrackCapturePointChallengeProgressReal", "TrackChronosPolymorphChallengeProgressReal" }) do
	modutil.mod.Path.Wrap(name, function(base, encounter, ...)
		encounter.CapturePointRadius = 9999
		return base(encounter, ...)
	end)
end

if config.ReadInGame then
	local function buttonId(args) return args.TriggeredByTable and args.TriggeredByTable.Id or args.triggeredById end
	OnMouseOver { function(args) safely("button", screens.hover, buttonId(args), args.TriggeredByTable) end }
	OnMouseOff { function(args) safely("button off", screens.unhover, buttonId(args)) end }
	modutil.mod.Path.Wrap("CallFunctionName", function(base, ...) return screens.call(base, ...) end)
	-- These also fill in details, without a hover, when their screen opens.
	for _, name in ipairs({ "QuestScreenShowDescription", "RunHistorySelectRun" }) do
		modutil.mod.Path.Wrap(name, function(base, button, ...)
			if button == nil then return base(button, ...) end
			return screens.record(button, base, ...)
		end)
	end
	modutil.mod.Path.Wrap("CodexOpenEntry", function(base, screen, button, ...)
		local args = table.pack(...)
		return screens.record(button, function() return base(screen, button, table.unpack(args, 1, args.n)) end)
	end)
	for _, name in ipairs({ "ModifyTextBox", "CreateTextBox" }) do
		modutil.mod.Path.Wrap(name, function(base, args, ...)
			safely("text", screens.text, args)
			local result = base(args, ...)
			if name == "CreateTextBox" then safely("pop-up", ingame.textBox, args) end
			return result
		end)
	end
	modutil.mod.Path.Wrap("InCombatTextArgs", function(base, args)
		return ingame.popup({ quick = (args.Duration or 0) < 1, target = args.TargetId }, base, args)
	end)
	modutil.mod.Path.Wrap("PopOverheadText", function(base, args)
		local unit = args.Text == "HealingAmount" and (args.Color == Color.RoyalBlue and "Magick" or "Health") or nil
		return ingame.popup({ quick = true, target = args.TargetId, unit = unit }, base, args)
	end)
	modutil.mod.Path.Wrap("ShowUseButton", function(base, id, ...) return ingame.popup({ object = id }, base, id, ...) end)
	for _, name in ipairs({ "DisplayInfoToast", "QuestAddedPresentation", "QuestUpdatedPresentation", "QuestCompletedPresentation", "ShowObjective" }) do
		modutil.mod.Path.Wrap(name, function(base, ...) return ingame.popup({}, base, ...) end)
	end
	for _, name in ipairs({ "UpdateObjective", "UpdateObjectiveDescription" }) do
		modutil.mod.Path.Wrap(name, function(base, objective, ...)
			local result = base(objective, ...)
			safely("objective", ingame.counter, objective)
			return result
		end)
	end
	modutil.mod.Path.Wrap("ResourceGainPresentation", function(base, name, amount, args)
		-- Gold is left to the next one.
		if not (args and args.SkipOverheadText) and not ResourceData[name].SkipFlyToInventory then safely("gain", ingame.gain, name, amount) end
		return base(name, amount, args)
	end)
	modutil.mod.Path.Wrap("DisplayDamageText", function(base, victim, args)
		safely("damage", ingame.damage, args)
		return base(victim, args)
	end)
	modutil.mod.Path.Wrap("DisplayPlayerDamageText", function(base, args)
		safely("damage", ingame.damage, args, true)
		return base(args)
	end)
	-- Losses come through here too.
	modutil.mod.Path.Wrap("MoneyGainPresentation", function(base, total, amount)
		safely("gain", ingame.gain, "Money", amount)
		return base(total, amount)
	end)
	modutil.mod.Path.Wrap("SetAlpha", function(base, args, ...)
		safely("alpha", screens.alpha, args)
		return base(args, ...)
	end)
	modutil.mod.Path.Wrap("HandleScreenInput", function(base, screen, ...)
		safely("screen", screens.ready, screen)
		return base(screen, ...)
	end)
	modutil.mod.Path.Wrap("DisplayTextLine", function(base, screen, source, line, ...)
		safely("dialogue", ingame.dialogue, source, line)
		return base(screen, source, line, ...)
	end)
	modutil.mod.Path.Wrap("OnLinePlayedSomething", function(base, line, ...)
		safely("spoken line", ingame.spokenLine, line)
		return base(line, ...)
	end)
	-- The second one runs instead when a save is loaded in a room that is already cleared.
	for _, name in ipairs({ "StartRoomPresentation", "RestoreUnlockRoomExitsPresentation" }) do
		modutil.mod.Path.Wrap(name, function(base, run, room, ...)
			safely("room name", ingame.room, room)
			return base(run, room, ...)
		end)
	end
	modutil.mod.Path.Wrap("ExitDoorUnlockedPresentation", function(base, ...)
		safely("exits open", ingame.exitUnlocked)
		return base(...)
	end)
	modutil.mod.Path.Wrap("ExorcismSequence", function(base, source, data, ...)
		return base(source, ingame.tabletData(data), ...)
	end)
	modutil.mod.Path.Wrap("ExorcismNextMovePresentation", function(base, source, args, user, move)
		safely("tablet", ingame.tabletMove, move)
		return base(source, args, user, move)
	end)
	modutil.mod.Path.Wrap("DisplayInfoBanner", function(base, source, args)
		safely("banner", ingame.banner, args)
		return base(source, args)
	end)
end

if not hasOtherBeacons then
	OnAnyLoad { function() safely("start", combat.start) end }

	OnProjectileCreation { function(args) safely("danger", danger.created, args) end }
	modutil.mod.Path.Wrap("AIFireProjectile", function(base, enemy, aiData, ...)
		safely("danger marker", danger.aim, enemy, aiData)
		return base(enemy, aiData, ...)
	end)
	modutil.mod.Path.Wrap("SetAnimation", function(base, args, ...)
		safely("danger marker", danger.marker, args)
		return base(args, ...)
	end)
	modutil.mod.Path.Wrap("CreateAnimation", function(base, args, ...)
		safely("danger marker", danger.effect, args)
		return base(args, ...)
	end)
	modutil.mod.Path.Wrap("AIFireWeapon", function(base, enemy, aiData, ...)
		local finished = base(enemy, aiData, ...)
		if finished then safely("opening", bosses.opening, enemy, aiData) end
		return finished
	end)

	local actions = {
		PreviousTarget = function() review.move(-1) end,
		NextTarget = function() review.move(1) end,
		PreviousCategory = function() review.switch(-1) end,
		NextCategory = function() review.switch(1) end,
		Nearest = function() review.move(0) end,
		Repeat = function() review.again() end,
		Teleport = function() review.go() end,
		Health = function() health.status() end,
		Settings = function() settings.key(settings.open) end,
		SoundGlossary = function() settings.key(combat.learn) end,
	}
	for name, action in pairs(actions) do
		rom.inputs.on_key_pressed { config.Keys[name], Name = "Nightsight: " .. name, function() safely(name, action) end }
	end

	OnControlPressed { MODIFIER, function() safely("hold", review.hold) end }
	OnControlReleased { MODIFIER, function() safely("release", review.releaseIfNeeded) end }

	OnControlPressed { "Codex", function() safely("teleport menu", teleport.objects) end }
	OnControlPressed { "Inventory", function() safely("teleport menu", teleport.exits) end }
	OnControlPressed { "AdvancedTooltip", function() safely("teleport menu", teleport.everything) end }

	local pad = {
		MenuLeft = actions.PreviousTarget, MenuRight = actions.NextTarget,
		Confirm = actions.PreviousCategory, MenuInfo = actions.NextCategory,
		Select = actions.Nearest, Cancel = function() review.againOrGo() end,
	}
	for control, action in pairs(pad) do
		OnControlPressed { control, function() if review.layer then review.used = true safely(control, action) end end }
	end
end
