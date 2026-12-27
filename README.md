# Nightsight

A standalone Hades II accessibility mod for blind players. It runs on Hell2Modding and speaks through your screen reader via Hell2Modding's built-in Tolk integration—it does not require `Blind_Accessibility` or `Hades_2_TOLk_Compatibility`. If you use it alongside them, set `ReadInGame = false` in the config file.

## Installation

Install through **r2modman** (or Thunderstore) for Hades II. Required framework dependencies (`Hell2Modding`, `LuaENVY-ENVY`, `SGG_Modding-Chalk`, `SGG_Modding-ReLoad`, and `SGG_Modding-ModUtil`) are installed automatically.

Once in a save (outside of combat), press **Shift + backslash** (or open the teleport menu → **Nightsight settings** → **Learn the sounds**) to preview every sound cue the mod uses.

## Menus

The title screen, settings, key bindings, save slots, pause menu and dialogs are read as you move:
the name, the current value (for example "on", "50" or "Fullscreen"), then the description. When you
change a value, only the new value is read.

If a game update moves the data this depends on, the mod says so at startup and leaves menu reading
off. The rest keeps working.

## In-game choices and dialogue

Boon choices, shops, the Arcana cards, inventory, quests, codex and the other in-game menus read their
title when they open, then the item you are on with its price, its details panel, and whether it is
equipped, locked, purchased or selected. After you press something, only what changed is read. Dialogue is
read with the speaker's name, and banners are read when they appear. Entering a room
says its region, its kind if it is special (such as shop or boss) and its number. Opening exits are counted.

Pop-ups are read: what you pick up or spend, healing, boons gained, new prophecies, objectives, and what the
button does on something you can use. Objectives that count, such as pylons or enemies left, are read again as they
change, at most every 8 seconds. Damage numbers and quick hits on enemies such as "Blocked" are not.

## Combat sounds

An enemy starting an attack on you plays a sound from its position. There are three: close swing, shot
(anything flying or beaming at you) and ground slam. To hear them and all the sounds below, use the learn sounds menu.

While you stand where a blast is about to land, a sound pulses from the middle of that blast, faster as the hit gets
closer, and stops once you are out of it. There are three cases:

- **Move away:** a quick high warble. Move away from it. Burning ground sounds like this for as long as you stand in it.
- **Get close:** two rising notes. The attack covers the arena except near its middle, so move toward it.
- **Dash:** a high double beep, just before a shockwave ring reaches you or a blast that follows you lands. Dash when you hear it.

Homing shots, beams and attacks with less than about half a second of warning have no pulse, only the starting sound.

A boss or mini-boss plays three rising notes when it finishes an attack and needs a second or more to recover: that is the
time to hit back. Its moves are named as they start ("Meteors", "Slam"), and the mod says when it cannot be hurt for
more than a moment and when that ends.

The nearest three enemies also ping. Faster means closer, high pitch means up the screen, low means down,
and left and right are in the stereo field. In Arachne's rooms, her cocoons ping when no enemy is near.
With the Argent Skull, the nearest shell on the ground pings with the chosen item sound once you have none left.
With the Vow of Return, an egg about to hatch sounds like "Get close": reach it and use it.
While you are poisoned, a steady tone plays from the nearest ready curing pool until the poison clears.

Your health is said each time it drops into a lower tenth, and so is a boss's. `HealthWarnings`, `BossHealth`
and `MiniBossHealth` in the mod's file, or the settings menu, turn these on and off; mini-bosses start off.

## Learn sounds menu

Press Shift + backslash, or choose "Learn the sounds" at the top of the settings menu. Each row says what a sound means
and what to do. Press it to hear the sound, as often as you like, and Cancel to close. It does not open during a fight.

## Settings menu

Open the teleport menu and choose "Nightsight settings" at the top, or press Shift + semicolon. Each row says its
name and state. Press it to change it, and Cancel to close. Changes apply at once and are saved. It needs a loaded
save and does not open during a fight.

It covers attack warnings, danger zones, boss openings and move names, sonar, item beacons during fights, health, damage numbers, trap damage and spoken lines.
Keys, sound names and turning menu reading off are only in the mod's file.

## Tablet minigame

Each step is spoken as "Left", "Right" or "Both". Hold those buttons until the next one is said. Wrong buttons
do not fail it; it only gives up after 10 seconds without the right ones.

## Spoken lines

`SpokenLines = true` in the mod's file reads the short lines characters say outside conversations, with the speaker's
name. The actors say them at the same time, so it starts off.

## Damage options

Both are in the mod's file in `ReturnOfModding/config`.

- `DamageNumbers = true` says the damage you deal and take, added up over a moment: "35 damage, 90 critical, took 12".
- `TrapDamage = false` stops traps, lava and other room hazards from hurting you, including mines laid by some bosses.
  They still hurt enemies, and can still push or slow you.

## Attacks and rings drawn on the floor

Chronos's instant-kill attack does 50 damage instead of 999, before the game's usual increases and reductions.
For the golden rings in the time rift room and the Typhon fight, the whole room counts as inside, even though
the game still says "Stay in the Golden Ring".

## Hecate's hide and seek

In People and objects, first go to Inspect point and use it, then find Hecate there each time she hides.

## Browsing the room

Categories are Enemies, Rewards, Exits, People and objects, and Traps. Each item is read with its direction and
distance in steps, and the one you stop on keeps sounding so you can walk to it. It stops once you use it,
it is gone, or you change rooms. No item sounds until you choose one here.
Arachne's cocoons are under Enemies, after any enemies, with how many hits each needs. In rooms where the exits are
locked, one of them hides the reward. Breaking that one ends the fight; others may hold enemies, gold, a bomb or nothing.
Enemies also say their armor, hit shields and effects such as Scorch. Soul pylons, battle standards and beam traps
are listed with them. Traps holds hazards, things that explode when hit, and Aetos and Typhon's burrowing spawn,
which can never be hurt.
Exits, rewards and objects go quiet during a fight and sound again afterwards.

| Action | Keyboard | Controller, holding Auto-Fire (left trigger) |
|---|---|---|
| Previous or next item | [ and ] | Left and right bumper |
| Previous or next category | Shift + [ and Shift + ] | X and Y |
| Nearest item | Backslash | A |
| Repeat the current item | Apostrophe | B |
| Teleport to the current item | Shift + apostrophe | B twice quickly |
| Your health, armor and gold | Semicolon | Tap Auto-Fire without another button |
| Settings menu | Shift + semicolon | Top of the teleport menu |
| Learn sounds menu | Shift + backslash | Top of the settings menu |

Teleporting puts you beside the item, and does not work during a fight.

## Teleport menu

A list of what is in the room. Choose something to teleport to it, or press Cancel to close the list. It only
opens when you press these buttons, never by itself, and not during a fight. The item only keeps sounding if
there was no room to teleport there.

| Where | Buttons | What it lists |
|---|---|---|
| During a night | Open your boons, then press the Codex button | Your status, rewards, people and objects |
| During a night | Open your boons, then press the Inventory button | Exits |
| The Crossroads and other places without fighting | The boons button | Everything |

The cursor starts on the first item. In the first and last of these lists, move up from there for your health, armor, Magick, Death Defiance, gold and
rerolls, with "Nightsight settings" at the very top. Armor and rerolls are left out when you have none, and the Crossroads has no status rows.

Sounds, keys and range can be changed in the mod's file in `ReturnOfModding/config`.

If HadesIIAccess is installed, its own beacons are used instead of the sonar and browsing here.

## How the mod works

Nightsight combines Lua hooks into Hades II's gameplay scripts with a native memory hook and custom FMOD audio banks:

- **Engine menus (`src/menus.lua`):** Menus drawn directly by the C++ engine before a save loads (title screen, settings, key bindings, save slots, pause menu, and dialogs) are not exposed to Lua. Nightsight uses `rom.memory` to locate and hook `sgg::MenuScreen::Update`, reading the focused control, its value, and its description. Loading and startup screens are intentionally skipped so the hook never races with background script loading, and if a game update changes the binary layout, menu reading turns itself off cleanly while the rest of the mod keeps running.
- **In-game UI, dialogue, and pop-ups (`src/screens.lua`, `src/ingame.lua`, `src/health.lua`):** Wraps the game's Lua screen and combat presentation functions via `ModUtil` and extracts rendered text through `rom.tolk.get_lines_from_thing`. Announces room entries, open exits, dialogue with speakers, banners, pickups, objective counter changes, and player/boss health thresholds.
- **Combat cues and custom audio (`src/combat.lua`, `src/danger.lua`, `src/zones.lua`, `src/bosses.lua`, `src/moves.lua`):** Tracks enemy attack windups, ground blast zones (radii and fuse times generated from game data via `tests/gen_zones.py`), expanding shockwaves, boss recovery windows, and status/objective cues (Revenant eggs, empty Argent Skull shells, and curing pools while poisoned). Attack, danger, and poison-cure sounds are synthesized by `tests/gen_sounds.py` into `src/attack_sounds.bank` and `src/cure_tone.bank` on the unfiltered UI audio bus so they remain audible across the arena.
- **Room browsing, teleporting, and mod menus (`src/objects.lua`, `src/review.lua`, `src/teleport.lua`, `src/settings.lua`, `src/list.lua`):** Classifies nearby enemies, cocoons, rewards, exits, interactable objects, and traps, drives positional stereo pings, and provides in-game menus for teleporting, changing settings (saved via `Chalk`), and learning every sound cue.
- **Automated verification (`tests/test_mod.py`):** Checks Lua 5.2 syntax, simulates game combat/menus/sonar in Lua, and validates the `menus.lua` binary patterns against the installed `Hades2.exe`.

## Credits and resources

- **HadesIIAccess** by Amin Trichine (MIT License): Object naming logic in `src/objects.lua`, the ping sound bank `src/tracking_beacon.bank`, and the FMOD bank structure reused to build `src/attack_sounds.bank` and `src/cure_tone.bank`.
- **Hades2BlindAccessibility** by Lirin and erumi321: Credited via HadesIIAccess for exit/door logic, and inspiration for Hades II blind accessibility features including teleport menus, tablet minigame assistance, trap damage toggling, and Chronos instant-kill mitigation.
- **Hell2Modding** (ReturnOfModding) and **Tolk**: Mod loader, `rom.memory` and `rom.audio` APIs, and built-in screen reader output (`rom.tolk`).
- **SGG-Modding ecosystem**: `ModUtil`, `Chalk`, `ReLoad`, `LuaENVY` (`ENVY`), and `Hades2ModTemplate` (project layout and release workflow).

## License

Released under the [MIT License](LICENSE).
