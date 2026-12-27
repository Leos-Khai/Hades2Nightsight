-- Pure functions with no game access, so tests/test_mod.py can run them.
local M = {}

local ICONS = {
	Currency = "Gold", Mana = "Magick", Life = "Health", MetaCurrency = "Bones", GiftPoints = "Nectar",
	-- Decoration only.
	Bullet = "", Music = "", Slash = "", RunClearDotsLeft = "", RunClearDotsRight = "",
	ShrinePoint = "Fear", Inventory = "you have",
	ObjectiveSeparator = "", ObjectiveSeparatorDark = "", RightArrow = "",
}

-- "@GUI/Icons/HealthUp_Small.5" and "{!Icons.HealthUp_Small}" both become "Health Up".
local function iconKey(path)
	local name = path:gsub("%.[%d%.]*$", ""):match("([%w_]+)$") or ""
	return (name:gsub("_?Icon$", ""):gsub("_Small$", ""):gsub("Small$", ""))
end

local function iconName(path)
	local name = iconKey(path)
	return " " .. (ICONS[name] or name:gsub("_", " "):gsub("(%l)(%u)", "%1 %2")) .. " "
end

function M.nameIcon(path, label) ICONS[iconKey(path)] = label end

function M.clean(text)
	text = tostring(text or ""):gsub("{!Icons%.([%w_]+)}", iconName):gsub("{[^}]*}", " ")
	text = text:gsub("@([^%s]+)", iconName):gsub("\\n", " "):gsub("%(s%)", "s")
	return (text:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- An internal name as words: "NPC_LavaPit_01" is "Lava pit". Text that already has spaces is left alone.
function M.words(name)
	if name:find("%s") then return M.clean(name) end
	local text = name:gsub("^NPC_", ""):gsub("^%u_", ""):gsub("_.*", ""):gsub("(%D)%d+$", "%1")
	text = text:gsub("(%l)(%u)", function(a, b) return a .. " " .. b:lower() end)
	return text ~= "" and text or name
end

function M.join(parts, count)
	local out = {}
	for i = 1, count or #parts do
		local part = M.clean(parts[i])
		if part ~= "" and part ~= out[#out] then out[#out + 1] = part end
	end
	return table.concat(out, ", ")
end

-- Lines on a script button are wrapped, with nothing to mark where one text ends and the next begins.
-- A capital after a line with no closing punctuation is taken as a new text, so it gets a pause.
function M.sentence(lines)
	local out = ""
	for i = 1, #lines do
		local line = M.clean(lines[i])
		if line ~= "" then
			local pause = out ~= "" and line:find("^%u") and not out:find("%p$")
			out = out .. (out == "" and "" or pause and ", " or " ") .. line
		end
	end
	return out
end

local function key(text) return (text:lower():gsub("[%s%p]+", "")) end

-- Drops empty texts and texts already said inside another, because menus repeat their details in hidden tooltips.
function M.merge(texts)
	local out, keys = {}, {}
	for _, text in ipairs(texts) do
		local new, add = key(text), true
		if new == "" then add = false end
		for i, old in ipairs(keys) do
			if not add then break end
			if old == new or #new >= 4 and old:find(new, 1, true) then add = false
			elseif #old >= 4 and new:sub(1, #old) == old then out[i], keys[i], add = text, new, false end
		end
		if add then out[#out + 1], keys[#keys + 1] = text, new end
	end
	return out
end

-- The texts of now that were not in before.
function M.added(before, now)
	local known, out = {}, {}
	for _, text in ipairs(before) do known[text] = true end
	for _, text in ipairs(now) do if not known[text] then out[#out + 1] = text end end
	return out
end

-- The percentage left when a health bar has dropped into a lower tenth since the last call, otherwise nil.
function M.dropped(heard, bar, fraction)
	local tenth, before = math.ceil(fraction * 10), heard[bar]
	heard[bar] = tenth
	if before and tenth < before and tenth > 0 then return math.ceil(fraction * 100) end
end

local FOCUS_FRAMES, VALUE_FRAMES = 3, 8

-- Called once per frame. Returns "focus" or "value" when something should be spoken, and whether the screen is new.
-- Waits a few frames because descriptions change one frame late and sliders sweep through values.
function M.step(s, screen, component, value)
	if screen ~= s.screen or component ~= s.component then
		s.newScreen = s.newScreen or screen ~= s.screen
		s.screen, s.component, s.value = screen, component, value
		s.pending, s.wait = "focus", FOCUS_FRAMES
		return
	end
	if value ~= s.value then
		s.value = value
		if s.pending ~= "focus" then s.pending, s.wait = "value", VALUE_FRAMES end
		return
	end
	if not s.pending then return end
	s.wait = s.wait - 1
	if s.wait > 0 then return end
	local event, newScreen = s.pending, s.newScreen
	s.pending, s.newScreen = nil, nil
	return event, newScreen
end

local DIRECTIONS = { "right", "up right", "up", "up left", "left", "down left", "down", "down right" }

-- Game angles: 0 is right, 90 is up, counting anticlockwise.
function M.direction(angle)
	return DIRECTIONS[math.floor(((angle % 360) + 22.5) / 45) % 8 + 1]
end

function M.pitch(angle)
	local up = math.sin(math.rad(angle))
	return up > 0.3 and "High" or up < -0.3 and "Low" or "Normal"
end

function M.interval(distance, range)
	return 0.25 + math.min(distance / range, 1) * 0.75
end

local BODY = 40 -- about half the player's width

-- Seconds until something at this speed, gaining or losing pace, has gone this far. Nothing if it never does.
local function travel(distance, speed, acceleration)
	if not acceleration then return distance / speed end
	local root = speed * speed + 2 * acceleration * distance
	return root >= 0 and (math.sqrt(root) - speed) / acceleration or nil
end

-- What to do about a blast from zones.lua, for a player at dx, dy from its centre, and in how many seconds it hits.
-- "away" is out of it, "close" is in towards the middle, "dash" is through it. Nothing when it will miss.
function M.threat(zone, dx, dy, fuse, age)
	local distance = math.sqrt((dx / zone.x) ^ 2 + (dy / zone.y) ^ 2)
	if distance > zone.radius + BODY then return end
	if zone.speed then
		local start = zone.start or 0
		local way = zone.inward and start - distance or distance - start
		local time = way >= 0 and travel(way, zone.speed, zone.acceleration)
		if time and fuse + time >= age then return "dash", fuse + time - age end
		return
	end
	local inner = zone.inner
	if inner and distance < inner - BODY then return end
	return inner and distance - inner < zone.radius - distance and "close" or "away", math.max(fuse - age, 0)
end

-- The entry whose key is the longest one that name starts with.
function M.longest(entries, name)
	for length = #name, 1, -1 do
		local found = entries[name:sub(1, length)]
		if found then return found end
	end
end

function M.parseKinds(raw)
	local kinds = {}
	for kind, names in pairs(raw) do
		for name in names:gmatch("%S+") do kinds[name] = kind end
	end
	return kinds
end

return M
