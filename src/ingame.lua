-- Reads dialogue and banners drawn by the game's Lua scripts.
local M = {}

function M.dialogue(source, line)
	if line.Source then
		source = EnemyData[line.Source] or LootData[line.Source] or ConsumableData[line.Source] or source
	elseif line.UsePlayerSource then
		source = CurrentRun.Hero
	end
	source = source or {}
	local text = line.Text
	if line.Cue and line.Cue ~= "/EmptyCue" then
		local id = line.Cue:gsub("^/VO/", "")
		if HasDisplayName({ Text = id }) then text = id end
	end
	if not text then return end
	local speaker = line.SpeakerNameplateId or line.Speaker or source.Speaker or source.Name
	speaker = speaker and logic.clean(GetDisplayName({ Text = speaker })) or ""
	text = GetDisplayName({ Text = text })
	speak(speaker ~= "" and speaker .. ": " .. text or text)
end

-- The game has just put a line in its history if it also showed a subtitle for it, with the speaker worked out.
function M.spokenLine(line)
	local entry = CurrentRun.LineHistory[#CurrentRun.LineHistory]
	if not config.SpokenLines or not entry or entry.Text ~= line.Cue:sub(5) or not HasDisplayName({ Text = entry.Text }) then return end
	local source = EnemyData[entry.SourceName] or LootData[entry.SourceName] or {}
	local speaker = logic.clean(GetDisplayName({ Text = entry.SpeakerName or source.Speaker or entry.SourceName or "" }))
	local text = GetDisplayName({ Text = entry.Text })
	speak(speaker ~= "" and speaker .. ": " .. text or text, true)
end

-- The game has no name for a single room, only for its region, so the kind of room comes from its internal name.
local ROOM_KINDS = {
	{ "PreBoss", "before the boss" }, { "PostBoss", "after the boss" }, { "MiniBoss", "mini-boss" }, { "Boss", "boss" },
	{ "Shop", "shop" }, { "Story", "story" }, { "Reprieve", "fountain room" }, { "PreRun", "training grounds" },
}

local function roomData(room)
	return RoomData[room.Name] or room
end

function M.room(room)
	local data, dream = roomData(room), CurrentRun.IsDreamRun
	local region = "Biome" .. tostring(room.RoomSetName)
	if dream or not HasDisplayName({ Text = region }) then
		region = dream and data.DreamSaveProfileLocationText or data.SaveProfileLocationText
	end
	local parts = { region and GetDisplayName({ Text = region }) or "", "", "" }
	for _, kind in ipairs(ROOM_KINDS) do
		if room.Name:find(kind[1]) then parts[2] = kind[2] break end
	end
	if not CurrentHubRoom and CurrentRun.RunDepthCache then parts[3] = "location " .. CurrentRun.RunDepthCache end
	speak(logic.join(parts))
end

-- Seconds of holding the wrong buttons, or none, before the tablet minigame fails. The game allows about one.
local TABLET_PATIENCE = 10

-- The game already waits on each step until the right buttons have been held long enough, so only its limits change.
function M.tabletData(data)
	data = ShallowCopyTable(data)
	data.TotalCheckFails = math.huge
	data.ConsecutiveCheckFails = TABLET_PATIENCE / (data.InputCheckInterval or 0.1)
	data.RequireCorrectAtMoveSwitch = false
	return data
end

function M.tabletMove(move)
	speak(move.Left and move.Right and "Both" or move.Left and "Left" or "Right")
end

local unlocks = 0
-- Called for each exit, so wait for the last one and say it once.
function M.exitUnlocked()
	unlocks = unlocks + 1
	local mine = unlocks
	thread(function()
		waitUnmodified(0.3)
		if mine ~= unlocks then return end
		safely("exits open", function()
			local open = 0
			for _, id in ipairs(objects.exits()) do if objects.door(id).ReadyToUse then open = open + 1 end end
			if open > 0 then speak(open == 1 and "Exit open" or open .. " exits open", true) end
		end)
	end)
end

local popups = setmetatable({}, { __mode = "k" })

-- The game waits inside its pop-up functions, so each call is known by the coroutine it runs in.
function M.popup(info, base, ...)
	local running = coroutine.running()
	local outer = popups[running]
	popups[running] = info
	local result = base(...)
	popups[running] = outer
	return result
end

local said = {}
local function sayOnce(text)
	local now = _worldTimeUnmodified
	if said[text] and now >= said[text] and now - said[text] < 3 then return end
	said[text] = now
	speak(text, true)
end

-- The first text box made during a pop-up is its text. It is read as drawn, with names and numbers filled in.
function M.textBox(args)
	local running = coroutine.running()
	local info = popups[running]
	if not info then return end
	popups[running] = nil
	-- Blocks, backstabs and such on enemies would never stop talking.
	if info.quick and ActiveEnemies[info.target] then return end
	thread(function()
		waitUnmodified(0.1)
		safely("pop-up", function()
			screens.nameIcons()
			local text = logic.sentence(rom.tolk.get_lines_from_thing(args.Id))
			if text == "" then return end
			-- NVDA skips a minus sign by default.
			text = text:gsub("^%-%s*(%d)", "minus %1")
			if info.unit then text = text .. " " .. info.unit end
			if info.object then text = logic.join({ objects.name(info.object), text }) end
			sayOnce(text)
		end)
	end)
end

local COUNTER_GAP = 8
local counters = {}
-- An objective whose text changes is read again, at most every few seconds because some change constantly.
function M.counter(name)
	local now, counter = _worldTimeUnmodified, counters[name] or {}
	counters[name] = counter
	-- A room change can end the wait below or restart the clock, so an old one does not count.
	if counter.due and now <= counter.due + 1 and counter.due - now <= COUNTER_GAP then return end
	local delay = 0.3
	if counter.read and now >= counter.read then delay = math.max(delay, counter.read + COUNTER_GAP - now) end
	counter.due = now + delay
	thread(function()
		waitUnmodified(delay)
		counter.due, counter.read = nil, _worldTimeUnmodified
		safely("objective", function()
			local objective = (ScreenState.ActiveObjectives or {})[name]
			if not objective or not objective.ObjectId then return end
			screens.nameIcons()
			local text = logic.sentence(rom.tolk.get_lines_from_thing(objective.ObjectId))
			if text == "" or text == counter.text then return end
			counter.text = text
			sayOnce(text)
		end)
	end)
end

-- Returns a function that adds up amounts by name and speaks them together after a moment, one part for each name.
local function adder(what, describe)
	local totals, order, started = {}, {}, nil
	return function(name, amount)
		local now = _worldTimeUnmodified
		-- A room change can end the wait below before it speaks, so an old one does not count.
		if not started or now < started or now - started > 2 then
			started = now
			thread(function()
				waitUnmodified(0.7)
				safely(what, function()
					local parts = {}
					for _, key in ipairs(order) do
						local total = round(totals[key])
						if total ~= 0 then parts[#parts + 1] = describe(key, total) end
					end
					totals, order, started = {}, {}, nil
					speak(logic.join(parts), true)
				end)
			end)
		end
		if not totals[name] then order[#order + 1], totals[name] = name, 0 end
		totals[name] = totals[name] + amount
	end
end

-- Kills and pots pay out in many small pieces.
M.gain = adder("gain", function(resource, total)
	return (total > 0 and "+" or "minus ") .. math.abs(total) .. " " .. screens.resource(resource)
end)

local addDamage = adder("damage", function(wording, total) return (wording:gsub("#", total)) end)
function M.damage(args, taken)
	if config.DamageNumbers and args.DamageAmount then
		addDamage(taken and "took #" or args.IsCrit and "# critical" or "# damage", args.DamageAmount)
	end
end

function M.banner(args)
	-- The region banner repeats what M.room has just said.
	local room = CurrentRun and CurrentRun.CurrentRoom
	local data = room and roomData(room)
	if data and args and args.Text and (args.Text == data.LocationText or args.Text == data.DreamLocationText) then return end
	if args and args.Text then
		speak(GetDisplayName({ Text = args.Text, LuaKey = args.LuaKey, LuaValue = args.LuaValue }))
	end
end

return M
