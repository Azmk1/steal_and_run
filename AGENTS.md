# AGENTS.md — read this first

Steal and Run is a small phone-first Roblox steal-and-run game. One player claims a plot, takes a free pack from a zone nest, carries it past guardians to their own plot, and deposits it for coins, coins per second and an 8 second hatch. The hatch turns the pack into a walking R15 unit that pays its variant income and wanders the owner's plot. Rebirth costs coins, clears deposited packs and raises income; units and found packs stay. Progress saves through Roblox DataStore.

## Folder map

| Path | What it is |
| --- | --- |
| `config.luau` | The one settings file. Every number a player can feel lives here. |
| `src/server/init.server.luau` | Server entry point. Wires remotes, hooks, save timers and player setup. |
| `src/server/World.luau` | Builds the static world from WorldPlan: base, checker walls, safe line, spawn, plots, zone floors, nests and guardian rings. |
| `src/server/Plots.luau` | Claim, release and reserve a plot. Teleports a player onto their plot. |
| `src/server/Items.luau` | One free box-pack model per zone nest: prompt, carry, drop, deposit and respawn. |
| `src/server/Guardians.luau` | Guardian box models: sleep, wake, chase, catch, return home. |
| `src/server/Economy.luau` | Deposit payout, income per second and rebirth. |
| `src/server/Hatch.luau` | Hatch timer, timer label, filling ring, rip and burst cues, walking R15 unit rigs per plot (looks from `UnitLook.apply`), cap and clear/sync on leave, release and respawn. |
| `src/shared/UnitLook.luau` | Builds a unit variant's look on the cloned R15 rig: tints the 15 body parts, replaces the template's guardian accessories with `config.units[i].accessories` box Parts in `Accessories`, each welded with `WeldConstraint`. |
| `src/shared/UnitPanel.luau` | Pure data and text for the UNITS panel and income readout: rows (one per unit owned, with chip colour and text), page count and clamp, footer (total unit income per second and rigs n/6), empty flag. Used by the client and `tests/units_panel.spec.luau`. |
| `src/server/PlayerData.luau` | Per-player state, DataStore load/save and player attributes. Sends found packs and units per variant to that player only through listeners set by `init.server.luau` (found packs on load and pickup; units on load, on unit add and when the UNITS panel asks). |
| `src/shared/Rules.luau` | Pure math and layout rules shared by server and Lune tests. |
| `src/shared/WorldPlan.luau` | Pure look and layout plan for the world parts, colours, signs and checks. All three zones use their R15 guardian rig templates; `UNIT_RIG_NAME` names the shared unit rig template. |
| `src/shared/HatchCore.luau` | Pure hatch and unit-rig ledger: hatch jobs, rip and burst events, 6-rig cap, sync and clear per plot. No Roblox APIs. |
| `src/shared/GuardianAnimations.luau` | Clip-map animation controller for all R15 guardians with zone as a parameter: tracks per role, Animator under Humanoid, IsPlaying check, held one-shots with timeout, 0.1 s loop fades. |
| `src/shared/Sound.luau` | Shared sound controller: creates the Effects, Rewards and Music SoundGroups from config, plays one Sound per moment on clients, silent fallback with one log, and the per-zone guardian wake latch. |
| `src/shared/Format.luau` | The one HUD number formatter: whole numbers, one decimal, and K/M/B/T suffixes from config (1.2K, 3.4M). |
| `src/shared/HudLayout.luau` | The one HUD widget list: every widget name, kind, position, size, colour, text, text size, handler and mobile keep-out box. The client draws from it and `tests/hud.spec.luau` checks it. |
| `src/server/Sound.luau` | Server sound bridge: sends moment names to clients over the PlaySound remote; owns guardianWake/guardianSleep latches. |
| `assets/ExampleR15.rbxm` | Example R15 display character: standard Roblox R15 body plus box-part accessories in its Accessories folder. |
| `assets/GuardianR15.rbxm` | Zone 1 guardian R15 template: standard R15 body plus 9 box-part guardian accessories in its Accessories folder. |
| `assets/GuardianR15Zone2.rbxm` | Zone 2 guardian R15 template: same body plus 10 wide accessories for a bigger, wider silhouette. |
| `assets/GuardianR15Zone3.rbxm` | Zone 3 guardian R15 template: same body plus 10 thin accessories for the tallest, thinnest silhouette. |
| `assets/sounds/*.wav` | Six short ffmpeg-synthesized cues under 1 second each (pack_take, guardian_wake, caught, deposit, rebirth, upgrade) and music.wav, a quiet 40 s loop. Built by `tools/build_sound_cues.sh`; the gate rebuilds them when missing. |
| `src/client/init.client.luau` | Phone-first HUD built from `HudLayout`: reads attributes, fires request remotes, plays sound moments locally, shows the centre notice, decides no reward. |
| `tests/rules.spec.luau` | Lune checks for config defaults and pure rules. |
| `tests/place.spec.luau` | Lune checks for the built place script tree and the world look plan. |
| `tests/rig.spec.luau` | R15 facing gate. Fails any custom rig that breaks the R15 rule, requires all three guardian rigs under `ServerStorage`, and checks their silhouettes. |
| `tests/animation.spec.luau` | Clip map and clip table metadata checks against `docs/guardian_clips.json` and `docs/guardian_asset_ids.json`. |
| `tests/sound.spec.luau` | Sound table/config match and controller checks: groups, config volumes, silent fallback logs once, never throws, wake sound once. |
| `tests/wake.spec.luau` | Headless wake-chain test; fails if the wake chain throws, the wake track never starts, or the wake sound fires more than once per wake. |
| `tests/hud.spec.luau` | Phone HUD checks: one formatter, every HUD button has a real handler, handlers all have widgets, touch targets 44 px, text 14 px, contrast 4.5:1, 812 x 375 safe area and thumbstick/jump keep-outs. |
| `tests/index.spec.luau` | Pack index checks: pack list in config, normalize rule, one mark per take, every pack shown and unfound never named, no dead INDEX button, safe area sizes and contrast, saved found packs kept through rebirth. |
| `tests/hatch.spec.luau` | Hatch and unit checks: 3 variants, hatch only on own-plot deposit, 8 s timing with rip and burst, unit income per variant, 6-rig cap, save version 3 and old saves, units kept through rebirth, rig count on leave and respawn, throttled walking, R15 facing per variant, cues skip on empty id, HUD UNITS readout. |
| `tests/units.spec.luau` | Unit look checks: config accessories per variant, R15 rig type (never R6), 15 unchanged body parts, every accessory a box Part in `Accessories` welded with `WeldConstraint` to its configured R15 part, accessory count matches config, distinct colours and silhouettes, 20 spawn/despawn cycles leave 0 parts, bad-accessory config rejection. |
| `tests/units_panel.spec.luau` | UNITS panel checks: UNITS button (96 x 44) and panel (260 wide, 4 rows per page, PREV/NEXT 112 x 44) in the safe area, no overlap with any widget or keep-out, page count for 0/1/4/5/6 units, 14 px rows, chip colours, footer total equal to the sum of unit incomes, empty state with 0 units, income readout, and the UnitsList data flow. |
| `scripts/verify.py` | The one gate: lint, rules, economy, animation table, clip map, sound table, sound controller, wake chain, HUD check, pack index check, hatch check, unit looks check, units panel check, build, place structure, R15 rig check. |
| `tools/animation_check.py` | Vault animation table checker copied unchanged for offline gate use. |
| `tools/build_guardian_animations.py` | Rebuilds the guardian clip `.rbxmx` files and `docs/guardian_clips.json`. |
| `tools/upload_guardian_animations.py` | Uploads guardian clips and records `docs/guardian_asset_ids.json`. |
| `tools/build_sound_cues.sh` | Rebuilds the six sound cues and the 40 s music bed under `assets/sounds/` with ffmpeg tones, noise and slow sine chords. |
| `tools/upload_sound_cues.py` | Uploads cue WAVs with the Open Cloud Assets API as Audio and records approved ids in `docs/sounds.json`. |
| `tools/sound_check.py` | Checks `docs/sounds.json`: one slot per moment, volume inside limits, playback speed, group, cue file under 1 second. |
| `docs/sounds.json` | Sound table: groups, one entry per moment, asset ids, moderation state and cue metadata. |
| `tools/build_guardian_rig.luau` | Rebuilds all three guardian `.rbxm` templates from the example R15 pattern. |
| `docs/CONFIG.md` | Every setting: default, safe range, what breaks outside it. |
| `docs/HOW_TO_CHANGE.md` | Sixteen common changes with exact file and line ranges. |
| `docs/CHARACTERS.md` | How to add a character, where accessories live, the attachment points, the body rule and the three unit looks. |
| `docs/ANIMATION.md` | Guardian clip table, uploaded ids, clip map, wiring rule and Studio checks. |
| `docs/SOUND.md` | Sound system, the seven moments and their cue ids, music loop, silent fallback, player sound settings and what only a phone can confirm. |
| `docs/HUD.md` | Phone HUD: every widget, where it sits, its size, what it shows, its handler, the one formatter, the pack index panel, the UNITS panel and income readout, and what only a phone can confirm. |
| `docs/INDEX.md` | Pack index: pack list in config, saved foundPacks and save version 2 (version 3 adds units), old saves, the one-pack-per-take rule, the panel and paging, and that the index survives rebirth. |
| `docs/HATCH.md` | Hatch loop, 3 unit variants and their accessory looks, the UNITS panel and income readout, every hatch number with default and safe range, cap, save version 3, rebirth, rigs on leave and respawn, throttled walking, cues, how to restyle or add a unit or change hatch time, and what only a phone can confirm. |

## Never-break rules

1. **Free packs only.** No paid packs, no Robux products, no brand words for the item.
2. **No PvP.** No player-versus-player damage or stealing. `allowPvp` stays `false`.
3. **No zone gates.** Every zone is open from the start. No locked doors, keys or paywalls.
4. **R15 rigs only with the facing test.** Any custom rig must pass `tests/rig.spec.luau`: a Humanoid, 15 mesh body parts, 15 Motor6D joints, and a Head that faces the same way as the torso. The body is always Roblox's standard R15 rig; only box-part accessories are ours and they stay in the rig's `Accessories` folder. Do not ship a rig while that test fails.
5. **Private until 1.0.0.** Never set the Roblox experience to Public before version 1.0.0. Version stays below `1.0.0` until launch work is agreed.
6. **Phone-first, flat blocky look.** No heavy animation, no realistic lighting, no tiny touch targets.
7. **Guardian animation wiring.** Read each track from the clip map (one clip id per role), keep the Animator under the Humanoid, check `IsPlaying` after `Play`, and hold the state that started a one-shot until `Stopped` or `Length + 0.1 s`. Never start chase on the same tick as wake. Run `tests/wake.spec.luau` and `tools/animation_check.py --path docs/guardian_clips.json` in the gate.
8. **HUD widgets and one formatter.** Every HUD widget is defined in `src/shared/HudLayout.luau` with its text, size, colour and handler from `config.luau`. Every HUD button and slot maps to a real handler in the client; a button with no handler is a defect. Every number shown on the HUD goes through `Format.number`; do not add a second formatter or raw `tostring`/numeric `string.format` in the client. Keep every touch target at least 44 px, every text at least 14 px and every text contrast at least 4.5:1. Run `tests/hud.spec.luau` in the gate.
9. **Pack index is a saved collection.** `config.packs` holds every pack (plain text titles only, no cover art) with a stable `id`. `PlayerData` saves `foundPacks` (save version 2; old saves load with an empty list), normalized by `Rules.normalizeFoundPacks`. One unfound pack of the taken zone is marked at pickup once per player through `PlayerData.markFound`; the list goes only to that player over `FoundPacks`. The index survives rebirth and is never cleared. Unfound pack names are never sent to or shown by the client (`???`). Run `tests/index.spec.luau` in the gate. See `docs/INDEX.md`.
10. **Sound table and silent fallback.** Every sound moment (pack_take, guardian_wake, caught, deposit, rebirth, upgrade, music) keeps one slot in `config.luau` and `docs/sounds.json` with a volume from config, a playback speed and one of the effects, rewards or music groups. An empty id or failed load plays nothing, logs once and carries on. A guardian wake plays its sound once until the guardian sleeps. Player sound settings are one 0 to 100 control per group with defaults in `config.soundDefaults`; they save with player data and clamp into `soundMin` to `soundMax`. Run `tools/sound_check.py --path docs/sounds.json`, `tests/sound.spec.luau` and `tests/wake.spec.luau` in the gate. See `docs/SOUND.md`.
11. **Hatch and units.** A pack deposited in the owner's own plot (never another plot or the lane) starts a hatch of `hatchTime` (8 s). The pack sits on the pad under a timer label and a ring of code parts; `hatchRipSeconds` before the end it rips, and at the end it bursts and one standard R15 unit appears, stands up and walks inside the owner's plot only. Unit names are plain-text manhwa titles only; three variants in `config.units`, each with one body colour, its own `incomePerSecond` and its own `accessories` look (hair or headgear, torso piece, one small detail). Unit looks are accessories only: `UnitLook.apply` tints the 15 R15 body parts and adds box-part accessories welded with `WeldConstraint`; no body part is added, resized or replaced, and nothing is hardcoded in `Hatch.luau`. Movement AI is throttled to `hatchUnitWalkStep` seconds, never a per-frame walk loop. Up to `hatchMaxRigsPerPlot` (6) units per plot get a rig; extra units still pay income. `PlayerData` saves `units` (save version 3; version 1 and 2 saves load with no units) through `Rules.normalizeUnits`, and units survive rebirth. Leaving or releasing a plot clears its hatches and rigs; claim and respawn re-sync rigs without duplicates. Hatch cues reuse existing sound and VFX entries; a missing id skips the cue and never errors. Run `tests/hatch.spec.luau`, `tests/units.spec.luau` and `tests/rig.spec.luau` in the gate. See `docs/HATCH.md`.
12. **UNITS panel and one units data path.** The `UNITS` button (96 x 44, `UnitsToggle`) opens `UnitsPanel`: a navy glass list of every unit you own (plain-text variant name, income per second, colour chip), paged `hudUnitsPageSize` (4) rows with 112 x 44 PREV/NEXT, a footer with total unit income per second and `Rigs n/6`, and a plain-text empty line when you own no units. Rows, footer and page maths live in `src/shared/UnitPanel.luau`; every number goes through `Format.number`. Data is server-owned: the client fires `RequestUnits` once when the panel opens; the server answers with `UnitsList` from one place (`PlayerData` units listener: on load, on unit add and on request, rate-limited) and never trusts client data. No per-frame remote. `IncomeLabel` next to `UNITS n/6` shows total unit income per second. Run `tests/units_panel.spec.luau` and `tests/hud.spec.luau` in the gate. See `docs/HUD.md` and `docs/HATCH.md`.

## Build and test

From the repo root:

```sh
# one-time setup (installs pinned Lune, Rojo and Selene)
rokit install
export PATH="$HOME/.rokit/bin:$PATH"

# build the place file
rojo build default.project.json -o build/game.rbxl

# run the full gate (lint, rules, economy, animation table, clip map, sound table, sound controller, wake chain, HUD check, pack index check, hatch check, unit looks check, units panel check, build, place tree, R15 rig check)
python scripts/verify.py
```

Run `python scripts/verify.py` after every change. A nonzero exit is a stop. It does not run the Roblox engine; open `build/game.rbxl` in Roblox Studio to test play.

## Never touch

- Do not edit `build/game.rbxl` by hand. It is rebuilt from source.
- Do not put a number a player can feel in game code. Put it in `config.luau`.
- Do not raise `guardianSpeed` or lower `guardianMinGap` in a way that lets a guardian fail to catch, and do not make guardians slower than a carrier.
- Do not set `allowPvp = true`, add paid packs, add zone gates, or add player damage.
- Do not add a custom rig without updating and passing `tests/rig.spec.luau`.
- Do not set the experience to Public, and do not republish the place for docs-only work.
- Do not hard-code sound ids, volumes or groups outside `config.luau` and `docs/sounds.json`; do not add a sound network wait or loop that can block gameplay.
- Do not weaken, skip or delete checks in `tests/` or `scripts/verify.py` to make a red gate pass.
- Do not use the old `Azmk1/steal_a_manwah` repo, its `Place1.rbxl`, models, animations, art, scripts or numbers.
