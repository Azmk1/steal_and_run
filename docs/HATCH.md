# HATCH.md — packs become characters

A deposited pack now hatches instead of only paying coins. Stand on your own
plot with a pack; the deposit starts an **8 second hatch** on your plot pad.
When the timer ends, one walking **unit** appears, stands up and wanders inside
your plot. Each unit pays coins per second to its owner for as long as you own
it. Units are saved with player data and stay through rebirth. A pack still
pays its one-time coin price and its item income exactly as before.

All numbers live in `config.luau`. This file names every one with its default.

## The loop

1. Take a pack from a zone nest. The pack index marks it found (unchanged).
2. Carry it home and step into **your own plot**. The deposit check in
   `Items.deposit` requires `Plots.getIndex(player) == Plots.plotIndexAtPosition(root.Position)`,
   so a pack dropped or lost on another plot never starts a hatch.
3. The deposit hook in `init.server.luau` runs, in order: `Economy.deposit`
   (coins + item count), `Hatch.start`, the deposit VFX, the deposit sound and
   the guardian release.
4. `Hatch.start` checks ownership again (`Plots.getOwner(plotIndex) == player`)
   and starts a hatch job through `HatchCore.startHatch`. The pack box sits on
   the pad, a timer label counts down above it and a ring of code parts fills
   around it one part at a time.
5. `hatchRipSeconds` before the end the pack **rips**: its parts tween apart,
   `VFX.hatchRip` plays and the `hatchRipSound` cue plays.
6. At the end the pack **bursts**: `VFX.hatchBurst`, the `hatchBurstSound` cue,
   the pack and ring are destroyed, one unit is added to `PlayerData` and, if
   the plot has fewer than `hatchMaxRigsPerPlot` rigs, a standard R15 unit rig
   appears at the pad. It rises into standing over `hatchUnitStandSeconds`, then
   walks inside the owner's plot only.
7. The unit pays `incomePerSecond` for its variant. The deposit's coins, the
   item income and the unit income all show in the HUD `Income` attribute.

The hatch is server-side only. The client adds one readout, `UNITS n/6`.

## Variants

Three variants live in `config.units`. Names are plain-text manhwa titles
only: no cover art, no character likeness, no logos. Each unit is Roblox's
standard R15 body (cloned from `ServerStorage.GuardianR15`) tinted to the
variant colour, plus the variant's own box-part accessories from
`config.units[i].accessories` (applied by `src/shared/UnitLook.luau`). No body
part is added, resized or replaced, and the guardian accessories in the
template are removed at spawn. The R15 facing gate (`tests/rig.spec.luau`)
still covers the template, and `tests/hatch.spec.luau` and
`tests/units.spec.luau` run the R15 rules per variant.

| id | name | colour (rgb) | income per second |
| --- | --- | --- | --- |
| `shadow` | Solo Leveling | 90, 40, 160 | 2 |
| `noble` | Noblesse | 128, 18, 30 | 4 |
| `tower` | Tower of God | 0, 70, 60 | 7 |

Rule: a pack from **zone N** hatches variant `((N - 1) % #units) + 1`. Zone 1
packs hatch `shadow`, zone 2 `noble`, zone 3 `tower`. With 3 zones every
variant is reachable from the start and later zones pay more, matching their
higher risk. `Rules.unitVariantForZone` holds that rule.

Colours must stay visible on every plot floor colour and distinct from each
other: `tests/hatch.spec.luau` checks at least 3:1 against all four plot floor
colours and a colour distance of 90 or more between variants.

## Unit looks (accessories only)

A unit looks like its character at a glance from the default camera because
the whole 15-part R15 body takes the variant colour, and each variant adds a
few box-part accessories for silhouette. Every accessory lives in
`config.units[i].accessories` and is built by `UnitLook.apply`: one plain `Part`
(`Shape = Block`, `SmoothPlastic`, `Transparency = 0`), placed at the weld
part's position plus `offset`, put in the rig's `Accessories` folder and held by
a `WeldConstraint` (`Part0` = body part, `Part1` = accessory). Nothing is
hardcoded in `Hatch.luau`.

Each accessory entry has: `name` (unique in the variant, never an R15 body part
name), `weldTo` (one of the 15 R15 body parts), `size` (`x, y, z` studs, at
least 0.5 on every axis), `offset` (`x, y, z` studs from the weld part centre;
the rig faces `-Z`, `+Y` is up, `-X` is the rig's left) and `color` (rgb).

| Variant | Body colour | Headgear or hair | Torso piece | Small detail | Parts |
| --- | --- | --- | --- | --- | --- |
| `shadow` | rgb(90, 40, 160) | `HairTop`, `HairFringe` on `Head` (dark violet) | `Cape` on `UpperTorso` (deep purple) plus bright `CoatLeft` / `CoatRight` lapels | `Belt` and gold `Buckle` on `LowerTorso` | 7 |
| `noble` | rgb(128, 18, 30) | gold `CrownBand` with `CrownSpikeLeft` / `CrownSpikeRight` on `Head` | dark crimson `Mantle` on `UpperTorso` plus `CoatTail` on `LowerTorso` | gold `Brooch` on `UpperTorso` | 6 |
| `tower` | rgb(0, 70, 60) | pale teal `Headband` on `Head` | bright teal `ChestPlate` on `UpperTorso` | silver `Blade` with dark `Hilt` on the back (`UpperTorso`) | 4 |

Limits (checked by `Rules.validateConfig` and `tests/units.spec.luau`):

- 1 to 10 accessories per variant; the rig gate allows 10 accessory Parts max.
- Every accessory is at least 0.5 studs on every axis and welds to one of the
  15 R15 body parts.
- An accessory name must not be a standard R15 body part name and must be
  unique inside the variant.
- The 15 body parts stay the Roblox R15 mesh body: same size, same position,
  same joints. Only their colour changes.
- A look needs hair or headgear (`Head`, `offset.y` 0.3 or more), a torso piece
  (`UpperTorso` or `LowerTorso`, longest side 1.5 or more) and one small detail
  (longest side 0.75 or less).
- Accessories are destroyed with the unit model on leave, release, rebirth
  cleanup and over-cap cleanup (`Hatch.clearPlot` calls `model:Destroy()`), so
  nothing leaks: the spec runs 20 spawn/despawn cycles and checks the part
  count returns to 0.

Walk behaviour is unchanged: a new unit stands up over `hatchUnitStandSeconds`,
then walks in throttled steps inside the owner's plot only.

## UNITS panel and income readout

The `UNITS` button (96 x 44, left side at x=166, y=184) opens the UNITS panel: a
navy glass list of every unit you own, one row per unit in `config.units` order,
with a small colour chip, the plain-text variant name and its income per second
(for example `Solo Leveling  +2/s`). It is 260 wide, shows `hudUnitsPageSize` (4)
rows per page with `PREV` and `NEXT` (112 x 44), and its footer line shows the
total unit income per second and `Rigs n/6` (`Total 26/s | Rigs 6/6` at six
units). `n` is the rigged count (`Rules.rigCountForUnits`), so units over the
cap still raise the total but not `n`.

- **Empty state:** with no units the row area shows one plain-text line,
  `Take a pack from a zone and drop it on your plot.` The footer still shows
  `Total 0/s | Rigs 0/6`. No blank panel.
- **Data:** the panel reads only server data. `RequestUnits` fires once when the
  panel opens; the server answers with `UnitsList` (units per variant, known ids
  only, through `Rules.unitsForSave`). The server also sends `UnitsList` on load
  and each time `PlayerData.addUnit` adds a unit. No remote runs per frame and
  no client data is trusted; `RequestUnits` is rate-limited per player (0.2 s).
- **Shared logic:** `src/shared/UnitPanel.luau` holds the row list, page count
  and clamp, footer and total income; the client and `tests/units_panel.spec.luau`
  call the same functions. All numbers go through `Format.number`.
- **Income readout:** `IncomeLabel` in the HUD readout row shows total unit
  income per second (`INCOME 16/s`), the same number as the panel footer. It fits
  beside `UNITS n/6` at 14 px and clear of the thumbstick box, so both stay.
- **Position:** the panel opens on the right side under SOUND (x=540, 120 px from
  top) so it never covers the left readouts or its own `UNITS` button. The button
  cannot sit directly under `INDEX` at x=40 because the thumbstick keep-out box
  starts at y=195; it sits at x=166, y=184, clear of the keep-out, the Speed,
  Cash and Units readouts and the SOUND panel.

## Every hatch number (defaults and safe range)

| Setting | Default | What it does | Safe range | What breaks outside it |
| --- | --- | --- | --- | --- |
| `hatchTime` | `8` | Seconds a deposited pack takes to hatch. | 2 to 30. | 0 or less fails `Rules.validateConfig`. Very short removes the visible timer; very long makes the plot feel dead. `tests/hatch.spec.luau` pins the default to 8. |
| `hatchRipSeconds` | `0.6` | Seconds before the end when the pack rips. | 0 to `hatchTime`. | At or past `hatchTime` fails validation. `0` fires the rip on the same tick as the burst. |
| `hatchLabel` | `"HATCH %s"` | Timer text above the pack; `%s` is seconds left. | A string with one `%s`. | Missing `%s` fails validation. |
| `hatchLabelTextSize` | `14` | Text size of the timer label in pixels. | 14 to 20. | Below 14 is hard to read on a phone. |
| `hatchLabelWidth` | `5` | Billboard width scale of the timer label in studs. | 3 to 8. | Too narrow clips `HATCH 8`. |
| `hatchLabelHeight` | `3.5` | Studs above the pack for the timer label. | 2 to 6. | Too low hides behind the pack. |
| `hatchRingSegments` | `12` | Ring blocks around the pad; they light from 0 to 12. | Whole number 4 to 24. | Not a whole number or below 4 fails validation. |
| `hatchRingRadius` | `3.2` | Ring radius in studs from the pad centre. | 2 to 5. | Too small clips the pack; too large crosses the plot edge on small plots. |
| `hatchRingBlock` | `0.7` | Ring block length in studs. | 0.5 to 1.5. | Below 0.5 is too thin to see. |
| `hatchRingHeight` | `0.3` | Ring block height in studs. | 0.2 to 0.6. | Too low is hard to see from the play camera. |
| `hatchRingThickness` | `0.25` | Ring block depth in studs. | 0.2 to 0.6. | Too thin flickers at distance. |
| `hatchRipSound` | `"packTake"` | Existing sound moment for the rip. `""` skips the cue. | A moment in `config.sounds`, or `""`. | An unknown moment fails validation. Empty or missing id plays nothing, logs once and carries on. |
| `hatchBurstSound` | `"deposit"` | Existing sound moment for the burst. `""` skips the cue. | A moment in `config.sounds`, or `""`. | Same as the rip cue. |
| `hatchRipOpen` | `0.8` | Studs each pack part moves out when the pack rips. | 0.3 to 2. | Too large flies off the pad; 0 gives no rip motion. |
| `hatchMaxRigsPerPlot` | `6` | Walking unit rigs allowed on one plot. Extra units still pay income but get no rig. | Whole number 0 to 12; 6 is the HUD target. | Fractional or negative fails validation. More rigs cost more parts and frame time. |
| `hatchUnitWalkSpeed` | `6` | Unit walk speed in studs/s. | 2 to 12. | 0 or less fails validation. Too fast looks like sliding; very slow looks frozen. |
| `hatchUnitWalkStep` | `0.3` | Seconds between walking AI steps. The loop is throttled, never per frame. | 0.15 to 0.5. | 0 or less fails validation. Too small becomes a per-frame walk; too large jumps the unit. |
| `hatchUnitPauseMin` | `1.0` | Shortest stand-still pause between walks in seconds. | 0.2 to 3. | Above `hatchUnitPauseMax` fails validation. |
| `hatchUnitPauseMax` | `2.5` | Longest stand-still pause between walks in seconds. | `hatchUnitPauseMin` to 6. | Below `hatchUnitPauseMin` fails validation. |
| `hatchUnitMargin` | `2` | Studs kept inside the plot edge while walking. | 0.5 to `plotSize.x / 2` and `plotSize.z / 2`. | 0 lets a unit walk across the border onto a neighbour plot or the lane. |
| `hatchUnitSpread` | `2` | Studs between units lined up at the pad. | 1 to 4. | Units overlap at spawn when too small. |
| `hatchUnitStandSeconds` | `0.8` | Seconds a new unit rises into standing before it walks. | 0.2 to 2. | 0 pops straight into walking. |
| `hatchUnitStandRise` | `0.6` | Studs the unit rises from the pad while standing up. | 0.1 to 1.5. | Too large sinks the body into the floor at spawn. |
| `hudUnitsButtonX` / `hudUnitsButtonY` | `166` / `184` | Pixel position of the `UNITS` button (96 x 44). | Keep x at or above 162 and y at or above 180, clear of the thumbstick keep-out box and the Cash readout. | Lower x or y overlaps the thumbstick keep-out or the readouts; `tests/units_panel.spec.luau` fails. |
| `hudUnitsPanelWidth` / `hudUnitsPanelHeight` | `260` / `220` | Size of the UNITS panel in pixels. | 260 wide like INDEX; height must fit pad, title, 4 rows, footer and 44 px buttons. | Too small pushes buttons out of the panel; too tall leaves the 375 px safe area. |
| `hudUnitsPanelTopOffset` | `120` | Pixels from the top to the UNITS panel (right side, 12 px from right). | 120 to 135 so panel bottom stays inside 375. | Higher leaves the safe area. |
| `hudUnitsPageSize` | `4` | Unit rows shown per page. | 1 to 6; more rows need a taller `hudUnitsPanelHeight`. | More rows than fit push the footer and buttons out of the panel. |
| `units` | 3 entries, see table above | Unit variants. Each has a stable `id`, plain-text `name`, rgb `color` and `incomePerSecond`. | One or more; unique non-empty ids; non-empty names; income 0 or more. | Duplicate or empty id, empty name, bad colour or negative income fails validation. Renaming an id drops old saved counts on load. |
| `hudUnitsLeftOffset` | `284` | Pixels from the left to the `UNITS n/6` readout. | 284 to 300 (right of the readouts, left of the right buttons). | Too low overlaps the Cash readout; too high reaches the right buttons. |
| `hudUnitsTopOffset` | `120` | Pixels from the top to the `UNITS n/6` readout. | 104 to 130. | Lower overlaps the hint; higher moves toward the thumbstick keep-out. |
| `hudUnitsWidth` | `132` | Width of the `UNITS n/6` readout. | 110 to 150. | Too small clips `UNITS 6/6`. |
| `hudUnitsHeight` | `28` | Height of the `UNITS n/6` readout. | 24 to 36. | Below 24 clips 14 px text. |
| `hudText.units` | `"UNITS %s/%s"` | Readout template: units shown, then the cap. | Non-empty template with two `%s`. | Missing text shows blank; a numeric format specifier in the client fails the HUD check. |

`n` in `UNITS n/6` is the number of **rigged** units on the plot: the player's
total units capped at `hatchMaxRigsPerPlot`. Units over the cap still pay, so
the income line keeps rising while the readout holds at `6/6`.

## Cap

- `Rules.rigCountForUnits(config, units)` = `min(total units, hatchMaxRigsPerPlot)`.
- `Rules.unitRigVariants(config, units)` lists at most 6 variant ids in
  `config.units` order; those get rigs.
- `PlayerData.addUnit` always adds the unit to the saved count, so every unit
  pays `incomePerSecond` through `Rules.unitIncomePerSecond`.
- `HatchCore.addUnit` returns `false` over the cap, so no rig is spawned. No
  rig is ever created for the extra units, on hatch or on rejoin.

## Saved data and old saves

`PlayerData` saves `state.units`, a map of variant id to whole count, for
example `{ shadow = 2, tower = 1 }`.

- **Save version 3** adds `units`. `SAVE_VERSION` in `PlayerData.luau` is 3.
- **Normalize rule:** `Rules.normalizeUnits(config, raw)` keeps only ids that
  exist in `config.units`, drops unknown or removed variants, floors counts and
  drops zero, negative and non-number values. `nil` or a wrong type gives `{}`.
  The same rule runs on load, and `Rules.unitsForSave` filters on save.
- **Old saves:** a version 1 save (no `foundPacks`, no `units`) and a version 2
  save (found packs, no `units`) both load with no units. Nothing is lost and
  the next save writes the record as version 3 with `foundPacks` and `units`.
- **Pending hatches are not saved.** A hatch job lives in server memory for 8
  seconds. If a player leaves or releases the plot mid-hatch, the hatch is
  cleared and that unit is not granted; the pack's coins and item count were
  already paid at deposit.

## Rebirth keeps units

**Units survive rebirth.** Rebirth clears deposited item counts and resets the
item side of income; the units are the reward for the time already spent, so
they stay as your collection of characters on the plot.

- `Rules.rebirth` returns only coins, items and rebirths.
- `Economy.rebirth` copies only those three fields; `state.units` is untouched.
- `Rules.incomePerSecond` adds unit income to item income and then applies the
  rebirth multiplier and the upgrade bonus, so units keep paying and still grow
  after each rebirth.

`tests/hatch.spec.luau` checks: units before rebirth equal units after, and unit
income after one rebirth carries the 1.5x multiplier.

## Rigs, leaving, respawn and no leaks

- `HatchCore` (pure, in `src/shared/HatchCore.luau`) owns the ledger: pending
  hatch jobs per plot and the variant ids of rigs that exist per plot.
- `Hatch.luau` owns the Roblox instances: `Workspace.World.Hatches` for packs,
  labels and rings, `Workspace.World.Units` for walking R15 rigs.
- On **leave** (`Players.PlayerRemoving`) or **plot release**, `Hatch.clearPlot`
  destroys every rig and hatch on that plot and empties its ledger entry.
- On **claim** and **join**, `Hatch.sync` calls `HatchCore.syncUnits` with the
  player's saved units and spawns a rig for each newly added variant.
- On **respawn** (`CharacterAdded`), `Hatch.sync` runs again: rigs already on
  the plot count toward the target, so nothing is duplicated. Another player
  cannot claim a plot whose rigs exist: rigs are cleared before the plot is
  reserved on leave.
- If the unit rig template or its Humanoid or root is missing, `Hatch` warns
  once and the unit still counts and pays; no error is thrown.

## Movement AI

Walking is throttled like the guardian state machine, but with a fixed step:
the `Heartbeat` handler accumulates time and runs `updateUnits` only when the
accumulator reaches `hatchUnitWalkStep` (0.3 s). Each step moves every unit
toward a random target inside its owner's plot by at most
`hatchUnitWalkSpeed * elapsed`. The target is picked inside
`plotCentre ± (plotSize / 2 - hatchUnitMargin)`, so it is always inside the
owner's plot, never on another plot or the lane. On arrival the unit pauses for
a random time between `hatchUnitPauseMin` and `hatchUnitPauseMax`, then picks
a new target. Rigs use `PivotTo` with the root anchored; the standard R15
joints carry the limbs.

## VFX and sound cues

The hatch reuses the existing tables; it adds no asset ids:

| Moment | VFX | Sound | Budget |
| --- | --- | --- | --- |
| Rip (`hatchRipSeconds` before the end) | `VFX.hatchRip`: gold core, 4 gold shards, 8 sparks | `hatchRipSound` = `packTake` | 5 parts, 1 emitter, 0 lights, 0.4 s |
| Burst (timer end) | `VFX.hatchBurst`: gold ring, core, 3 gold shards, 14 sparks | `hatchBurstSound` = `deposit` | 8 parts, 1 emitter, 0 lights, 0.45 s |

Both effects tween, destroy their folder when the tween ends and never fill
the screen. If a cue's moment is missing or its id is empty, `playCue` skips
that cue, the sound controller logs once and nothing errors.

## How to change the hatch time

1. Edit `config.luau`: `hatchTime = 8` (try 5 or 12).
2. Keep `hatchRipSeconds` smaller than `hatchTime`; the rip fires at
   `hatchTime - hatchRipSeconds`.
3. Run `python scripts/verify.py`. The timing check in
   `tests/hatch.spec.luau` follows `config.hatchTime`; its default check pins
   `hatchTime == 8`, so update that default check only if 8 is no longer the
   intended default.

## How to restyle one unit

1. Open `config.luau` and find the variant in `config.units` (for example
   `id = "shadow"`). Its look is the `accessories` list right under it.
2. Edit an entry or add a new one:
   `{ name = "Scarf", weldTo = "UpperTorso", size = { x = 1.8, y = 0.5, z = 0.5 }, offset = { x = 0, y = 0.5, z = -0.6 }, color = { r = 220, g = 60, b = 90 } }`.
3. Keep 1 to 10 accessories, every side 0.5 studs or more, `weldTo` one of the
   15 R15 body parts, and the name unique and not an R15 body part name.
4. Keep at least one hair or headgear part, one torso piece and one small
   detail, so `tests/units.spec.luau` finds all three roles.
5. Snap to the 0.5 stud grid where you can: R15 bodies and limbs are whole or
   half studs, so accessories sit cleanly and are less likely to clip in the
   walk. The rig faces `-Z`; the front of the torso is `z = -0.5` and the back
   is `z = +0.5`.
6. Change `color` on the variant only if you also keep 3:1 contrast against
   every plot floor and 90 RGB distance from the other variants.
7. Run `python scripts/verify.py`. The `unit looks checks` step builds all
   three rigs and checks welds, sizes, colours and the 20-cycle leak count.
8. Open `build/game.rbxl` in Studio (or test on a phone) to check the look at
   the default camera distance and that nothing clips while the unit walks.

## How to add a unit variant

1. Add one row to `config.units` in `config.luau`: a unique stable `id`, a
   plain-text `name`, a `color`, an `incomePerSecond`, and an `accessories`
   list of 1 to 10 entries (`name`, `weldTo`, `size`, `offset`, `color`). Copy
   an existing variant's list as the starting point, then change the names,
   colours and offsets so the new look is its own character. Use a unique,
   stable `id`: it is the saved key, so never rename it later without a save
   migration. Keep the name plain text only; no cover art or likeness.
2. Pick a body colour that is at least 3:1 against every plot floor colour and
   at least 90 RGB distance from the other unit colours; the hatch spec enforces
   both. Give the accessories a different set of names and colours and a
   different silhouette from the other variants; the units spec enforces it.
3. Zone-to-variant mapping is `((zone - 1) % #units) + 1`, so adding a fourth
   variant changes which variant each zone hatches. Check `docs/HATCH.md`, the
   variant table in `tests/hatch.spec.luau` (zone 1 shadow, zone 2 noble, zone 3
   tower) and the `#config.units == 3` checks in `tests/hatch.spec.luau` and
   `tests/units.spec.luau`.
4. Run `python scripts/verify.py`. The R15 facing check runs once per variant
   from `assets/GuardianR15.rbxm`; no new rig asset is needed.

## Checks

```sh
lune run tests/hatch.spec.luau
lune run tests/hud.spec.luau
lune run tests/index.spec.luau
python scripts/verify.py
```

`tests/hatch.spec.luau` checks: 3 variants with distinct colours and incomes,
zone-to-variant mapping, hatch only on an own-plot deposit, 8 s timing with one
rip and one burst, timer label and ring maths, unit income per variant including
rebirth and upgrade multiplier, normalize rule and save version 3 with old
saves, the 6-rig cap with extra units still paying, rig count on leave, rejoin
and respawn, throttled walking and in-plot targets, the R15 facing rules for
every variant, sound/VFX cue skipping, the HUD `UNITS n/6` readout, units kept
through rebirth, and config validation.

`tests/units_panel.spec.luau` checks: the UNITS button (96 x 44), the UNITS
panel (260 wide, 4 rows per page, PREV/NEXT 112 x 44, title UNITS, footer with
total unit income and rigs n/6), every widget inside 812 x 375 and its panel,
the button clear of the keep-outs, the SOUND panel, the Speed/Cash/Units/Income
readouts and every visible widget, page count for 0/1/4/5/6 units, 14 px rows
and 4.5:1 contrast, chip colours, the footer equal to the sum of unit incomes,
the empty state with 0 units, the income readout, and the UnitsList data flow.

`tests/units.spec.luau` checks: every variant has 1 to 10 accessories with a
weld target, size 0.5+ studs, offset and colour, plus hair or headgear, a torso
piece and one small detail; every built rig is R15 (`RigType = R15`, never R6),
15 mesh body parts, 15 `Motor6D` joints and no extra body part; every accessory
is a box `Part` in `Accessories` welded with `WeldConstraint` to its configured
body part at the configured offset and colour, `Transparency = 0`; no body part
is resized, moved or replaced; the three variants differ in body colour,
accessory names, accessory colours and silhouette; 20 spawn/despawn cycles keep
the same part count and leave 0 parts; `Hatch` hardcodes no accessory; and
config validation rejects bad accessories.

## What only a phone can confirm

Headless checks prove numbers, timings, ledger counts, save shapes and rig
structure, not the look or the feel. On a real phone, with the place saved
version at 0.10.0, confirm in order:

1. Deposit a pack on your own plot: the pack sits on the pad, the timer label
   counts `HATCH 8` down to `HATCH 1`, and the ring lights up part by part.
2. Just before the end the pack parts spread and the rip cue plays; at zero the
   gold burst plays and the unit appears, rises into standing, then walks.
3. The unit stays inside your plot, never crosses to a neighbour plot or the
   lane, and does not slide or spin oddly at 0.3 s steps.
4. The `UNITS 1/6` readout sits in the navy glass style, is readable, and
   stays clear of the thumbstick and jump button; `Cash` and `Speed` stay clear
   of it.
5. Hatch 6 units: the readout stops at `UNITS 6/6`; the 7th and 8th still
   raise `+income/s` but add no rig.
6. Rebirth: units stay on the plot and keep paying.
7. Leave, rejoin: no old rig is left behind; up to 6 rigs come back on your
   plot. Respawn your character: the rig count does not double.
8. The timer label and ring are readable against the plot floor in bright
   light, and the gold effects do not cover the HUD or the guardians.
9. Unit looks: from the default camera distance the three variants read as
   three different characters (shadow: dark hair, violet cape and gold buckle;
   noble: gold crown, crimson mantle and gold brooch; tower: teal headband,
   chest plate and back sword)    and each reads as its own colour. Watch one of
   each walk for 15 seconds: no accessory clips into the body or another limb
   and none floats away from its limb. Check the three units still read at
   thumbnail size on a phone screen.
10. UNITS panel: with no units, tap `UNITS` and confirm the empty line shows and
    the panel is not blank. Hatch one, tap `UNITS` again: one row with a colour
    chip, the name and `+2/s`, and the footer totals match the income readout.
    With 5 or 6 units, page with `PREV`/`NEXT`. Confirm the rows, footer and 14 px
    text are readable, the panel does not cover its own button, and both
    `UNITS n/6` and `INCOME n/s` stay clear of the thumbstick and read clear.
