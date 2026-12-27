"""Run: uv run --no-project --with lupa --with unicorn python tests/test_mod.py  (from the mod folder)

Runs logic.lua, installs menus.lua into a copy of the installed Hades2.exe (every pattern must
match exactly once, and the loading and startup screens must bypass the hook), then reads simulated menus."""
import re, struct, time, uuid
from pathlib import Path
from lupa.lua52 import LuaRuntime
from gen_zones import generate, CONTENT
from unicorn import Uc, UC_ARCH_X86, UC_MODE_64, UC_HOOK_CODE, x86_const as x86

SRC = Path(__file__).parent.parent / "src"
EXE = Path(r"C:\Program Files (x86)\Steam\steamapps\common\Hades II\Ship\Hades2.exe")

lua = LuaRuntime(unpack_returned_tuples=True)
g = lua.globals()
# The game runs Lua 5.2; tools/luac54.exe accepts newer syntax that fails in game.
for f in SRC.glob("*.lua"):
    error = lua.eval("function(s, n) local _, e = load(s, n) return e end")(f.read_text(encoding="utf-8"), "@" + f.name)
    assert not error, error
g.logic = logic = lua.execute((SRC / "logic.lua").read_text())

assert logic.clean("{#Bold}Music  Volume\\n") == "Music Volume"
assert logic.clean("+20 @GUI/Icons/HealthUp_Small.5 for 100 {!Icons.Currency}, point(s)") == "+20 Health Up for 100 Gold , points"
card = lua.table("Common", "Heaven Strike", "Your {#Bold}Attacks deal more", "damage and inflict @GUI/Icons/Curse.", "Attack Damage:", "+20%")
assert logic.sentence(card) == "Common, Heaven Strike, Your Attacks deal more damage and inflict Curse, Attack Damage: +20%", logic.sentence(card)
assert [logic.direction(a) for a in (0, 90, 180, 270, 350, -90, 45)] == ["right", "up", "left", "down", "right", "down", "up right"]
assert [logic.pitch(a) for a in (90, 270, 0)] == ["High", "Low", "Normal"]
assert logic.interval(0, 1200) < logic.interval(600, 1200) < logic.interval(9000, 1200) == 1.0
kinds = logic.parseKinds(lua.execute((SRC / "kinds.lua").read_text()))
assert kinds["MageRanged"] == "shot" and kinds["HecateMeteor"] == "slam" and kinds["GuardMelee"] is None

# Blasts: Hecate's meteor and ring, Chronos's pair of circles that leave only a band between them, his closing ring.
zones_text = (SRC / "zones.lua").read_text(encoding="utf-8")
assert zones_text == generate(), "the game's attacks changed: run python tests/gen_zones.py"
zones = lua.execute(zones_text)
def threat(name, dx, dy=0, age=0): return logic.threat(zones[name], dx, dy, zones[name].fuse or 0, age)
assert threat("HecateMeteor", 0, 0, 0.6) == ("away", 1.0)
assert threat("HecateMeteor", 500) is None and threat("HecateMeteor", 0, 300) is None and threat("HecateMeteor", 0, 200)[0] == "away"
assert threat("HecateTorchRing", 1175 * 0.4)[0] == "dash" and abs(threat("HecateTorchRing", 1175 * 0.4)[1] - 1.0) < 0.01
assert threat("HecateTorchRing", 1175 * 0.4, 0, 1.1) is None
assert threat("ChronosCircle", 100)[0] == "away" and threat("ChronosCircleInverted", 100) is None
assert threat("ChronosCircle", 1.175 * 550) is None and threat("ChronosCircleInverted", 1.175 * 550) is None
assert threat("ChronosCircleInverted", 1000)[0] == "close"
assert abs(threat("ChronosRadialIn", 1175)[1] - 2.5) < 0.01 and threat("ChronosRadialIn", 1175, 0, 3) is None
assert abs(threat("CultistShockwave", 600)[1] - 1.4641) < 0.001

# Every move name belongs to a weapon in the installed game, and the longest key wins.
moves = lua.execute((SRC / "moves.lua").read_text(encoding="utf-8"))
weapons = set(re.findall(r"^\t(\w+)\s*=", "\n".join(f.read_text(encoding="utf-8-sig") for p in ("WeaponData*.lua", "EnemyData*.lua") for f in (CONTENT / "Scripts").glob(p)), re.M))
unused = [k for k in moves if not any(w.startswith(k) for w in weapons)]
assert not unused, unused
assert logic.longest(moves, "HecateRangedTorchesRingPhase_EM") == "Fire rings" and logic.longest(moves, "ChronosRadialIn2") == "Closing rings"
assert logic.longest(moves, "HecateMeleeCombo1") == "" and logic.longest(moves, "HecateTeleport") is None

# --- simulated memory ---
mem = bytearray(0x40000)
top = [0x1000]
def alloc(n):
    p = top[0]; top[0] = (p + n + 15) & ~15; return p
def put(a, fmt, v): struct.pack_into("<" + fmt, mem, a, v)
def get(a, fmt): return struct.unpack_from("<" + fmt, mem, a)[0]
def string(a, s):
    b = s.encode() + b"\0"
    if len(b) <= 23: mem[a:a + len(b)] = b; mem[a + 23] = 23 - len(b) + 1
    else: p = alloc(len(b)); mem[p:p + len(b)] = b; put(a, "Q", p); mem[a + 23] = 0x80
def thing(size, slot, kind):
    o, vt, fn = alloc(size), alloc(slot * 8 + 8), alloc(8)
    put(o, "Q", vt); put(vt + slot * 8, "Q", fn); mem[fn] = 0xB8; put(fn + 1, "I", kind); return o
def vector(at, items):
    p = alloc(8 * len(items) + 8)
    for i, x in enumerate(items): put(p + 8 * i, "Q", x)
    put(at, "Q", p); put(at + 8, "Q", p + 8 * len(items))
def set_text(b, *lines):
    p = alloc(0x40 * len(lines) + 16)
    for i, s in enumerate(lines): string(p + 0x40 * i + 0x18, s)
    put(b + 0x608, "Q", p); put(b + 0x610, "Q", p + 0x40 * len(lines))
def textbox(*lines): b = thing(0x6C0, 43, 0x81); set_text(b, *lines); return b

lua.execute("""
P = {}; P.__index = P
function ptr(a) return setmetatable({ a = a }, P) end
function P:add(n) return ptr(self.a + n) end
function P:sub(n) return ptr(self.a - n) end
function P:is_null() return self.a == 0 end
function P:get_address() return self.a end
function P:deref() assert(self.a > 0, "null read"); return ptr(rd(self.a, "Q")) end
function P:get_byte() return rd(self.a, "B") end
function P:get_dword() return rd(self.a, "I") end
function P:get_word() return rd(self.a, "H") end
function P:patch_byte(v) return { apply = function() wr(self.a, "B", v) end } end
function P:patch_dword(v) return { apply = function() wr(self.a, "I", v) end } end
function P:get_qword() return rd(self.a, "Q") end
function P:get_float() return rd(self.a, "f") end
function P:get_string() return rs(self.a) end
spoken, options, missing = {}, {}, nil
function speak(t) t = logic.clean(t); if t ~= "" then spoken[#spoken + 1] = t end end
function safely(_, f, ...) return f(...) end
rom = { log = { warning = function() end }, game = { GetConfigOptionValue = function(a) return options[a.Name] end },
  memory = { scan_pattern = function(p) return ptr(p == missing and 0 or scan(p)) end,
             get_module_base_address = function() return ptr(0x1000000) end,
             dynamic_hook = function(_, _, _, at, cb) hooked, hookAt = cb[1], at.a end } }
""")
g.rd = lambda a, fmt: get(int(a), fmt)
g.rs = lambda a: mem[int(a):mem.index(0, int(a))].decode()
def screen(kind, title):
    s = thing(0x500, 10, kind); put(s + 0x48, "Q", manager); put(s + 0x188, "Q", textbox(title)); return s
def frames(s, n=12):
    before = len(g.spoken)
    for _ in range(n): g.hooked(None, g.ptr(s), None, None)
    return [g.spoken[i + 1] for i in range(before, len(g.spoken))]

menus = (SRC / "menus.lua").read_text()
simulated, BASE = mem, 0x1000000
def fresh_game():
    """Hades2.exe as Windows maps it, up to the end of its code."""
    global mem
    exe = EXE.read_bytes()
    pe = struct.unpack_from("<I", exe, 0x3C)[0]
    size, start, rawsize, raw = struct.unpack_from("<4I", exe, pe + 24 + struct.unpack_from("<H", exe, pe + 20)[0] + 8)
    end = (start + size + 4095) & ~4095
    mem = bytearray(BASE + end)
    mem[BASE:BASE + 0x1000] = exe[:0x1000]
    mem[BASE + start:BASE + start + min(rawsize, size)] = exe[raw:raw + min(rawsize, size)]
def scan(p):
    rx = b"".join(b"." if x == "?" else re.escape(bytes([int(x, 16)])) for x in p.split())
    found = [m.start() for m in re.finditer(b"(?=" + rx + b")", mem, re.S)]
    assert len(found) == 1, f"pattern no longer unique ({len(found)}): {p}"
    return found[0]
g.scan, g.wr = scan, lambda a, fmt, v: put(int(a), fmt, int(v))

fresh_game()
original = bytes(mem)
lua.execute(menus)
hook = g.hookAt
assert hook, g.spoken[len(g.spoken)]
calls = [i for i in range(BASE, len(mem) - 5) if mem[i] == 0xE8 and mem[i + 1:i + 5] != original[i + 1:i + 5]
         and i + 5 + struct.unpack_from("<i", original, i + 1)[0] == hook]
assert len(calls) == 3, calls

# Every call must do exactly what the original did without executing the hooked first bytes.
def run(image, start):
    uc = Uc(UC_ARCH_X86, UC_MODE_64)
    uc.mem_map(BASE, (len(image) - BASE + 4095) & ~4095); uc.mem_write(BASE, bytes(image[BASE:]))
    uc.mem_map(0x100000, 0x20000)
    uc.reg_write(x86.UC_X86_REG_RSP, 0x110000); uc.reg_write(x86.UC_X86_REG_RCX, 0x118000); uc.reg_write(x86.UC_X86_REG_RBX, 77)
    seen = []
    def step(uc, at, size, _):
        seen.append(at)
        # GameScreen::Update itself is not under test: return from it at once.
        if at == inner:
            sp = uc.reg_read(x86.UC_X86_REG_RSP)
            uc.reg_write(x86.UC_X86_REG_RIP, struct.unpack("<Q", uc.mem_read(sp, 8))[0]); uc.reg_write(x86.UC_X86_REG_RSP, sp + 8)
    uc.hook_add(UC_HOOK_CODE, step)
    uc.emu_start(start, start + 5, count=200)
    assert uc.reg_read(x86.UC_X86_REG_RIP) == start + 5 and uc.reg_read(x86.UC_X86_REG_RBX) == 77
    assert uc.reg_read(x86.UC_X86_REG_RSP) == 0x110000 and inner in seen
    return seen
inner = hook + 0x1A + struct.unpack_from("<i", original, hook + 0x16)[0]
for call in calls:
    assert hook in run(original, call)
    assert not any(hook <= at < hook + 0x1A for at in run(mem, call)), "loading would run the hook"
print("menu hook fits the installed game, and loading bypasses it")
mem = simulated
manager = alloc(0x100)
game_ui = thing(0x500, 10, 0x7); put(game_ui + 0x48, "Q", manager)
settings = screen(0x80040B, "Settings"); desc = textbox("How loud the music", "plays."); put(desc + 0x44, "f", 1.0); put(settings + 0x460, "Q", desc)
vector(manager + 0x48, [settings, game_ui])

slider = thing(0x700, 43, 0x40); value = textbox("50"); put(slider + 0x590, "Q", textbox("Music Volume")); put(slider + 0x598, "Q", value)
toggle = thing(0x700, 43, 0x20); put(toggle + 0x580, "Q", textbox("Subtitles")); string(toggle + 0x4A0, "ShowSubtitlesOptionLongName")
number = thing(0x700, 43, 0x200); put(number + 0x5A8, "Q", textbox("Text Size")); put(number + 0x5B0, "Q", textbox("Large"))
drop = thing(0x700, 43, 0x400); put(drop + 0x578, "Q", textbox("Display")); put(drop + 0x580, "Q", textbox("Fullscreen"))

put(settings + 0x1B0, "Q", slider)
assert frames(settings) == ["Settings, Music Volume, slider, 50, How loud the music plays."]
assert frames(settings) == [] 
set_text(value, "55"); frames(settings, 2); set_text(value, "60")
assert frames(settings) == ["60"]
g.options.ShowSubtitlesOptionLongName = True; set_text(desc, "")
put(settings + 0x1B0, "Q", toggle); assert frames(settings) == ["Subtitles, on"]
g.options.ShowSubtitlesOptionLongName = False; assert frames(settings) == ["off"]
put(settings + 0x1B0, "Q", number); assert frames(settings) == ["Text Size, Large"]
put(settings + 0x1B0, "Q", drop); assert frames(settings) == ["Display, Fullscreen"]

# Back in the category list the old description is faded out but still in memory.
set_text(desc, "God Mode tooltip"); put(desc + 0x44, "f", 0.0)
put(settings + 0x1B0, "Q", toggle); assert frames(settings) == ["Subtitles, off"]
put(settings + 0x1B0, "Q", drop); assert frames(settings) == ["Display, Fullscreen"]

# A dialog on top takes over, and nothing underneath speaks.
dialog = screen(0x83, "Exit Game"); yes = thing(0x700, 43, 0x20); put(yes + 0x580, "Q", textbox("Yes"))
put(dialog + 0x2B0, "Q", yes); put(dialog + 0x2B8, "Q", textbox("Unsaved progress will be lost.")); put(dialog + 0x1B0, "Q", yes)
vector(manager + 0x48, [settings, dialog, game_ui])
assert frames(settings) == [] and frames(dialog) == ["Exit Game, Unsaved progress will be lost., Yes"]

keys = screen(0xC0B, "Controls"); put(keys + 0x358, "Q", textbox("")); bind = thing(0x5D8, 43, 0x20); key = textbox("LT")
put(bind + 0x580, "Q", textbox("Auto-Fire")); put(bind + 0x5D0, "Q", key); vector(keys + 0x338, [bind]); put(keys + 0x1B0, "Q", bind)
vector(manager + 0x48, [settings, keys])
assert frames(keys) == ["Controls, Auto-Fire, LT"]
set_text(key, "?"); assert frames(keys) == ["press a key or button"]
set_text(key, "--"); assert frames(keys) == ["not bound"]

# Bindings shown as a picture have no text, so the name comes from the control itself.
control, pad, mouse = alloc(0xE0), alloc(8), alloc(8)
put(bind + 0x5C0, "Q", control); put(keys + 0x368, "Q", mouse); put(keys + 0x378, "Q", pad); put(keys + 0x370, "Q", pad)
put(control + 0xA, "B", 1); put(control + 0xD0, "I", 0x38); put(control + 0xD8, "i", -1)
set_text(key, ""); assert frames(keys) == ["left trigger"]
put(control + 0xA, "B", 0); assert frames(keys) == ["not bound"]
codes = alloc(8); put(codes, "I", 129); put(control + 0xA0, "Q", codes); put(control + 0xA8, "Q", codes + 4)
put(keys + 0x370, "Q", mouse); assert frames(keys) == ["shift"]
put(control + 0xD8, "i", 1); assert frames(keys) == []
g.options.UseMouse = True; assert frames(keys) == ["right mouse button"]

# Going back to the categories leaves the controls on top, but Settings is the one in use.
put(settings + 0x368, "Q", keys); put(settings + 0x400, "B", 1)
assert frames(keys) == [] and frames(settings) == ["Settings, Display, Fullscreen"]
put(settings + 0x1B0, "Q", number); assert frames(settings) == ["Text Size, Large"]
put(settings + 0x400, "B", 0); assert frames(settings) == [] and frames(keys) == ["Controls, Auto-Fire, right mouse button"]
put(settings + 0x1B0, "Q", drop)

# Closing every menu and reopening the same one speaks again.
vector(manager + 0x48, [game_ui]); time.sleep(0.3)
vector(manager + 0x48, [settings, game_ui]); assert frames(settings) == ["Settings, Display, Fullscreen"]

g.missing, g.hooked = re.search(r'PATTERNS = {\s*"([^"]+)"', menus)[1], None
fresh_game()
lua.execute(menus)
assert g.hooked is None and "menu reading is off" in g.spoken[len(g.spoken)]

# A chosen fountain stops sounding once it is used, although it stays in the room.
lua.execute("""
objects = { rewards = function() return { 7 } end, enemies = function() return {} end, exits = function() return {} end,
  enemiesAndCocoons = function() return {} end, cocoon = function() end, cocoons = function() return {} end,
  others = function() return { 9 } end, eggs = function() return {} end, traps = function() return {} end, describe = tostring }
CurrentRun, SessionMapState, ActiveScreens, useable = { Hero = {} }, {}, {}, true
function IsInputAllowed() return true end
function IsEmpty(t) return next(t) == nil end
function IdExists() return true end
function IsUseable() return useable end
""")
review = lua.execute((SRC / "review.lua").read_text())
review.switch(-1); review.switch(-1); review.move(0)
assert review.current() == 9
g.useable = False
assert review.current() is None

# Teleporting takes the first free spot, starting on the player's side, and is off during a fight.
lua.execute('''
useable, fighting, spoken, moves, _worldTimeUnmodified = true, false, {}, {}, 5
CurrentRun.Hero.ObjectId = 1
function IsCombatEncounterActive() return fighting end
function GetAngleBetween() return 0 end
function SpawnObstacle() return "point" end
function Destroy() end
function AngleTowardTarget() end
function CalcOffset(a, d) return { X = math.cos(a) * d, Y = -math.sin(a) * d } end
function Teleport(a) moves[a.Id] = a end
function IsLocationBlocked() return moves.point.OffsetX > 100 end -- a wall straight ahead
''')
review.move(0); review.againOrGo()
assert g.moves[1] is None
review.againOrGo()
assert g.moves[1].DestinationId == "point" and 80 < g.moves.point.OffsetX < 90 and g.spoken[len(g.spoken)] == "Teleported"
g.moves[1], g.fighting = None, True
review.go(); assert g.moves[1] is None and g.spoken[len(g.spoken)] == "Not during a fight"
g.fighting = False
lua.execute("function IsLocationBlocked() return true end")
review.go(); assert g.moves[1] is None and g.spoken[len(g.spoken)] == "No room there"

# The teleport menu opens only from the boon screen, or from the boons button where fighting is off.
lua.execute('''
game, Color, ScreenCenterX, SessionState = _G, {}, 960, {}
function IsLocationBlocked() return false end
objects.exits = function() return { 20, 21 } end
objects.door = function(id) return id >= 20 end
made, opened, closed = 0, nil, nil
function CreateScreenComponent(c) made = made + 1 c.Id = "c" .. made return c end
function OnScreenOpened(s) opened = s ActiveScreens[s.Name] = s end
function OnScreenCloseFinished(s) closed = s.Name ActiveScreens[s.Name] = nil end
function TraitTrayScreenClose() ActiveScreens.TraitTrayScreen = nil end
function GetAllIds() return {} end
local function nothing() end
OnScreenCloseStarted, CloseScreen, ShowCombatUI, HideCombatUI, SetGamepadNavigation = nothing, nothing, nothing, nothing, nothing
labels = {}
function CreateTextBox(a) labels[a.Id] = a.Text end
SetScale, SetColor, AttachLua, wait, TeleportCursor, HandleScreenInput = nothing, nothing, nothing, nothing, nothing, nothing
''')
labels = g.labels
g.review = review
g.health = lua.table_from({"rows": lua.eval('function() return { "Health 50 of 100", "300 Gold" } end')})
g["list"] = lua.execute((SRC / "list.lua").read_text())
g.settings = lua.execute((SRC / "settings.lua").read_text())
teleport = lua.execute((SRC / "teleport.lua").read_text())
teleport.objects(); teleport.exits(); teleport.everything(); assert g.opened is None
lua.execute("ActiveScreens.TraitTrayScreen = { KeepOpen = true } fighting = true")
teleport.exits(); assert g.opened is None and g.ActiveScreens.TraitTrayScreen
g.fighting = False
teleport.exits(); assert [labels[g.opened.Components["Item%d" % i].Id] for i in (1, 2)] == ["20", "21"]
g.NightsightPress(g.opened, g.opened.Components.Item2)
assert g.closed == "NightsightTeleport" and review.target is None and g.moves[1] and g.spoken[len(g.spoken)] == "Teleported"
lua.execute("function TeleportCursor(a) cursor = a.DestinationId end")
g.SessionMapState.WeaponsDisabled = True
teleport.everything(); items = g.opened.Components
assert [labels[items["Item%d" % i].Id] for i in range(1, 8)] == ["Nightsight settings", "Health 50 of 100", "300 Gold", "7", "20", "21", "9"]
assert items.Item2.OnPressedFunctionName is None and g.cursor == items.Item4.Id

# Settings: the row at the top opens them, a press changes and rereads one, and numbers go round.
lua.execute("""
config = { EnemySonar = true, SonarRange = 2000, SonarEnemies = 7, TrapDamage = true, QuietInFights = true }
function ModifyTextBox(a) labels[a.Id] = a.Text end
function thread(f, ...) f(...) end
""")
g.NightsightPress(g.opened, items.Item1)
assert g.closed == "NightsightTeleport" and g.opened.Name == "NightsightSettings"
rows = {labels[c.Id].split(",")[0]: c for k, c in g.opened.Components.items() if k.startswith("Item")}
def press(label): g.NightsightPress(g.opened, rows[label]); return labels[rows[label].Id]
assert labels[rows["Boss health"].Id] == "Boss health, off"
assert press("Enemy sonar") == "Enemy sonar, off" and g.config.EnemySonar is False and press("Enemy sonar") == "Enemy sonar, on"
assert press("How far the sonar reaches") == "How far the sonar reaches, 6 steps" and press("How far the sonar reaches") == "How far the sonar reaches, 9 steps"
assert press("How many enemies sound at once") == "How many enemies sound at once, 1"
names = set(re.findall(r'\{ "(\w+)", "', (SRC / "settings.lua").read_text()))
assert len(names) == 14 and names <= set(re.findall(r"^\t(\w+) = ", (SRC / "config.lua").read_text(), re.M)), names
g.opened = None; g.settings.key(g.settings.open); assert g.opened is None
lua.execute("ActiveScreens, fighting = {}, true"); g.settings.key(g.settings.open); assert g.opened is None and g.spoken[len(g.spoken)] == "Not during a fight"
g.fighting = False; g.settings.key(g.settings.open); assert g.opened.Name == "NightsightSettings"

# Rooms share id numbers, so the chosen target is dropped on a room change instead of sounding in the next room.
lua.execute('''
ActiveScreens, _PLUGIN = {}, {}
_worldTimeUnmodified, import = 5, function() return {} end
danger, bosses, objects.forgetMarkers = { start = function() end }, { start = function() end }, function() end
rom.audio, rom.path = { load_bank = function() end }, { combine = function() end }
function HasThread() return true end
''')
review.move(0); assert review.current()
combat = lua.execute((SRC / "combat.lua").read_text())
combat.start(); assert review.current() is None

# A chosen object is quiet during a fight, a chosen enemy is not.
lua.execute('''
config.EnemySonar, fighting, ActiveEnemies, sounds = false, true, {}, 0
function PlaySound() sounds = sounds + 1 end
function GetDistance() return 100 end
''')
review.move(0); combat.tick(); assert g.sounds == 0
g.ActiveEnemies[review.current()] = True; g._worldTimeUnmodified = 10; combat.tick(); assert g.sounds == 1
lua.execute("ActiveEnemies, fighting, _worldTimeUnmodified = {}, false, 15"); combat.tick(); assert g.sounds == 2

# Cocoons are listed after the enemies, ping only while no enemy is near, and a chosen one sounds during the fight.
lua.execute('''
stub, at, foes, pinged = objects, { [30] = 300, [31] = 100, [32] = 200, [40] = 900 }, { 40 }, {}
MapState = { ActiveObstacles = { [30] = { Name = "ArachneCocoon", HealthTicks = 1 }, [31] = { Name = "ArachneCocoonLarge_G", HealthTicks = 3 },
  [32] = { Name = "Barrel" } } }
ActiveEnemies = { [40] = { Health = 5 } }
function HasDisplayName(a) return a.Text == "ZeusUpgrade" or a.Text == "Burn" end
function GetDisplayName(a) return a.Text == "Burn" and "Scorch" or a.Text == "ZeusUpgrade" and "Boon of Zeus" or a.Text end
function IsInvulnerable(a) return a.Id == 52 end
LootData, ConsumableData, EffectData = {}, { LobAmmoPack = {} }, { BurnEffect = { DisplaySuffix = "Burn" }, Other = {} }
function GetIdsByType(a) return a.Name == "PoisonCure" and { 61, 62 } or { 60 } end
function GetClosestIds() return foes end
function GetDistance(a) return at[a.DestinationId] end
function GetName(a) return NAMES and NAMES[a.Id] or (MapState.ActiveObstacles[a.Id] or {}).Name end
function PlaySound(a) pinged[#pinged + 1] = a.Id return a.Id end
stopped = {}
function StopSound(a) stopped[#stopped + 1] = a.Id end
function pings(time)
  pinged, stopped, _worldTimeUnmodified = {}, {}, time
  combat.tick()
  return table.concat(pinged, " ")
end
''')
g.combat = combat
g.objects = lua.execute((SRC / "objects.lua").read_text())
assert list(g.objects.enemiesAndCocoons().values()) == [40, 31, 30]
assert g.objects.describe(31).startswith("Cocoon, 3 hits to break") and g.objects.describe(30).startswith("Cocoon, 1 hit to break"), g.objects.describe(31)
g.config.EnemySonar, g.config.SonarEnemies, g.fighting, review.target = True, 3, True, None
assert g.pings(100) == "40"
g.foes = lua.table()
assert g.pings(200) == "31 30"
review.target, review.isPresent, g.config.EnemySonar = 30, lua.eval("function() return true end"), False
assert g.pings(300) == "30"
lua.execute("MapState.ActiveObstacles[30] = nil"); assert g.pings(400) == ""

# Pylons count as enemies, but not ones that cannot be hurt. Cages, shells, doors, eggs, traps and conditions say what they are.
lua.execute('''
at = { [40] = 900, [50] = 100, [51] = 200, [52] = 300, [53] = 400, [54] = 500, [60] = 150, [61] = 120, [62] = 250, [70] = 600, [71] = 700 }
NAMES = { [40] = "Guard_01", [50] = "SoulPylon", [51] = "FireBarrel", [52] = "BeamTrap", [53] = "RespawnEgg", [60] = "LobAmmoPack",
  [70] = "FieldsRewardCage", [71] = "ZeusUpgrade" }
foes = { 40 }
ActiveEnemies = { [40] = { Name = "Guard", Health = 5, MaxHealth = 10, HitShields = 2, ActiveEffects = { BurnEffect = 30, Other = 1 } },
  [50] = { Name = "SoulPylon", Health = 260, MaxHealth = 260 }, [51] = { Name = "FireBarrel", Health = 1 },
  [52] = { Name = "BeamTrap", Health = 9 }, [53] = { Name = "RespawnEgg" } }
MapState = { ActiveObstacles = { [70] = { Name = "FieldsRewardCage", RewardId = 71 } },
  OfferedExitDoors = { [80] = { ReadyToUse = true, HideRewardPreview = true, Room = { RewardPreviewOverride = "ClockworkCountdown3" } } } }
''')
found = g.objects
assert list(found.enemiesAndCocoons().values()) == [50, 40] and list(found.traps().values()) == [51]
assert found.describe(40).startswith("Guard, 2 hit shields, Scorch 30, 50 percent health"), found.describe(40)
assert found.describe(50).startswith("Soul pylon, 100 percent health")
assert list(found.rewards().values()) == [60, 70] and found.name(60) == "Skull shell" and found.name(70) == "Reward cage, Boon of Zeus"
assert found.name(80) == "Exit, Chronos countdown, 3 to go"
logic_words = {"PoisonCure": "Poison cure", "NPC_LavaPit_01": "Lava pit", "Fountain bench": "Fountain bench", "Shrine2": "Shrine"}
assert {k: g.logic.words(k) for k in logic_words} == logic_words
lua.execute('''
config.EnemySonar, config.DangerZones, config.Sounds = true, true, { GetClose = "close", PoisonCure = "cure" }
CurrentRun.Hero.Weapons, ammo = { WeaponLob = true }, 1
function GetCurrentAmmo() return ammo end
''')
assert g.pings(500) == "53 50 40"
g.ammo = 0; assert g.pings(600) == "53 60 50 40"
g.CurrentRun.Hero.CurrentlyPoisoned = True
assert g.pings(700) == "53 61 60 50 40"
assert "61" not in g.pings(700.5).split() and "61" in g.pings(701.4).split()
lua.execute("function IsUseable(a) return a.Id ~= 61 end")
assert g.pings(800) == "53 62 60 50 40" and list(g.stopped.values()) == [61, 61]
lua.execute("CurrentRun.Hero.CurrentlyPoisoned = nil function IsUseable() return useable end")
assert g.pings(900) == "53 60 50 40" and list(g.stopped.values()) == [62]
g.CurrentRun.Hero.Weapons, g.NAMES = None, None
g.config.EnemySonar, g.fighting, review.target, g.objects = True, False, None, g.stub

# The learn sounds menu, from the top of the settings: every sound is there once, and a press plays it.
lua.execute("""
config.Sounds, rom.tolk = CONFIG.Sounds, { silence = function() end }
function PlaySound(a) played = a.Name end
""".replace("CONFIG", "(function() " + (SRC / "config.lua").read_text(encoding="utf-8") + "\nend)()"))
g.combat = combat
g.settings.open(); g.NightsightPress(g.opened, g.opened.Components.Item1)
assert g.closed == "NightsightSettings" and g.opened.Name == "NightsightSounds"
learned = []
for i in range(1, 15): g.NightsightPress(g.opened, g.opened.Components["Item%d" % i]); learned.append(g.played)
assert len(set(learned)) == 14 and set(g.config.Sounds.values()) <= set(learned), learned
assert g.opened.Components.Item15 is None and labels[g.opened.Components.Item6.Id].startswith("Dash now") and learned[5] == g.config.Sounds.Dash

# Every attack sound in the config is an event of the banks that come with the mod.
banks = (SRC / "attack_sounds.bank").read_bytes() + (SRC / "cure_tone.bank").read_bytes()
for sound in g.config.Sounds.values(): assert uuid.UUID(sound).bytes_le in banks, sound

# Danger zones and boss openings, in a game where the player stands at 1000, 1000.
lua.execute('''
heard, spoken, enemy, hero = {}, {}, { ObjectId = 5, Name = "Hecate", IsBoss = true, HasHealthBar = true }, { X = 1000, Y = 1000 }
places, blasts = { [1] = hero, [5] = { X = 1000, Y = 1000 } }, {}
CurrentRun, ActiveEnemies = { Hero = { ObjectId = 1 } }, { [5] = enemy }
_worldTime, _worldTimeUnmodified, fighting, invulnerable = 0, 0, true, false
UnitSetData, ProjectileData = { Traps = { Spikes = {} } }, { ErisBombardment = { ReticleAnimation = "Ring", Fuse = 1.5 } }
rom.log = { info = function() end }
config = { DangerZones = true, Openings = true, BossMoves = true, TrapDamage = true,
  Sounds = { MoveAway = "away", GetClose = "close", Dash = "dash", Opening = "open" } }
function canReview() return true end
function IdExists(a) return places[a.Id] ~= nil end
function GetLocation(a) if a.IsProjectile then return blasts[a.Id] end return places[a.Id] end
function ProjectileExists(a) return blasts[a.Id] ~= nil end
function CalcEnemyWait(_, n, a) return math.max(n or 0, a and a.MinWaitTime or 0) end
function IsInvulnerable() return invulnerable end
function IsUntargetable() return false end
function GetDisplayName(a) return a.Text end
function PlaySound(a) heard[#heard + 1] = a.Name end
objects = { soundAt = function(_, sound, x, y) heard[#heard + 1] = sound .. " " .. math.floor(x + 0.5) .. " " .. math.floor(y + 0.5) end }
function pass(module, seconds)
  for _ = 1, seconds / 0.05 do _worldTime, _worldTimeUnmodified = _worldTime + 0.05, _worldTimeUnmodified + 0.05 module.tick() end
end
''')
g["import"] = lambda name: lua.execute((SRC / name).read_text(encoding="utf-8"))
danger, bosses = (lua.execute((SRC / f).read_text(encoding="utf-8")) for f in ("danger.lua", "bosses.lua"))
def heard():
    out = list(g.heard.values()); g.heard = lua.table(); return out
def blast(name, x, y, attacker=None):
    g.blasts[9] = lua.table(X=x, Y=y)
    danger.created(lua.table_from({"name": name, "ProjectileId": 9, "LocationX": x, "LocationY": y, "TriggeredByTable": attacker or g.enemy, "triggeredById": 5}))
# A meteor pulses from its centre, quicker near the end, and stops when the player leaves it.
blast("HecateMeteor", 1100, 1000); g["pass"](danger, 0.8); early = heard(); g["pass"](danger, 0.8); late = heard()
assert set(early + late) == {"away 100 0"} and len(late) > len(early) >= 2, (early, late)
g["pass"](danger, 1); assert heard() == []
blast("HecateMeteor", 1100, 1000); g.hero.X = 1600; g["pass"](danger, 1); assert heard() == []
g.hero.X = 1000; danger.start()
# A shockwave gives one beep just before it arrives, even though its projectile is gone by then.
blast("HecateTorchRing", 1470, 1000); g.blasts[9] = None; g["pass"](danger, 0.5); assert heard() == []
g["pass"](danger, 0.3); assert heard() == ["dash"]
g["pass"](danger, 2); assert heard() == []
# The player's allies are ignored, and traps too when they cannot hurt.
blast("HecateMeteor", 1000, 1000, lua.table(AlwaysTraitor=True)); g.config.TrapDamage = False
blast("GreekFire", 1000, 1000, lua.table(Name="Spikes")); blast("LavaPuddleLarge", 1000, 1000); g["pass"](danger, 1); assert heard() == []
g.config.TrapDamage = True
# A blast counting down behind a ground marker, then an attack that charges before it exists and is only safe near its centre.
g.places[7] = lua.table(X=1000, Y=1050)
danger.aim(g.enemy, lua.table(ProjectileName="ErisBombardment")); danger.marker(lua.table(Name="Other")); danger.marker(lua.table(Name="Ring", ScaleRadius=300, DestinationId=7))
g["pass"](danger, 1); assert set(heard()) == {"away 0 50"}
danger.start(); g.places[7] = lua.table(X=2000, Y=1000)
danger.windup(g.enemy, lua.table(ProjectileName="ChronosCircleInverted", PreAttackDuration=3, TargetId=7)); g["pass"](danger, 1); assert set(heard()) == {"close 1000 0"}
g.config.DangerZones = False; g["pass"](danger, 1); assert heard() == []
# Bosses: a move is named once per combo, only a long recovery is an opening, and a lasting shield is spoken.
for w in ("HecateMeleeArcRight", "HecateMeleeArcLeft", "HecateTeleport", "HecateMeteorShower"): bosses.move(g.enemy, lua.table(WeaponName=w))
assert list(g.spoken.values()) == ["Swing", "Meteors"], list(g.spoken.values())
bosses.opening(g.enemy, lua.table(PostAttackDuration=0.35)); bosses.opening(lua.table(ObjectId=6), lua.table(PostAttackDuration=3)); assert heard() == []
bosses.opening(g.enemy, lua.table(PostAttackDuration=2.2)); assert heard() == ["open"]
g.spoken = lua.table(); g.invulnerable = True; g["pass"](bosses, 0.5); g.invulnerable = False; g["pass"](bosses, 0.5); assert len(g.spoken) == 0
g.invulnerable = True; g["pass"](bosses, 2); g.invulnerable = False; g["pass"](bosses, 1)
assert list(g.spoken.values()) == ["Hecate can't be hurt", "Hecate can be hurt"], list(g.spoken.values())
lua.execute("game, review, health, danger, bosses, ActiveScreens = nil, nil, nil, nil, nil, {}")

# Script menus: a shop row with its price beside it, a details panel filled by the hover, a purchase, a tab and a prompt.
lua.execute("""
config, spoken, texts, at = { ReadInGame = true }, {}, {}, {}
rom.tolk = { get_lines_from_thing = function(id) return texts[id] or {} end }
rom.mods, rom.inputs = { ["FlatArther-HadesIIAccess"] = true }, {}
modutil = { mod = { Path = { Wrap = function(name, f)
  local base = _G[name]
  _G[name] = function(...) return f(base, ...) end
end } } }
combat = {}
function thread(f) f() end
function waitUnmodified() end
function HasDisplayName(a) return a.Text ~= nil end
function GetDisplayName(a) return a.Text end
function GetLocation(a) return at[a.Id] end
function IdExists(a) return texts[a.Id] ~= nil end
function HeroHasTrait() return false end
function ModifyTextBox(a) if a.Text then texts[a.Id] = { a.Text } end end
CreateTextBox = ModifyTextBox
function SetAlpha() end
function HandleScreenInput() end
function DoAttack() end
function UpdateObjective(name, _, n) texts[ScreenState.ActiveObjectives[name].ObjectId] = { "Pylons Remaining: " .. n } end
StartRoomPresentation, RestoreUnlockRoomExitsPresentation, ExitDoorUnlockedPresentation = DoAttack, DoAttack, DoAttack
function InCombatTextArgs(a) CreateTextBox({ Id = "popup", Text = a.Text }) CreateTextBox({ Id = "total", Text = "not this" }) end
PopOverheadText = InCombatTextArgs
function ShowUseButton(id, target) CreateTextBox({ Id = "popup", Text = target.Text }) end
DisplayInfoToast, QuestAddedPresentation, QuestUpdatedPresentation, QuestCompletedPresentation = DoAttack, DoAttack, DoAttack, DoAttack
ExorcismNextMovePresentation = DoAttack
function IsRarityForcedCommon(name, args) return not (args or {}).IgnoreCurse and (LootData[name] or FieldLootData[name]).GodLoot end
function Damage(victim, args) return args.DamageAmount end
DisplayDamageText, DisplayPlayerDamageText, OnLinePlayedSomething = DoAttack, DoAttack, DoAttack
UnitSetData = { Traps = { SpikeTrap = {} } }
function TrackCapturePointChallengeProgressReal(encounter) return encounter.CapturePointRadius end
TrackChronosPolymorphChallengeProgressReal = TrackCapturePointChallengeProgressReal
function ShallowCopyTable(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
function ExorcismSequence(source, data) for _, move in ipairs(data.MoveSequence) do ExorcismNextMovePresentation(source, nil, nil, move) end return data end
ShowObjective, ResourceGainPresentation, MoneyGainPresentation = DoAttack, DoAttack, DoAttack
DisplayTextLine, DisplayInfoBanner, QuestScreenShowDescription = DoAttack, DoAttack, DoAttack
RunHistorySelectRun, CodexOpenEntry = DoAttack, DoAttack
function CallFunctionName(name, ...) return _G[name](...) end
function OnMouseOver(t) over = t[1] end
function OnMouseOff(t) off = t[1] end
ResourceData = { Ash = { TextIconPath = "Items\\\\Ash_Text" } }
GameState = { Resources = { Ash = 7 }, QuestStatus = {} }
ActiveScreens = {}

shop = { Name = "WeaponShop", ActiveCategoryIndex = 1, Components = {
  PurchaseButton1 = { Id = 1, OnMouseOverFunctionName = "Hover", OnPressedFunctionName = "Buy", Data = {} },
  PurchaseButton2 = { Id = 2, OnMouseOverFunctionName = "Hover", Data = {} },
  PurchaseButtonTitle1 = { Id = 3 }, SellText1 = { Id = 4 }, InfoBoxDescription = { Id = 5, Data = { Alpha = 0 } }, InfoBoxFlavor = { Id = 6 },
  SelectButton = { Id = 7, OnMouseOverFunctionName = "MouseOverContextualAction" }, CategoryTitleText = { Id = 8 },
  CategoryTools = { Id = 9, OnMouseOverFunctionName = "Hover", OnPressedFunctionName = "Tab", Category = "Tools", CategoryIndex = 2 } } }
for _, c in pairs(shop.Components) do c.Screen = shop end
ActiveScreens.WeaponShop = shop
texts = { { "Cuts well." }, { "Another" }, { "Axe" }, { "5@Items\\\\Ash_Text" }, { "old" }, { "old flavor" }, { "Buy" }, { "Weapons" }, {} }
function Hover(b)
  SetAlpha({ Ids = { 5 }, Fraction = 1 })
  ModifyTextBox({ Id = 5, Text = "Splits stone." }) ModifyTextBox({ Id = 6, FadeTarget = 0 }) ModifyTextBox({ Id = 7, Text = "Buy it" })
end
function Buy(s, b) b.Purchased = true end
function Tab(s, b) s.ActiveCategoryIndex = 2 texts[8] = { "Tools" } end
function hover(b) spoken = {} CallFunctionName("Hover", b) over({ TriggeredByTable = b }) end
function press(b) spoken = {} CallFunctionName(b.OnPressedFunctionName, shop, b) end
""")
g.screens = lua.execute((SRC / "screens.lua").read_text(encoding="utf-8"))
lua.execute((SRC / "ready.lua").read_text(encoding="utf-8"))
said = lambda: list(g.spoken.values())
row, tab = g.shop.Components.PurchaseButton1, g.shop.Components.CategoryTools
g.HandleScreenInput(g.shop); assert said() == ["Weapons and tools, Weapons"], said()
g.hover(row); assert said() == ["Axe, Cuts well., Splits stone., 5 Ash"], said()
g.press(row); assert said() == ["Purchased"], said()
g.press(row); assert said() == [], said()
lua.execute("function Hover() end")
g.hover(tab); assert said() == ["Tools"], said()
g.press(tab); assert said() == ["Tools, Selected"], said()
lua.execute("""
spoken, texts = {}, { { "Not enough Grasp" }, { "Unequip a card first." }, { "Close" }, { "hidden" } }
ActiveScreens.GraspLimitLayout = { Name = "GraspLimitLayout", Components = { TitleText = { Id = 1 }, DescriptionText = { Id = 2 },
  CloseButton = { Id = 3, OnPressedFunctionName = "X", ControlHotkeys = {} }, Note = { Id = 4, Data = { Alpha = 0 } } } }
HandleScreenInput(ActiveScreens.GraspLimitLayout)
""")
assert said() == ["Not enough Grasp, Unequip a card first., Close"], said()

# A testament says its weapon, boss and Fear.
lua.execute('''
spoken, texts[1], texts[2] = {}, { "Oath" }, { "4 Fear" }
ActiveScreens = { Shrine = { Name = "Shrine", Components = { TitleText = { Id = 1 },
  BountyAvailable1ShrinePoints = { Id = 2, WeaponName = "Staff", BountyData = { Encounters = { "BossInfestedCerberus01" } } } } } }
HandleScreenInput(ActiveScreens.Shrine)
''')
assert said() == ["Oath, Staff, InfestedCerberus, 4 Fear"], said()

# Entering a room names it once, although the region banner follows, and exits are announced together.
g.ingame = lua.execute((SRC / "ingame.lua").read_text(encoding="utf-8"))
lua.execute("""
spoken = {}
function speak(t) t = logic.clean(t) if t ~= "" then spoken[#spoken + 1] = t end end
names = { BiomeF = "Erebus", Location_BiomeF = "EREBUS", Location_Home = "The CROSSROADS" }
function HasDisplayName(a) return names[a.Text] ~= nil end
function GetDisplayName(a) return names[a.Text] or a.Text end
RoomData = { F_Shop01 = { LocationText = "Location_BiomeF" } }
CurrentRun = { RunDepthCache = 5, CurrentRoom = { Name = "F_Shop01", RoomSetName = "F" } }
StartRoomPresentation(CurrentRun, CurrentRun.CurrentRoom)
DisplayInfoBanner(nil, { Text = "Location_BiomeF" })
doors = { [1] = { ReadyToUse = true }, [2] = { ReadyToUse = true }, [3] = {} }
objects = { exits = function() return { 1, 2, 3 } end, door = function(id) return doors[id] end }
waiting = {}
function thread(f) waiting[#waiting + 1] = f end
ExitDoorUnlockedPresentation() ExitDoorUnlockedPresentation()
for _, f in ipairs(waiting) do f() end
CurrentHubRoom = { Name = "Hub_Main", RoomSetName = "Hub", SaveProfileLocationText = "Location_Home" }
StartRoomPresentation(CurrentRun, CurrentHubRoom)
""")
assert said() == ["Erebus, shop, location 5", "2 exits open", "The CROSSROADS"], said()

# Pop-ups are read as drawn, quick ones on enemies are not, and pickups that come together are added up.
lua.execute("""
spoken, waiting = {}, {}
_worldTimeUnmodified, Color, ActiveEnemies = 10, { RoyalBlue = {} }, { [50] = {} }
function thread(f) waiting[#waiting + 1] = f end
function run() local now = waiting waiting = {} for _, f in ipairs(now) do f() end end
function round(n) return math.floor(n + 0.5) end
ResourceData.Money = { SkipFlyToInventory = true, CostTextId = "Money_Short" }
names.Money_Short = "Gold"
objects.name = function() return "Nectar" end
InCombatTextArgs({ TargetId = 50, Text = "Blocked!", Duration = 0.4 }) run()
InCombatTextArgs({ TargetId = 1, Text = "Max Life +25", Duration = 0.4 }) run()
InCombatTextArgs({ TargetId = 1, Text = "Max Life +25", Duration = 0.4 }) run()
PopOverheadText({ Text = "HealingAmount" }) run()
PopOverheadText({ TargetId = 1, Text = "-5" }) run()
ShowUseButton(7, { Text = "Claim" }) run()
CreateTextBox({ Id = "other", Text = "Not a pop-up" }) run()
ResourceGainPresentation("Ash", 2) ResourceGainPresentation("Money", 9) MoneyGainPresentation(59, 9) ResourceGainPresentation("Ash", 3) run()
MoneyGainPresentation(9, -50) waiting = {} -- a room change ends the wait
_worldTimeUnmodified = 20 MoneyGainPresentation(19, 10) run()
""")
assert said() == ["Max Life +25", "HealingAmount Health", "minus 5", "Nectar, Claim", "+5 Ash, +9 Gold", "minus 40 Gold"], said()

# A changing objective is read again after a pause, once however often it changed, and not after it is gone.
lua.execute("""
spoken, waiting, _worldTimeUnmodified, delays, oldWait = {}, {}, 100, {}, waitUnmodified
function waitUnmodified(s) delays[#delays + 1] = s end
ScreenState = { ActiveObjectives = { P = { ObjectId = 90 } } }
UpdateObjective("P", "Pylons", 6) UpdateObjective("P", "Pylons", 5) run()
_worldTimeUnmodified = 102 UpdateObjective("P", "Pylons", 4) UpdateObjective("P", "Pylons", 3) _worldTimeUnmodified = 108 run()
_worldTimeUnmodified = 120 UpdateObjective("P", "Pylons", 2) waiting = {} -- a room change ends the wait
_worldTimeUnmodified = 5 UpdateObjective("P", "Pylons", 2) run()
_worldTimeUnmodified = 20 UpdateObjective("P", "Pylons", 1) ScreenState.ActiveObjectives = {} run()
waitUnmodified = oldWait
""")
assert said() == ["Pylons Remaining: 5", "Pylons Remaining: 3", "Pylons Remaining: 2"], said()
assert list(g.delays.values()) == [0.3, 6, 0.3, 0.3], list(g.delays.values())

# The tablet minigame says each step and is patient, without changing the game's own data.
lua.execute('''
spoken = {}
tablet = { InputCheckInterval = 0.1, ConsecutiveCheckFails = 8, MoveSequence = { { Left = true, Right = true }, { Left = true, Right = false }, { Left = false, Right = true } } }
used = ExorcismSequence(tablet, tablet)
''')
assert said() == ["Both", "Left", "Right"] and g.used.ConsecutiveCheckFails == 100 and g.tablet.ConsecutiveCheckFails == 8

# Chronos's floor attacks are softened for the player only, and the golden rings cover the whole map.
lua.execute('''
CurrentRun = CurrentRun or {}
CurrentRun.Hero = CurrentRun.Hero or {}
local function hit(victim, projectile, amount) return Damage(victim, { SourceProjectile = projectile, DamageAmount = amount }) end
local hero = CurrentRun.Hero
assert(hit(hero, "ChronosCircleInverted", 999) == 50 and hit(hero, "ChronosCircle", 20) == 20)
assert(hit(hero, "ChronosRift", 999) == 999 and hit(hero, nil, 999) == 999 and hit({}, "ChronosCircle", 999) == 999)
assert(TrackCapturePointChallengeProgressReal({}) == 9999 and TrackChronosPolymorphChallengeProgressReal({}) == 9999)
''')

# Traps and lava hurt only the player's enemies when that option is off.
lua.execute('''
local hero, spike = CurrentRun.Hero, { AttackerTable = { Name = "SpikeTrap" }, DamageAmount = 5 }
assert(Damage(hero, spike) == 5)
config.TrapDamage = false
assert(Damage(hero, spike) == nil and Damage({}, spike) == 5)
assert(Damage(hero, { SourceProjectile = "LavaPuddleLarge", DamageAmount = 5 }) == nil)
assert(Damage(hero, { AttackerTable = { Name = "Brawler" }, SourceProjectile = "Swipe", DamageAmount = 5 }) == 5)
assert(Damage(hero, { DamageAmount = 5 }) == 5)
''')

# Damage numbers are off by default and added up.
lua.execute('''
spoken, waiting = {}, {}
DisplayDamageText({}, { DamageAmount = 9 }) run()
config.DamageNumbers = true
DisplayDamageText({}, { DamageAmount = 20 }) DisplayDamageText({}, { DamageAmount = 15.4 })
DisplayDamageText({}, { DamageAmount = 90, IsCrit = true }) DisplayPlayerDamageText({ DamageAmount = 12 }) DisplayPlayerDamageText({}) run()
''')
assert said() == ["35 damage, 90 critical, took 12"], said()

# Spoken lines are off by default, name the speaker, and skip lines without a subtitle or a text.
lua.execute('''
spoken = {}
names.Melinoe_1, names.PlayerUnit, names.Hecate_1, names.NPC_Hecate_01 = "Can't hide from me!", "Melinoe", "Awooo", "Hecate"
EnemyData, LootData = { NPC_Hecate_Story_01 = { Speaker = "NPC_Hecate_01" } }, LootData or {}
CurrentRun.LineHistory = {}
OnLinePlayedSomething({ Cue = "/VO/Melinoe_1" })
CurrentRun.LineHistory[1] = { Text = "Melinoe_1", SpeakerName = "PlayerUnit" }
OnLinePlayedSomething({ Cue = "/VO/Melinoe_1" })
config.SpokenLines = true
OnLinePlayedSomething({ Cue = "/VO/Melinoe_1" })
OnLinePlayedSomething({ Cue = "/VO/Hecate_1" })
CurrentRun.LineHistory[2] = { Text = "Hecate_1", SourceName = "NPC_Hecate_Story_01" }
OnLinePlayedSomething({ Cue = "/VO/Hecate_1" })
CurrentRun.LineHistory[3] = { Text = "Emote", SpeakerName = "PlayerUnit" }
OnLinePlayedSomething({ Cue = "/VO/Emote" })
''')
assert said() == ["Melinoe: Can't hide from me!", "Hecate: Awooo"], said()

# The curse check still works on boons and no longer fails on other rewards.
lua.execute('''
LootData, FieldLootData = { ZeusUpgrade = { GodLoot = true } }, { FieldBoon = { GodLoot = true } }
assert(IsRarityForcedCommon("ZeusUpgrade") and IsRarityForcedCommon("FieldBoon"))
assert(not IsRarityForcedCommon("ZeusUpgrade", { IgnoreCurse = true }) and not IsRarityForcedCommon("MaxHealthDrop"))
''')

# Health speaks on each lower tenth, not while healing, and bosses by name.
lua.execute("""
spoken = {}
config.HealthWarnings, config.BossHealth, config.MiniBossHealth = true, true, false
hero = { Health = 100, MaxHealth = 100, HealthBuffer = 12 }
CurrentRun, names.Hecate = { Hero = hero, CurrentRoom = {} }, "Hecate"
bossUnit = { IsBoss = true, UseBossHealthBar = true, HasHealthBar = true, Name = "Hecate", Health = 1000, MaxHealth = 1000 }
ActiveEnemies = { bossUnit, { UseBossHealthBar = true, HasHealthBar = true, Name = "Small", Health = 10, MaxHealth = 10 } }
function GetHeroMaxAvailableHealth() return 100 end
function IsHealthHidden() return false end
function GetResourceAmount() return 230 end
""")
health = lua.execute((SRC / "health.lua").read_text(encoding="utf-8"))
health.tick(); assert said() == [], said()
lua.execute("hero.Health = 95 ActiveEnemies[2].Health = 1"); health.tick(); assert said() == [], said()
lua.execute("hero.Health = 47.5"); health.tick(); health.tick()
lua.execute("hero.Health = 80 bossUnit.Health = 899"); health.tick()
lua.execute("hero.Health = 0 bossUnit.Health = 0"); health.tick()
lua.execute("hero.Health = 50"); health.tick(); health.status()
assert said() == ["Health 48 percent", "Hecate 90 percent", "Health 50 of 100, armor 12, 230 Gold"], said()
lua.execute("""
hero.Mana, hero.LastStands, CurrentRun.NumRerolls = 30.5, { {}, {} }, 1
function GetHeroMaxAvailableMana() return 80 end
function TableLength(t) return #t end
""")
assert list(health.rows().values()) == ["Health 50 of 100", "armor 12", "Magick 30 of 80", "Death Defiance 2", "230 Gold", "Rerolls 1"]
lua.execute("hero.IsDead = true"); assert len(health.rows()) == 0
print("ok")
