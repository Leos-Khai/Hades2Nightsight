---@meta _
---@diagnostic disable: lowercase-global, undefined-global
local mods = rom.mods
mods['LuaENVY-ENVY'].auto()
rom = rom
_PLUGIN = _PLUGIN

---@module 'game'
game = rom.game
---@module 'game-import'
import_as_fallback(game)

modutil = mods['SGG_Modding-ModUtil']
chalk = mods['SGG_Modding-Chalk']
reload = mods['SGG_Modding-ReLoad']

---@module 'config'
config = chalk.auto 'config.lua'
public.config = config

logic = import 'logic.lua'

-- With afterCurrent, waits for the current speech instead of cutting it off.
function speak(text, afterCurrent)
	text = logic.clean(text)
	if text == "" then return end
	if not afterCurrent then rom.tolk.silence() end
	rom.tolk.output(text)
end

-- Auto-Fire: left trigger by default.
MODIFIER = "AttackTurbo"

local failed = {}
-- An accessibility error must never stop the game function it is attached to.
function safely(name, f, ...)
	local ok, result = pcall(f, ...)
	if ok then return result end
	if not failed[name] then
		failed[name] = true
		rom.log.warning("Nightsight " .. name .. ": " .. tostring(result))
	end
end

if config.enabled == false then return end

-- Installed here, not in on_ready: the settings menu opens before a save is loaded.
if config.ReadMenus then import 'menus.lua' end

local loader = reload.auto_single()
modutil.once_loaded.game(function()
	loader.load(function() import 'ready.lua' end, function() import 'reload.lua' end)
end)
