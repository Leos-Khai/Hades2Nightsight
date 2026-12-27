-- Reads the menus drawn by the game engine (title screen, settings, key bindings, dialogs).
-- The loader only reports focus on plain buttons, so sliders, number boxes and dropdowns stay
-- silent. This looks at the focused component of the top screen every frame instead.
local mem = rom.memory

-- Each pattern contains the offset used below. If one is missing the game has been updated and
-- reading memory could crash it, so nothing is hooked.
local UPDATE = "48 89 5C 24 10 57 48 83 EC 30 0F 29 74 24 20 48 8B F9 0F 28 F1 E8 ? ? ? ? 48 8B 87 D0 00 00 00 33 DB 48 2B 87 C8 00 00 00 48 C1 F8 03 48 85 C0 74 ? 48 89 74 24 40"
-- Where the loading screen, the in-game UI and the startup screen call it.
local CALLS = {
	{ "44 0F 29 40 B8 44 0F 28 C1 E8 ? ? ? ? 48 8B 96 08 03 00 00", 9 },
	{ "4C 8B 45 8F 41 0F 28 C8 48 8B CE E8 ? ? ? ? 48 8B 05 ? ? ? ? 80 78 01 00 74 0A", 11 },
	{ "48 8B F9 E8 ? ? ? ? 83 BF AC 02 00 00 05 0F 84", 3 },
}
local PATTERNS = {
	"48 8B 99 B0 01 00 00 48 85 DB",
	"48 89 4F 48 88 4F 20",
	"FF 50 50 83 E0 07 3C 07 75 ? 48 8B 43 48",
	"48 89 83 88 01 00 00 48 85 DB",
	"48 89 87 80 05 00 00 C7 87 9C 05 00 00 01 00 00 00",
	"48 89 81 90 05 00 00 48 89 81 A0 05 00 00",
	"48 8B BB 98 05 00 00 48 85 FF 74 ? 48 8B 07 33 D2 48 8B CF FF 90 88 01 00 00 48 8B CF FF 15 ? ? ? ? 48 8D 8B 58 05 00 00",
	"48 8B 8F A8 05 00 00 48 8B D3 48 8B 01 FF 90 A8 00 00 00",
	"48 8B BB B0 05 00 00 48 85 FF",
	"48 8B 8F 78 05 00 00 48 8B D3",
	"48 8B BB 80 05 00 00 48 85 FF",
	"48 8B 87 10 06 00 00 48 2B 87 08 06 00 00 48 C1 F8 06 48 83 F8 02",
	"48 89 8F 60 04 00 00 48 8B CF",
	"48 89 87 58 03 00 00 48 89 87 60 03 00 00",
	"48 89 87 38 03 00 00 48 89 87 40 03 00 00",
	"48 8B 8B D0 05 00 00 48 8B 53 10 48 8B 01 FF 90 80 01 00 00 48 8B 8B D0 05 00 00 48 8D 54 24 20",
	"49 89 9E 10 03 00 00 4D 8D 7E 50",
	"41 89 69 44 41 89 69 3C 48 8B 9F C0 00 00 00",
	"48 8B 83 58 03 00 00 C7 40 44 00 00 80 3F",
	"48 8B 8F B0 02 00 00 48 8B D3",
	"48 89 83 B0 02 00 00 4C 8B 00 49 8B D6",
	"48 89 B3 B8 02 00 00 C6 43 24 01",
	"48 8B 8E E0 02 00 00 E8 ? ? ? ? E9 ? ? ? ?",
	"48 8B 8E C8 02 00 00 E8 ? ? ? ? E9 ? ? ? ?",
	"4C 8B F2 4C 8B F9 48 81 C2 A0 04 00 00",
	"48 8B 81 18 03 00 00 48 85 C0 74 ? C6 80 00 04 00 00 00 48 8B 80 48 04 00 00",
	"48 8B 89 68 03 00 00 41 8B F8 48 8B EA 48 85 C9",
	"49 8B 8E 70 03 00 00 49 3B 8E 68 03 00 00 75 ? 48 8B 83 A8 00 00 00 48 2B 83 A0 00 00 00 48 83 F8 04 73 ? 83 BB D8 00 00 00 FF 74 ? 49 3B 8E 78 03 00 00 75 ? 80 7B 0A 00",
	"48 8B 8F C0 05 00 00 48 8B 81 A8 00 00 00 48 2B 81 A0 00 00 00 48 A9 FC FF FF FF",
	"0F 84 ? ? ? ? 8B 81 D0 00 00 00 83 C0 D4 83 F8 11 0F 87",
}

local BUTTON, SLIDER, NUMBOX, DROPDOWN, TEXTBOX = 0x20, 0x40, 0x200, 0x400, 0x81
local IN_GAME_UI, GAMEPLAY, SETTINGS, KEY_MAPPING = 0x7, 0x101, 0x80040B, 0xC0B

local FIELDS = {
	[BUTTON] = { label = 0x580 },
	[SLIDER] = { label = 0x590, value = 0x598, role = "slider" },
	[NUMBOX] = { label = 0x5A8, value = 0x5B0 },
	[DROPDOWN] = { label = 0x578, value = 0x580 },
}
-- Text shown once when the screen opens.
local BODY = {
	[0x40003] = { 0x2B0 },
	[0x83] = { 0x2B0, 0x2B8 },
	[0x100003] = { 0x2E0 },
	[0x2B] = { 0x2E0 },
	[0x8000B] = { 0x2C8 },
}
-- Text that follows the focused item.
local DESCRIPTION = { [SETTINGS] = 0x460, [KEY_MAPPING] = 0x358, [0x40000B] = 0x310, [0x10003] = 0x330 }

-- These two fade the description out when nothing needs one, but leave the last text in it.
local FADES_DESCRIPTION = { [SETTINGS] = true, [KEY_MAPPING] = true }

-- Screen readers often skip bare punctuation. "--" and "?" are the game's own markers.
local KEY_NAMES = {
	["--"] = "not bound", ["?"] = "press a key or button", [""] = "unnamed key",
	["["] = "left bracket", ["]"] = "right bracket", [";"] = "semicolon", ["'"] = "apostrophe", [","] = "comma",
	["."] = "period", ["/"] = "slash", ["\\"] = "backslash", ["-"] = "minus", ["="] = "equals", ["`"] = "grave",
}

-- The game shows these as pictures and leaves the text empty. Both controller families are named, because X differs.
local PAD_NAMES = {
	[0x2C] = "menu or options", [0x2D] = "view or create", [0x2E] = "d-pad left", [0x2F] = "d-pad right",
	[0x30] = "d-pad up", [0x31] = "d-pad down", [0x32] = "A or cross", [0x33] = "B or circle", [0x34] = "X or square",
	[0x35] = "Y or triangle", [0x36] = "left bumper", [0x37] = "right bumper", [0x38] = "left trigger",
	[0x39] = "right trigger", [0x3A] = "left stick press", [0x3B] = "right stick press", [0x3D] = "touchpad",
}
local MOUSE_NAMES = {
	[0] = "left mouse button", [1] = "right mouse button", [2] = "middle mouse button", [4] = "mouse wheel up",
	[5] = "mouse wheel down", [6] = "mouse button 4", [7] = "mouse button 5",
}
local PICTURED_KEYS = {
	[0] = "escape", [32] = "space", [97] = "left arrow", [98] = "right arrow", [99] = "up arrow", [100] = "down arrow",
	[101] = "insert", [102] = "home", [103] = "delete", [104] = "end", [105] = "page up", [106] = "page down",
	[125] = "backspace", [126] = "tab", [127] = "enter", [128] = "caps lock", [129] = "shift", [130] = "control",
	[132] = "alt", [133] = "alt", [136] = "control", [137] = "shift",
}

-- GetType() is compiled as "mov eax, <type>" (B8 xx xx xx xx).
local function typeOf(object, slot)
	local method = object:deref():add(slot * 8):deref()
	return method:get_byte() == 0xB8 and method:add(1):get_dword() or 0
end
local function screenType(screen) return typeOf(screen, 10) end
local function componentType(component) return typeOf(component, 43) end

local function engineString(at)
	if at:add(0x17):get_byte() < 0x80 then return at:get_string() end
	return at:deref():get_string()
end

local function textAt(owner, offset)
	local box = owner:add(offset):deref()
	if box:is_null() or componentType(box) ~= TEXTBOX then return "" end
	local first = box:add(0x608):deref()
	local count = (box:add(0x610):get_qword() - first:get_address()) / 0x40
	local lines = {}
	for i = 0, count - 1 do
		lines[#lines + 1] = engineString(first:add(i * 0x40 + 0x18))
	end
	return table.concat(lines, " ")
end

local function eachPointer(owner, offset, visit)
	local first = owner:add(offset):deref()
	local count = (owner:add(offset + 8):get_qword() - first:get_address()) / 8
	for i = count - 1, 0, -1 do
		local found = visit(first:add(i * 8):deref())
		if found then return found end
	end
end

-- Controls, Language and Credits are screens of their own on top of Settings. They stay there after going back to
-- the category list, so Settings says which of the two is in use.
local function topScreen(manager)
	local top
	return eachPointer(manager, 0x48, function(candidate)
		local kind = screenType(candidate)
		if kind == IN_GAME_UI or kind == GAMEPLAY then return end
		top = top or candidate
		if kind == SETTINGS and candidate:add(0x400):get_byte() ~= 0
			and candidate:add(0x368):deref():get_address() == top:get_address() then return candidate end
	end) or top
end

local function configOption(name)
	local ok, value = pcall(function() return rom.game.GetConfigOptionValue({ Name = name }) end)
	if ok then return value end
end

local function picturedBinding(screen, component)
	local control = component:add(0x5C0):deref()
	if screen:add(0x370):deref():get_address() == screen:add(0x378):deref():get_address() then
		if control:add(0xA):get_byte() == 0 then return KEY_NAMES["--"] end
		return PAD_NAMES[control:add(0xD0):get_dword()]
	end
	local keys = control:add(0xA0):deref()
	local hasKey = control:add(0xA8):get_qword() > keys:get_address()
	local mouse = MOUSE_NAMES[control:add(0xD8):get_dword()]
	if mouse and (not hasKey or configOption("UseMouse")) then return mouse end
	return hasKey and PICTURED_KEYS[keys:get_dword()]
end

local function valueOf(screen, screenKind, component, kind)
	local fields = FIELDS[kind]
	if not fields then return "" end
	if fields.value then
		local text = textAt(component, fields.value)
		if text == "" and kind == SLIDER then
			text = math.floor(component:add(0x5A4):get_float() * 100 + 0.5) .. " percent"
		end
		return text
	end
	if screenKind == SETTINGS then
		local option = engineString(component:add(0x4A0))
		if option ~= "" then
			local on = configOption(option)
			if type(on) == "boolean" then return on and "on" or "off" end
		end
	elseif screenKind == KEY_MAPPING then
		local address = component:get_address()
		local isBinding = eachPointer(screen, 0x338, function(b) return b:get_address() == address end)
		if isBinding then
			local key = logic.clean(textAt(component, 0x5D0))
			return key == "" and picturedBinding(screen, component) or KEY_NAMES[key] or key
		end
	end
	return ""
end

local function descriptionOf(screen, screenKind)
	local offset = DESCRIPTION[screenKind]
	if not offset then return "" end
	local box = screen:add(offset):deref()
	if FADES_DESCRIPTION[screenKind] and not box:is_null() and box:add(0x44):get_float() == 0 then return "" end
	return textAt(screen, offset)
end

local state, lastUpdate = {}, 0

local function onUpdate(_, screen)
	-- Nothing runs here once every menu is closed, so a gap means this one was just opened.
	local now = os.clock()
	if now - lastUpdate > 0.25 then state = {} end
	lastUpdate = now

	local top = topScreen(screen:add(0x48):deref())
	if not top or top:get_address() ~= screen:get_address() then return end

	local screenKind = screenType(screen)
	local component = screen:add(0x1B0):deref()
	local kind, value = 0, ""
	if not component:is_null() then
		kind = componentType(component)
		value = valueOf(screen, screenKind, component, kind)
	end

	local event, newScreen = logic.step(state, screen:get_address(), component:get_address(), value)
	if event == "value" then
		speak(value)
	elseif event == "focus" then
		local parts = { "", "", "", "", "", "" }
		if newScreen then
			parts[1] = textAt(screen, 0x188)
			for _, offset in ipairs(BODY[screenKind] or {}) do
				if parts[2] == "" then parts[2] = textAt(screen, offset) end
			end
		end
		local fields = FIELDS[kind]
		if fields then
			parts[3], parts[4], parts[5] = textAt(component, fields.label), fields.role or "", value
		end
		parts[6] = descriptionOf(screen, screenKind)
		speak(logic.join(parts, #parts))
	end
end

local update = mem.scan_pattern(UPDATE)
local supported = not update:is_null()
for _, pattern in ipairs(PATTERNS) do
	if mem.scan_pattern(pattern):is_null() then
		supported = false
		rom.log.warning("Nightsight: menu pattern not found: " .. pattern)
	end
end

local function relative(from, to)
	return (to:get_address() - from:get_address() - 4) % 2 ^ 32
end

-- While a map loads, a worker thread runs Lua, and while the game starts, one runs other mods'
-- edits to the game's files. If the hook runs Lua at the same time the game crashes. The loading
-- screen, the in-game UI and the startup screen are the only callers active then, so they get
-- their own copy of the start of the function, which joins the original after the hooked bytes.
-- shortcut: a dialog that opens during loading still reaches the hook; needs a loader-side check if seen.
local function keepLoadingUnhooked()
	local calls = {}
	for i, call in ipairs(CALLS) do
		local at = mem.scan_pattern(call[1])
		if at:is_null() then return false end
		calls[i] = at:add(call[2] + 1)
		if calls[i]:get_dword() ~= relative(calls[i], update) then return false end
	end

	-- The unused end of the last page of the game's code.
	local base = mem.get_module_base_address()
	local header = base:add(base:add(0x3C):get_dword())
	local text = header:add(24 + header:add(20):get_word())
	local offset = math.ceil((text:add(8):get_dword() + text:add(12):get_dword()) / 16) * 16
	local copy = base:add(offset)
	if offset % 4096 == 0 or offset % 4096 > 4096 - 32 then return false end
	for i = 0, 28, 4 do
		if copy:add(i):get_dword() ~= 0 then return false end
	end

	for i = 0, 0x15 do copy:add(i):patch_byte(update:add(i):get_byte()):apply() end
	-- The copied call is relative too, so shift it by the distance moved.
	local moved = (update:add(0x16):get_dword() + update:get_address() - copy:get_address()) % 2 ^ 32
	copy:add(0x16):patch_dword(moved):apply()
	copy:add(0x1A):patch_byte(0xE9):apply()
	copy:add(0x1B):patch_dword(relative(copy:add(0x1B), update:add(0x1A))):apply()
	for _, call in ipairs(calls) do call:patch_dword(relative(call, copy)):apply() end
	return true
end

if supported and keepLoadingUnhooked() then
	-- Runs before the original, while the screen is certain to be alive.
	mem.dynamic_hook("Nightsight_MenuScreen_Update", "void", { "void*", "float", "void*" }, update, {
		function(...) safely("menus", onUpdate, ...) end,
	})
else
	speak("Nightsight: the game was updated, so menu reading is off until the mod is updated.")
end
