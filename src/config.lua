return {
	enabled = true;
	-- Read the title screen, settings, key bindings, save slots, pause menu and dialogs.
	ReadMenus = true;
	-- Read in-game choices such as boons, dialogue and banners. Turn off if another mod does this.
	ReadInGame = true;
	-- Say your health each time it drops into a lower tenth.
	HealthWarnings = true;
	-- The same for bosses, and for mini-bosses that have a health bar at the top of the screen.
	BossHealth = true;
	MiniBossHealth = false;
	-- Read the short lines characters say outside conversations. The actors speak them too, at the same time.
	SpokenLines = false;
	-- Say the damage you deal and take, added up over a moment.
	DamageNumbers = false;
	-- Set to false so traps, lava and other hazards in the room do not hurt you.
	TrapDamage = true;
	-- Play a sound from an enemy's position when it starts winding up an attack.
	AttackWarnings = true;
	-- Pulse while you stand where a blast is about to land, and beep when a shockwave is about to reach you.
	DangerZones = true;
	-- Sound from a boss or mini-boss when it finishes an attack and needs a second or more to recover.
	Openings = true;
	-- Name the moves of bosses and mini-bosses as they start, and say when one cannot be hurt.
	BossMoves = true;
	-- Repeating pings from the nearest enemies. Faster means closer. High pitch is up the screen, low is down.
	EnemySonar = true;
	-- How many enemies ping at once.
	SonarEnemies = 3;
	-- How far the sonar reaches. 100 is about one step.
	SonarRange = 1200;
	-- Silence the exit, reward or object you chose while a fight is on. It sounds again afterwards.
	QuietInFights = true;
	-- From attack_sounds.bank, made by tests/gen_sounds.py. The name of any sound in the game works too.
	Sounds = {
		-- Close-range swing.
		Swing = "{1463e33d-d26e-4974-a53d-f01eaf190de0}";
		-- Something flying or beaming at you.
		Shot = "{0c98f543-3e48-417f-b357-929867a0b087}";
		-- An area on the ground is about to be hit.
		Slam = "{f7cda469-1321-4ef7-9222-d6cc582f1bfe}";
		-- Plays from the middle of a blast you should leave.
		MoveAway = "{cb919672-4850-46ed-b501-0ba4a3ef4fb7}";
		-- Plays from the middle of an attack that is only safe close to it.
		GetClose = "{40f54a8d-17a4-4d33-b03e-6fe07a809b4c}";
		-- A shockwave is about to reach you.
		Dash = "{d5d100a1-3424-4580-83c2-1ad7a94d7c50}";
		-- A boss is recovering from its attack.
		Opening = "{0381e8ca-ae3a-41ea-99b2-cc648655a50f}";
		-- Steady tone from the nearest ready curing pool while you are poisoned.
		PoisonCure = "{1463e33d-d26e-4974-a53d-f01e50e6f21f}";
	};
	-- Keyboard keys, written as "None Key" or "Shift Key".
	Keys = {
		PreviousTarget = "None OemOpenBrackets";
		NextTarget = "None OemCloseBrackets";
		PreviousCategory = "Shift OemOpenBrackets";
		NextCategory = "Shift OemCloseBrackets";
		Nearest = "None OemPipe";
		Repeat = "None OemQuotes";
		Teleport = "Shift OemQuotes";
		SoundGlossary = "Shift OemPipe";
		Health = "None OemSemicolon";
		Settings = "Shift OemSemicolon";
	};
}
