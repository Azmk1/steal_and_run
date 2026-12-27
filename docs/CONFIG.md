# CONFIG.md — every setting in `config.luau`

All numbers a player can feel live in `config.luau`. After any edit, run
`python scripts/verify.py`. Defaults are starting values, not measured facts.
World look geometry that is not listed here (wall height 10, checker tile
counts, zone border depth 4, lane end cap depth 1, base corner block size 2 x
3 x 2, clutter sizes and spots, border and ring sizes) lives in
`src/shared/WorldPlan.luau` and is checked by `tests/place.spec.luau`.

## Version

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `version` | `"0.11.0"` | Build version label. | Keep below `1.0.0` until launch is agreed (current `0.11.0`). | `1.0.0` is the public launch version; do not set it or make the place Public before launch work is agreed. |

## Plots and lane

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `plotCount` | `7` | Number of plots in the base row. | Whole number 3 to 15; odd keeps one plot centred on x = 0. | Below 1 or not whole fails `Rules.validateConfig`. Too many plots widen the base and use more parts. |
| `plotSize` | `{ x = 30, z = 26 }` | Width (x) and depth (z) of each plot in studs. | 8 to 60 studs on each axis. | 0 or negative fails validation. Tiny plots overlap the player; huge plots stretch the base past the lane width. |
| `plotGap` | `2` | Studs between plots and between base and lane. | 0 to 8. | Negative fails validation. `0` makes plots touch, so standing on a shared edge can count as the wrong plot. |
| `laneLength` | `320` | Length of the lane of zones in studs. | 204 to 396 keeps the first nest 32 to 48 studs from spawn. | 0 or negative fails validation. Shorter or longer moves nests and can fail the rules tests (first nest distance and escape margin). |
| `laneWidth` | `24` | Width of the lane of zones in studs. | 16 to 40; must be wider than `guardianSize * guardianCount + guardianSpacing`. | 0 or negative fails validation. Too narrow clamps guardians at the lane edge and can put guardian homes outside the lane. |
| `zoneCount` | `3` | Number of zones splitting the lane evenly. | Whole number 1 to 5. | Below 1 or not whole fails validation. Must match the length of `zoneNames`, `prices` and `incomePerSecond` or validation fails. More zones shrink each zone and move the first nest closer. |
| `zoneNames` | `{ "Zone 1", "Zone 2", "Zone 3" }` | Display name on each nest label. | One non-empty string per zone. | Length mismatch fails validation. Empty string fails validation. |
| `nestQuarter` | `0.25` | Where the nest sits inside each zone as a fraction of zone length. | 0.15 to 0.5. | 0 or less puts the nest at the zone edge; 1 or more puts it in the next zone. Rules tests for first nest and escape margin can fail. |
| `plotThickness` | `0.6` | Height of the plot floor slab in studs. | 0.5 to 1. | Below 0.5 fails the place check for small parts; 0 or negative gives an invisible or broken floor. |
| `plotLift` | `0.3` | Vertical offset of the plot floor centre. | 0.2 to 0.5. | Below 0.2 sinks the slab into the base; too high floats plots. |
| `plotSpawnHeight` | `3` | Height above the plot used when teleporting a player to their plot. | 2 to 8. | Too low clips the player into the floor; too high drops them from the air. |
| `plotLabelHeight` | `3` | Height of the plot sign board in studs. | 2 to 6. | Below 2 clips text; too high blocks the camera view. |
| `plotLabelWidth` | `6` | Width of the plot sign board in studs. | 4 to 12. | Too narrow clips text; wider can overlap the neighbour plot. |

## World look and fixed geometry

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `baseFloorThickness` | `1` | Thickness of the base floor and zone floor slabs. | 0.5 to 4. | 0 or negative gives broken collision. |
| `safeLineThickness` | `0.5` | Height of the red safe line part. | 0.5 to 1. | Below 0.5 fails the place check for small parts; 0 or negative hides the safe line. |
| `safeLineDepth` | `1` | Depth (z) of the red safe line part. | 0.5 to 4. | 0 or negative removes the line. |
| `safeLineLift` | `0.25` | Vertical offset of the safe line so it sits on the floor. | 0.2 to 0.5. | Below 0.2 sinks it into the floor; too high floats it. |
| `safeLineLabelHeight` | `3` | Height of the SAFE LINE label. | 1 to 8. | 0 or negative hides the label. |
| `safeLineLabelWidth` | `8` | Width of the SAFE LINE label. | 4 to 16. | 0 or negative hides the label. |
| `spawnPlatformSize` | `8` | Width and depth of the SpawnLocation pad. | 6 to 16. | Smaller than a character can miss the pad; 0 or negative breaks spawn. |
| `spawnPlatformThickness` | `1` | Height of the SpawnLocation pad. | 0.2 to 4. | 0 or negative breaks the pad. |
| `spawnPlatformLift` | `0.6` | Vertical offset of the SpawnLocation pad. | 0 to 2. | 0 sinks the pad into the base; too high drops the player on spawn. |
| `nestSize` | `8` | Width and depth of each zone nest pad. | 4 to 16. | 0 or negative breaks the nest; very large blocks the lane. |
| `nestThickness` | `0.5` | Height of each nest pad. | 0.5 to 1. | Below 0.5 fails the place check for small parts; 0 or negative hides the nest. |
| `nestLift` | `0.25` | Vertical offset of the nest pad. | 0.2 to 0.5. | Below 0.2 buries the pad; too high floats it. |
| `nestTopY` | `0.5` | Top height of the nest pad where the bottom of the pack sits. | 0.3 to 0.8. | Too low clips the pack into the nest; too high leaves a gap. |
| `nestLabelHeight` | `4` | Height of the nest price label. | 1 to 10. | 0 or negative hides the label. |
| `nestLabelWidth` | `12` | Width of the nest price label. | 6 to 24. | 0 or negative hides the label. |
| `labelMaxDistance` | `400` | Distance in studs where billboard labels stop drawing. | 100 to 1000. | 0 hides every label; very small makes labels pop in only when close. |
| `labelTextStrokeTransparency` | `0.25` | Text outline transparency (0 = solid outline, 1 = no outline). | 0 to 1. | Outside 0 to 1 gives an invalid outline. |

## Item and economy

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `itemName` | `"pack"` | Generic name of the pick-up in prompts and HUD hints. | Short generic word, 2 to 12 letters. | Empty string fails validation. Brand names break the free packs only rule. |
| `packs` | 6 entries: `z1_solo` "Solo Leveling", `z1_noblesse` "Noblesse", `z2_tower` "Tower of God", `z2_lookism` "Lookism", `z3_highschool` "God of High School", `z3_reader` "Omniscient Reader", each with `zone`, `name` and `color` | Every pack in the game: the pack index list. Real manhwa titles are plain text only (no cover art). Each entry has a stable `id` (saved key), `zone`, plain-text `name` and row `color`. | Unique non-empty ids; one or more packs; `zone` whole number 1 to `zoneCount`; non-empty names; `color` rgb at least 4.5:1 on `hudColors.panel`. | Duplicate or empty id, a zone outside 1 to `zoneCount`, an empty name or a colour under 4.5:1 on navy fails `Rules.validateConfig` / `tests/index.spec.luau`. Renaming an id loses old saved found entries. See `docs/INDEX.md`. |
| `prices` | `{ 10, 30, 60 }` | Coins added once when an item from that zone is deposited. | One number per zone, 0 or more. | Wrong length or negative value fails validation. `0` pays nothing on deposit; huge values inflate the economy. |
| `incomePerSecond` | `{ 1, 2, 4 }` | Coins per second for each deposited item from that zone. | One number per zone, 0 or more. | Wrong length or negative value fails validation. `0` makes deposits useless; huge values make income explode. |
| `itemRespawnTime` | `5` | Seconds before the pick-up returns after drop, loss or deposit. | 0 to 60. | Negative fails validation. `0` gives instant respawn and removes risk; very long leaves the nest empty. |
| `rebirthCost` | `100` | Coins paid for one rebirth. | 10 to 100000. | Negative fails validation. `0` makes rebirth free; too low removes the progression goal. |
| `rebirthMultiplier` | `1.5` | Income multiplier applied once per rebirth (compounds). | 1.1 to 3. | Below 1 fails validation. `1` gives no income gain; very high grows income too fast. |
| `pickupSlack` | `2` | Extra studs allowed on top of `pickupDistance` in server pickup checks. | 0 to 6. | Negative makes server checks stricter than the prompt, so the prompt can show but do nothing. Too large allows pickup from far away. |
| `itemGhostTransparency` | `0.65` | Transparency of a pick-up while it waits to respawn. | 0 to 1. | Outside 0 to 1 is invalid. `1` hides the waiting pick-up completely. |
| `maxIncomeStep` | `5` | Maximum seconds of income paid in one Heartbeat frame. | 1 to 10. | 0 stops passive income; negative subtracts coins. Huge values pay a lot after a lag spike. |

## Hatch and units

A pack deposited in your own plot starts an 8 second hatch on the plot pad.
When the timer ends one walking R15 unit appears, stands up and walks inside
the owner's plot only. Each unit pays its variant income per second and stays
through rebirth. The full loop is in [`HATCH.md`](HATCH.md).

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `hatchTime` | `8` | Seconds a deposited pack takes to hatch. | 2 to 30. | 0 or less fails `Rules.validateConfig`. Very short removes the visible timer; very long makes the plot feel dead. `tests/hatch.spec.luau` pins the default to 8. |
| `hatchRipSeconds` | `0.6` | Seconds before the timer ends when the pack rips (sound and a small VFX). | 0 up to `hatchTime`. | At or past `hatchTime` fails validation. `0` fires the rip on the same tick as the burst. |
| `hatchLabel` | `"HATCH %s"` | Timer text above the pack; `%s` is seconds left from `Format.number`. | A string with one `%s`. | Missing `%s` fails validation. |
| `hatchLabelTextSize` | `14` | Text size of the timer label in pixels. | 14 to 20. | Below 14 is hard to read on a phone. |
| `hatchLabelWidth` | `5` | Billboard width scale of the timer label in studs. | 3 to 8. | Too narrow clips `HATCH 8`. |
| `hatchLabelHeight` | `3.5` | Studs above the pack for the timer label. | 2 to 6. | Too low hides behind the pack. |
| `hatchRingSegments` | `12` | Ring blocks around the pad; they light from 0 to 12 as the hatch fills. | Whole number 4 to 24. | Not a whole number or below 4 fails validation. |
| `hatchRingRadius` | `3.2` | Ring radius in studs from the pad centre. | 2 to 5. | Too small clips the pack; too large crosses the plot edge on small plots. |
| `hatchRingBlock` | `0.7` | Ring block length in studs. | 0.5 to 1.5. | Below 0.5 is too thin to see. |
| `hatchRingHeight` | `0.3` | Ring block height in studs. | 0.2 to 0.6. | Too low is hard to see from the play camera. |
| `hatchRingThickness` | `0.25` | Ring block depth in studs. | 0.2 to 0.6. | Too thin flickers at distance. |
| `hatchRipSound` | `"packTake"` | Existing sound moment for the rip. `""` skips the cue. | A moment in `config.sounds`, or `""`. | An unknown moment fails validation. An empty or missing id plays nothing, logs once and carries on. |
| `hatchBurstSound` | `"deposit"` | Existing sound moment for the burst. `""` skips the cue. | A moment in `config.sounds`, or `""`. | Same as the rip cue. |
| `hatchRipOpen` | `0.8` | Studs each pack part moves out when the pack rips. | 0.3 to 2. | Too large flies off the pad; 0 gives no rip motion. |
| `units` | 3 entries: `shadow` "Solo Leveling" rgb(90,40,160) 2/s (7 accessories), `noble` "Noblesse" rgb(128,18,30) 4/s (6 accessories), `tower` "Tower of God" rgb(0,70,60) 7/s (4 accessories) | Every unit variant: stable `id` (saved key), plain-text manhwa `name` (no cover art or likeness), rgb body `color`, `incomePerSecond` and `accessories` (the variant look, see the next row). | One or more; unique non-empty ids; non-empty names; income 0 or more; colour at least 3:1 on every plot floor, 90 RGB distance from the other variants and a different accessory set and silhouette from the other variants. | Duplicate or empty id, empty name, bad colour or negative income fails `Rules.validateConfig` / `tests/hatch.spec.luau`. Renaming an id drops old saved counts on load. A deposited pack from zone N hatches variant `((N - 1) % #units) + 1`. See `docs/HATCH.md`. |
| `units[].accessories` | Per variant: `shadow` `HairTop`, `HairFringe`, `Cape`, `CoatLeft`, `CoatRight`, `Belt`, `Buckle`; `noble` `CrownBand`, `CrownSpikeLeft`, `CrownSpikeRight`, `Mantle`, `CoatTail`, `Brooch`; `tower` `Headband`, `ChestPlate`, `Blade`, `Hilt` | Every accessory of a unit look: `name` (part name), `weldTo` (R15 body part it welds to with a `WeldConstraint`), `size` `{ x, y, z }` studs, `offset` `{ x, y, z }` studs from the weld part centre, `color` rgb. Built by `UnitLook.apply`; nothing is hardcoded in `Hatch.luau`. | 1 to 10 accessories per variant; every side 0.5 studs or more; `weldTo` one of the 15 R15 body parts; `name` unique and not an R15 body part name. Each look needs hair or headgear on `Head` (offset y 0.3+), a torso piece on `UpperTorso` or `LowerTorso` (longest side 1.5+) and one small detail (longest side 0.75 or less). | No accessories, more than 10, a non-R15 weld target, a side under 0.5 studs, a body part name, a bad offset or bad colour fails `Rules.validateConfig` / `tests/units.spec.luau`. Accessories never change the R15 body: no body part is added, resized or replaced. See `docs/HATCH.md`. |
| `hatchMaxRigsPerPlot` | `6` | Walking unit rigs allowed on one plot. Extra units still pay income but get no rig. | Whole number 0 to 12; 6 is the HUD target. | Fractional or negative fails validation. More rigs cost more parts and frame time. |
| `hatchUnitWalkSpeed` | `6` | Unit walk speed in studs/s. | 2 to 12. | 0 or less fails validation. Too fast looks like sliding; very slow looks frozen. |
| `hatchUnitWalkStep` | `0.3` | Seconds between walking AI steps. The loop is throttled, never per frame. | 0.15 to 0.5. | 0 or less fails validation. Too small becomes a per-frame walk; too large jumps the unit. |
| `hatchUnitPauseMin` | `1.0` | Shortest stand-still pause between walks in seconds. | 0.2 to 3. | Above `hatchUnitPauseMax` fails validation. |
| `hatchUnitPauseMax` | `2.5` | Longest stand-still pause between walks in seconds. | `hatchUnitPauseMin` to 6. | Below `hatchUnitPauseMin` fails validation. |
| `hatchUnitMargin` | `2` | Studs kept inside the plot edge while walking. | 0.5 to half the smaller plot side. | 0 lets a unit walk across the border onto another plot or the lane. |
| `hatchUnitSpread` | `2` | Studs between units lined up at the pad. | 1 to 4. | Units overlap at spawn when too small. |
| `hatchUnitStandSeconds` | `0.8` | Seconds a new unit rises into standing before it walks. | 0.2 to 2. | 0 pops straight into walking. |
| `hatchUnitStandRise` | `0.6` | Studs the unit rises from the pad while standing up. | 0.1 to 1.5. | Too large sinks the body into the floor at spawn. |

## Income upgrades

The `UPGRADE` button buys the next ladder step for the cheapest cost. Each level
adds `upgradeIncomeBonus` to passive income. `tests/economy.spec.luau` checks
the fair curve and the first five minutes.

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `upgradeBaseCost` | `1000` | Coins for the first Zone 1 upgrade tier. | About 500 to 1500. | Too low buys the first upgrade before 90 s; too high pushes it past 120 s. The economy spec fails its 90 to 120 s band. |
| `upgradeCostGrowth` | `1.35` | Cost multiplier from one tier to the next inside a zone group. | 1.17 to 1.5; the economy spec fails outside this. | Below 1.17 upgrades become too cheap; above 1.5 the next tier feels like a wall. |
| `upgradeZoneStep` | `6` | Cost multiplier at each zone step (first tier of the next zone group). | 5 to 10; the economy spec fails outside this. | Below 5 the second zone arrives too cheaply; above 10 the zone step is too steep. |
| `upgradeTiersPerZone` | `2` | Tiers in each zone group before the next zone step. | Whole number 1 to 5. | Not a whole number or below 1 fails `Rules.validateConfig`. Too many pushes the second zone past 5 minutes. |
| `upgradeIncomeBonus` | `0.5` | Passive income bonus added per upgrade level (0.5 is +50%; additive). | 0.25 to 0.75. | 0.25 makes the catch run reach Zone 2 at 309.69 s and fail the 5-minute band; high values inflate income. |

## Guardians

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `guardianCount` | `1` | Guardians per zone. | Whole number 1 to 3. | Below 1 or not whole fails validation. Too many widen guardian homes past the lane and raise the part estimate. |
| `guardianSpeed` | `15` | Chase speed in studs/s. | At least carry speed + `guardianMinGap`, and low enough that `escapeMarginSeconds` stays above 0 (about 18 or less at defaults). | Below carry speed + gap fails validation. Too fast makes every run a catch and fails rules tests. |
| `guardianHomeOffset` | `40` | Studs behind the nest where guardians wait. | 0 to about 20 for zone 3 at default lengths; must keep the last guardian inside the lane. | Negative fails validation. Too small catches the carrier almost at once; too large past the lane end fails validation. |
| `guardianCatchDistance` | `3` | Studs between guardian and carrier that counts as a catch. | 1 to 6. | 0 or negative fails validation. Too large catches from far; too small lets a carrier slip through. |
| `wakeTime` | `0.4` | Seconds between pickup and the guardian starting to move. | 0 to 2. | Negative fails validation. `0` gives no head start; large values let the carrier walk away. |
| `guardianSize` | `4` | Base width of the guardian body in studs; the head and home ring scale from it. | 3 to 6. | 0 or negative fails validation. Below 3 is hard to read at 60 studs; above 6 widens the ring toward the lane edge. |
| `guardianSpacing` | `1` | Studs between guardian homes when `guardianCount` is above 1. | 0 to 4. | Negative overlaps guardians; large spreads homes outside the lane. |
| `guardianMinGap` | `2` | Minimum speed gap over carry speed required by validation and tests. | 1 to 5. | Below 1 lets a guardian fail to gain on a carrier, so a chase cannot end. |
| `guardianReturnDistance` | `0.5` | Distance from home where a returning guardian goes back to sleep. | 0.25 to 2. | 0 or negative means it almost never sleeps; large makes it sleep early at a distance. |
| `guardianSafeLineZ` | `1` | Smallest Z a chasing guardian can reach near the safe line. | 0 to 3. | Negative lets a guardian cross the safe line; too large stops it short of the line. |
| `guardianClips` | `{ idle = "rbxassetid://75548162677739", wake = "rbxassetid://139503707780641", chase = "rbxassetid://98608705641126", strike = "rbxassetid://97699503611642", carry = "rbxassetid://108531676191817", run = "rbxassetid://99669465243878", celebrate = "rbxassetid://73169601368028" }` | One Animation asset id per clip role shared by all three R15 guardians (clip map). | One approved `rbxassetid://<digits>` per role in the clip table; see `docs/ANIMATION.md`. | Missing or empty role logs a wake/clip error and fails `tests/animation.spec.luau`; replacing an id with an unapproved or wrong asset breaks the clip map check. |

## Sound

The sound table is [`sounds.json`](sounds.json) and the full sound notes are in
[`SOUND.md`](SOUND.md). All seven moments (pack take, guardian wake, caught,
deposit, rebirth, upgrade, music) have an Approved id; music is a 40 s loop.

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `soundGroups` | `{ effects = { volume = 0.8 }, rewards = { volume = 0.8 }, music = { volume = 0.4 } }` | Volume of the three `SoundService` groups (Effects, Rewards, Music). Every moment volume multiplies its group volume. | Each volume 0 to 1 inside the group limit (effects and rewards 0.9, music 0.5). All three keys must exist. | Outside 0 to 1, or a missing group, fails `Rules.validateConfig`, `tests/sound.spec.luau` and `tools/sound_check.py`. |
| `soundDefaults` | `{ effects = 100, rewards = 100, music = 100 }` | Value each player sound control loads with when a save has no valid value. | Each 0 to 100. | Outside `soundMin` to `soundMax` fails `Rules.validateConfig`. |
| `soundMin` | `0` | Lowest value a player sound control can reach. | 0. | Any other value fails `Rules.validateConfig`; 0 must mean mute. |
| `soundMax` | `100` | Highest value a player sound control can reach (100 = config group volume). | 100. | Any other value fails `Rules.validateConfig`; above 100 would boost the group. |
| `soundStep` | `10` | Change per `-` or `+` tap in the SOUND panel. | Greater than 0. | 0 or negative fails `Rules.validateConfig`. |
| `hudSoundButtonWidth` | `96` | Width in pixels of the HUD SOUND button. | 80 to 120. | Too small clips the label; too wide covers the top info. |
| `hudSoundButtonHeight` | `44` | Height in pixels of the HUD SOUND button. | 44 to 56. | Below 44 is too small for a phone touch target. |
| `hudSoundButtonGap` | `8` | Pixels between the top row, the SOUND button and the panel. | 4 to 16. | Negative overlaps the button with the top bar. |
| `hudSoundPanelWidth` | `250` | Width in pixels of the sound settings panel. | 220 to 320; keep inside a 375 px wide phone. | Wider than the phone clips at the edges. |
| `hudSoundPanelPad` | `12` | Inner margin in pixels of the sound panel. | 8 to 20. | Too small touches the panel edge; too large shrinks the controls. |
| `hudSoundRowHeight` | `48` | Height in pixels of one sound row. | 44 to 56. | Below 44 breaks the touch target size. |
| `hudSoundRowGap` | `4` | Pixels between sound rows. | 0 to 12. | Negative overlaps rows. |
| `hudSoundLabelWidth` | `80` | Width in pixels of the group name label. | 64 to 100. | Too small clips "Rewards"; too large pushes the buttons out. |
| `hudSoundValueWidth` | `44` | Width in pixels of the 0 to 100 value label. | 36 to 56. | Too small clips "100". |
| `hudSoundStepWidth` | `44` | Width and height in pixels of the `-` and `+` buttons. | 44 to 52. | Below 44 is too small for a phone touch target. |
| `hudSoundSlotGap` | `4` | Pixels between the `-`, value and `+` controls. | 0 to 12. | Negative overlaps controls. |
| `hudSoundTextSize` | `14` | Text size in pixels in the sound panel and SOUND button. | 14 to 18. | Below 14 is hard to read on a phone. |

## Player movement and carries

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `walkSpeed` | `16` | Player speed in studs/s with empty hands. | 8 to 32. | 0 or negative fails validation. Too slow fails the first steal target; too fast makes the map feel tiny. |
| `carrySpeedFactor` | `0.8` | Multiplier on walk speed while carrying. | Greater than 0 and up to 1. | Outside (0, 1] fails validation. Low slows the carrier and can fail escape margin; `1` removes the carry penalty. |
| `pickupDistance` | `8` | Studs for the ProximityPrompt and the pickup check base. | 4 to 12. | 0 or negative fails validation. Too small is hard to use on a phone; too large picks up from across the lane. |
| `itemSize` | `4.2` | Base width of a box pack in studs; height and depth scale from it. | 3 to 6. | Below about 2.5 makes pack parts under 0.5 studs or too small at 60 studs; too large crowds the nest and camera. |
| `carryHeight` | `3` | Studs above the player root where the carried item floats. | 1 to 6. | Negative fails validation. Too low clips the body; too high floats above the head. |

## Times and saving

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `baseLockTime` | `60` | Seconds a plot stays reserved for its owner after they leave. | 0 to 300. | Negative fails validation. `0` gives no rejoin protection. |
| `sessionLength` | `900` | Seconds on the session clock; at zero the server saves everyone. | 120 to 3600. | 0 or negative fails validation. Very short saves often and resets the HUD clock; tests expect 900 default. |
| `saveInterval` | `60` | Seconds between autosaves. | 30 to 300. | 0 or negative fails validation. Too short hits DataStore limits; too long loses progress on a crash. |
| `timeSecondsPerMinute` | `60` | Seconds per minute used by the HUD session clock. | Keep 60. | Any other value makes the HUD clock read wrong. |
| `saveWaitSeconds` | `5` | Seconds a save waits for an earlier save to finish. | 1 to 15. | 0 skips the wait; negative behaves like 0. |
| `saveWaitStep` | `0.05` | Poll step while waiting for an earlier save. | 0.02 to 0.25. | 0 can loop forever while a save is running. |
| `saveAllDeadline` | `20` | Seconds `saveAll` waits before shutdown continues. | 5 to 30. | 0 skips waiting so saves may not finish on shutdown; large values hang shutdown. |
| `saveAllStep` | `0.1` | Poll step during `saveAll`. | 0.05 to 0.25. | 0 busy-loops. |

## HUD layout and display

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `hudPanelTransparency` | `0.15` | Background transparency of HUD panels (0 solid, 1 clear). | 0 to 0.6. | Above 0.6 unreadable over bright zones; outside 0 to 1 is invalid. |
| `hudPanelCorner` | `12` | Corner radius of HUD panel labels in pixels. | 0 to 24. | Negative or huge values clamp or look wrong. |
| `hudButtonCorner` | `14` | Corner radius of HUD buttons in pixels. | 0 to 28. | Negative or huge values clamp or look wrong. |
| `hudEdgeInset` | `12` | Pixel margin around the top info and save labels. | 8 to 24. | Too small touches screen edges; too large shrinks labels. |
| `hudTopHeight` | `48` | Pixel height of the top info and save labels. | 36 to 64. | Below 24 text is hard to read; very large covers the view. |
| `hudInfoWidthFraction` | `0.68` | Screen width fraction of the info label. | 0.5 to 0.75, and sum with `hudSaveWidthFraction` must stay at or below 1. | Sum above 1 overlaps the info and save labels. |
| `hudSaveWidthFraction` | `0.32` | Screen width fraction of the save status label. | 0.25 to 0.5, keeping the sum at or below 1. | Sum above 1 overlaps labels; too small cuts off save text. |
| `hudHintWidth` | `360` | Hint label width in pixels. | 300 to 500; keep within a 812 x 375 phone safe area. | Wider than the phone clips at the edges. |
| `hudHintHeight` | `36` | Hint label height in pixels. | 28 to 56. | Too small wraps text out of view. |
| `hudHintTopOffset` | `68` | Pixels from the top of the screen to the hint label (below the top bar). | 60 to 76; keep between the top bar and the notice and clear of SHOP and SOUND. | Higher sits in the play view; lower overlaps the top bar. |
| `hudCenter` | `0.5` | Screen centre fraction used to centre the hint and notice. | 0.5. | Any other value shifts the HUD off centre. |
| `hudNumberDecimals` | `1` | Decimals the one formatter keeps (then drops trailing zeros). | 0 to 3. | Negative or very high breaks the format string. |
| `numberStep` | `1000` | Step at which the formatter switches to a suffix. | Keep 1000. | Any other value makes K/M/B/T mean the wrong size. |
| `hudNumberSuffixes` | `{ "K", "M", "B", "T" }` | Suffixes for each 1000x step, in order. | Four short non-empty strings. | Missing or empty suffix prints a bare number; too few suffixes caps the display at T. |
| `hudTextSize` | `14` | Text size for every HUD label, button, slot and notice. | 14 to 18. | Below 14 fails the HUD check and is hard to read on a phone. |
| `hudSideButtonWidth` | `96` | Width of the left SHOP button. | 80 to 120. | Too small clips the label; too wide covers the top info. |
| `hudSideButtonHeight` | `44` | Height of the left SHOP and INDEX buttons, the SHOP BUY button and the INDEX page buttons. | 44 to 56. | Below 44 fails the 44 px touch target rule. |
| `hudIndexButtonX` | `40` | Pixels from the left to the INDEX button (below SHOP). | 40 to 60; keep clear of the readouts at x=144. | Too low overlaps the SHOP button edge; too high reaches the readouts. |
| `hudIndexButtonY` | `120` | Pixels from the top to the INDEX button. | 120 to 130; below SHOP (ends at 112) and above the thumbstick box (starts at screen y=195). | Lower overlaps SHOP; higher moves toward the thumbstick zone. |
| `hudReadoutLeftOffset` | `144` | Pixels from the left to the Speed and Cash readouts (right of the INDEX button, left of the hotbar). | 140 to 160. | Too low overlaps the INDEX button; too high reaches the hotbar at x=284. |
| `hudReadoutWidth` | `132` | Width of the Speed and Cash readouts. | 120 to 140 at defaults; keep the right edge left of the hotbar (x=284). | Too small clips `Speed: 12.8`; too wide overlaps the hotbar. |
| `hudReadoutHeight` | `28` | Height of one readout line. | 24 to 36. | Below 24 clips 14 px text. |
| `hudReadoutGap` | `4` | Pixels between the Speed and Cash lines. | 0 to 12. | Negative overlaps the lines. |
| `hudReadoutTopOffset` | `120` | Pixels from the top to the Speed line; Cash sits below it. | 112 to 130; keep the pair above the thumbstick keep-out box. | Lower overlaps the thumbstick zone; higher crowds the SHOP button. |
| `hudUnitsLeftOffset` | `284` | Pixels from the left to the `UNITS n/6` readout (right of Speed and Cash, left of the right buttons). | 284 to 300. | Too low overlaps the readouts; too high reaches the right buttons. |
| `hudUnitsTopOffset` | `120` | Pixels from the top to the `UNITS n/6` readout. | 104 to 130. | Lower overlaps the hint; higher moves toward the thumbstick keep-out. |
| `hudUnitsWidth` | `132` | Width of the `UNITS n/6` readout. | 110 to 150. | Too small clips `UNITS 6/6`. |
| `hudUnitsHeight` | `28` | Height of the `UNITS n/6` readout. | 24 to 36. | Below 24 clips 14 px text. |
| `hudIncomeLeftOffset` / `hudIncomeTopOffset` | `420` / `120` | Pixels from the left and top to the `INCOME n/s` readout, right of `UNITS n/6`. | Left 420 to 480 so the right edge stays left of the SOUND panel (x=550) and right buttons; top 120. | Too low overlaps `UnitsLabel`; too high reaches the SOUND panel or right buttons. |
| `hudIncomeWidth` / `hudIncomeHeight` | `120` / `28` | Size of the `INCOME n/s` readout. | Width 110 to 120, height 24 to 36. | Too narrow clips `INCOME 16/s`; taller than 28 moves into the Cash line. |
| `hudUnitsButtonX` / `hudUnitsButtonY` | `166` / `184` | Pixel position of the `UNITS` button (96 x 44) on the left side. | X 162 or more (right of the thumbstick keep-out), Y 180 or more (below Cash). | Lower X or Y overlaps the thumbstick keep-out box or the Cash/UNITS readouts; `tests/units_panel.spec.luau` fails. |
| `hudUnitsPanelWidth` / `hudUnitsPanelHeight` | `260` / `220` | Size of the UNITS panel (hidden by default, right side under SOUND). | 260 wide like INDEX; height fits pad, title, 4 rows, footer and 44 px buttons. | Too small pushes the footer or buttons out of the panel; too tall leaves the 375 px safe area. |
| `hudUnitsPanelTopOffset` | `120` | Pixels from the top to the UNITS panel (right side, 12 px from right). | 120 to 135 so panel bottom stays inside 375. | Higher leaves the safe area. |
| `hudUnitsPanelPad` | `12` | Inner margin of the UNITS panel. | 8 to 20. | Too small touches the edge; too large shrinks the rows. |
| `hudUnitsTitleHeight` / `hudUnitsTitleGap` | `24` / `4` | Height of the `UNITS` title line and gap to the first row. | 22 to 32 and 0 to 12. | Below 22 clips 14 px text; negative gap overlaps the title. |
| `hudUnitsPageSize` | `4` | Unit rows per page in the UNITS panel. | 1 to 6; more rows need a taller `hudUnitsPanelHeight`. | More rows than fit push the footer and page buttons out of the panel. |
| `hudUnitsRowHeight` / `hudUnitsRowGap` | `22` / `2` | Height of one unit row and gap between rows. | 20 to 30 and 0 to 8. | Below 20 clips 14 px text; negative gap overlaps rows. |
| `hudUnitsChipWidth` / `hudUnitsChipHeight` / `hudUnitsChipGap` | `12` / `14` / `6` | Size of the colour chip and gap to the row text. | Chip 10 to 16 wide, 12 to 18 tall; gap 4 to 10. | Too small is hard to see; too wide leaves less room for the name. |
| `hudUnitsFooterGap` / `hudUnitsFooterHeight` | `2` / `22` | Gap above the footer line and its height. | Gap 0 to 8, height 20 to 30. | Below 20 clips 14 px text. |
| `hudUnitsButtonGap` | `12` | Pixels between the `PREV` and `NEXT` buttons. | 0 to 20. | Negative overlaps the buttons; large shrinks them below 44 px. |
| `hudHotbarSlots` | `5` | Number of numbered hotbar slots. | 3 to 5; a carried pack locks into the slot that matches its zone index (1 to `zoneCount`). | Fewer slots than zones hides a carried zone pack; more than 5 crowds the bottom centre. |
| `hudHotbarSlotSize` | `44` | Width and height of one hotbar slot. | 44 to 56. | Below 44 fails the touch target rule. |
| `hudHotbarSlotGap` | `6` | Pixels between hotbar slots. | 4 to 12. | Negative overlaps slots. |
| `hudHotbarBottomOffset` | `12` | Pixels from the bottom of the screen to the hotbar. | 8 to 20. | Too low clips at the edge; too high leaves the thumb area. |
| `hudHotbarNameOffset` | `18` | Pixels from the top of a slot to its pack name label. | 16 to 24. | Below 16 overlaps the slot number; too high clips the name. |
| `hudRightButtonSize` | `56` | Width and height of each right-side square-round button. | 44 to 64. | Below 44 fails the touch target rule; above 64 crowds the lane view. |
| `hudRightButtonGap` | `8` | Pixels between the three right-side buttons. | 4 to 16. | Negative overlaps buttons. |
| `hudRightButtonTopOffset` | `120` | Pixels from the top to the right-side button row. | 120 to 140; must stay below the SOUND button (ends at 112) and above the jump box. | Lower overlaps SOUND; higher lowers the row toward the jump box. |
| `hudNoticeWidth` | `300` | Width of the centre notice line. | 240 to 360; keep clear of the right button row. | Too wide overlaps the right buttons. |
| `hudNoticeHeight` | `36` | Height of the centre notice line. | 32 to 48. | Below 32 clips 14 px text. |
| `hudNoticeHoldSeconds` | `1.4` | Seconds the notice stays fully visible. | 0.8 to 2.5. | Too short cannot be read; too long nags. |
| `hudNoticeFadeSeconds` | `0.35` | Seconds for the fade in and fade out. | 0.2 to 0.6. | 0 pops and 1 hides the text; too long feels slow. |
| `hudShopPanelWidth` | `230` | Width of the SHOP upgrade panel. | 200 to 300; keep the BUY label readable. | Too small clips `BUY 2.4M`; wider covers the play view. |
| `hudShopPanelHeight` | `170` | Height of the SHOP panel. | Must fit pad, title, rows and BUY: 162 to 220 at defaults. | Too small clips the BUY button outside the panel; too tall covers play. |
| `hudShopPanelPad` | `12` | Inner margin of the SHOP panel. | 8 to 20. | Too small touches the edge; too large shrinks the rows. |
| `hudShopTitleHeight` | `24` | Height of the SHOP title line. | 22 to 32. | Below 22 clips 14 px text. |
| `hudShopTitleGap` | `4` | Pixels between the title and the first upgrade row. | 0 to 12. | Negative overlaps the title. |
| `hudShopRowCount` | `3` | Number of upcoming upgrade rows listed. | 1 to 5. | More rows need a taller `hudShopPanelHeight` or they cover BUY. |
| `hudShopRowHeight` | `22` | Height of one upgrade row. | 20 to 30. | Below 20 clips 14 px text. |
| `hudShopRowGap` | `2` | Pixels between upgrade rows. | 0 to 8. | Negative overlaps rows. |
| `hudShopPanelTopOffset` | `120` | Pixels from the top to the SHOP panel. | 116 to 140; below the SHOP button (ends at 112). | Lower overlaps the SHOP button. |
| `hudIndexPanelWidth` | `260` | Width of the INDEX panel. | 240 to 300; keep the BUY-style row text readable. | Too small clips `Zone 3  God of High School`; wider covers the play view or the hotbar. |
| `hudIndexPanelHeight` | `196` | Height of the INDEX panel. | Must fit pad, title, rows and page buttons: 186 to 200. | Too small pushes the page buttons outside the panel; too tall leaves the 375 px safe area at y=172. |
| `hudIndexPanelTopOffset` | `172` | Pixels from the top to the INDEX panel (below the INDEX button, ends at 164). | 172 to 179 so panel top + height stays inside 375. | Lower overlaps the INDEX button; higher leaves the 375 px safe area. |
| `hudIndexPanelPad` | `12` | Inner margin of the INDEX panel. | 8 to 20. | Too small touches the edge; too large shrinks the rows. |
| `hudIndexTitleHeight` | `24` | Height of the INDEX title line (`INDEX 1/2`). | 22 to 32. | Below 22 clips 14 px text. |
| `hudIndexTitleGap` | `4` | Pixels between the INDEX title and the first row. | 0 to 12. | Negative overlaps the title. |
| `hudIndexPageSize` | `4` | Rows shown per INDEX page. | 1 to 6; more rows need a taller `hudIndexPanelHeight`. | More rows than fit push the page buttons outside the panel; with 6 packs and 4 rows there are 2 pages. |
| `hudIndexRowHeight` | `22` | Height of one INDEX row. | 20 to 30. | Below 20 clips 14 px text. |
| `hudIndexRowGap` | `2` | Pixels between INDEX rows. | 0 to 8. | Negative overlaps rows. |
| `hudIndexPageGap` | `6` | Pixels between the last row and the page buttons. | 0 to 12. | Negative overlaps rows; large pushes buttons out of the panel. |
| `hudIndexButtonGap` | `12` | Pixels between the PREV and NEXT buttons. | 0 to 20. | Negative overlaps the buttons; large shrinks them below 44 px. |
| `hudSpeedRefreshSeconds` | `0.25` | Seconds between Speed readout polls of the humanoid WalkSpeed. | 0.1 to 0.5. | Too small polls every frame; too large the readout lags. |
| `hudKeepoutThumbstick` | `{ x = 12, y = 12, width = 150, height = 168 }` | Bottom-left box kept clear for the Roblox thumbstick (offsets from the bottom-left corner). | At least 150 x 150; keep visible widgets outside it. | Any visible widget inside it fails the HUD check and covers the thumbstick on a phone. |
| `hudKeepoutJump` | `{ x = 12, y = 12, width = 130, height = 95 }` | Bottom-right box kept clear for the Roblox jump button (offsets from the bottom-right corner). | At least 120 x 90; keep visible widgets outside it. | Any visible widget inside it fails the HUD check and covers the jump button on a phone. |
| `hudColors` | `{ panel = rgb(24,28,40), text = rgb(255,255,255), accent = rgb(120,220,255), blue = rgb(44,104,190), blueDark = rgb(38,58,96), green = rgb(36,120,80), purple = rgb(120,64,170), red = rgb(184,44,44), slotEmpty = rgb(24,28,40), slotLocked = rgb(44,104,190), dim = rgb(150,160,180) }` | Every HUD colour: navy glass panel, white text, cyan accent, blue, green, purple and red buttons, empty and locked hotbar slots, dim colour for unfound INDEX rows. | Text on each background must be at least 4.5:1; white on blue 5.47:1, on green 5.42:1, on purple 6.75:1, on red 6.10:1, on navy 16.9:1; cyan on navy 10.91:1; dim on navy 6.46:1. | A colour pair under 4.5:1 fails `tests/hud.spec.luau` and `tests/index.spec.luau`. |
| `hudText` | table of every HUD string and `%s` template | All HUD words: top info, save prefix, hints, Speed, Cash and Units templates (`units = "UNITS %s/%s"`, `income = "INCOME %s/s"`), SHOP panel words, UNITS panel words (`unitsButton`, `unitsTitle`, `unitsRow`, `unitsFooter`, `unitsEmpty`, `unitsPrev`, `unitsNext`), INDEX words (`index`, `indexTitle`, `indexRow`, `indexHidden`, `indexPrev`, `indexNext`), button labels, notice lines, SOUND panel words. | Non-empty strings; templates use `%s` only, filled with `Format.number` output or config text. | Missing text shows blank; a numeric format specifier in the client fails the HUD check. The steal and caught notices must differ. `indexHidden` is the only text an unfound pack shows. |

## Rules and targets

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `allowPvp` | `false` | PvP switch. This template has no PvP code. | Must stay `false`. | Any other value fails `Rules.validateConfig` and breaks the no PvP rule. |
| `partBudget` | `3000` | Maximum part count for the planned world. | At or above `Rules.estimatedPartCount(config)` (113 at defaults: base, 2 walls, safe line, spawn, 35 plot parts, 6 per zone, 12 ring parts per guardian, 2 lane end caps, 4 base corner blocks and 13 clutter parts; the three R15 guardian rigs add 77 parts at run time for 190 total). | Lower than the estimate or the place check count fails the gate. A higher value lets the map grow without checking real part cost. |
| `firstStealTarget` | `60` | Seconds target for the first steal run (run to first nest and carry back). | 10 to 60, and above `Rules.firstStealSeconds(config)` (about 4.7 s at defaults). | At or below `firstStealSeconds` fails the rules test. |
