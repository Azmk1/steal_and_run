# HOW_TO_CHANGE.md — sixteen common changes

Every recipe names the exact file and line range. Line numbers match the repo
at this commit. After any change, run the test command from the repo root:

```sh
python scripts/verify.py
```

If you change a documented default, also update the matching default check in
`tests/rules.spec.luau` (lines 33-34, 38, 41-48, 52, 65, 85, 88, and the
matching expected numbers in those checks).

## 1. Change the item name

- Edit `config.luau` line 53: `itemName = "pack"`.
- Use one generic word, for example `"crate"` or `"bag"`. Free packs only rule: no brand words.
- `src/shared/WorldPlan.luau` lines 578-580 (`promptAction`) and `src/server/Items.luau` lines 202-203 read `config.itemName` for the prompt.
- `src/client/init.client.luau` lines 172-179 read `config.itemName` for the HUD hint.
- Update the default check at `tests/rules.spec.luau` line 38 (`config.itemName == "pack"`) if you want the test to expect the new word.
- Run `python scripts/verify.py`.

## 2. Add a zone

- Edit `config.luau` lines 23-24: raise `zoneCount` by 1 and add the new name to `zoneNames`, for example `{ "Zone 1", "Zone 2", "Zone 3", "Zone 4" }`.
- Edit `config.luau` line 55: add one price to `prices`.
- Edit `config.luau` line 57: add one rate to `incomePerSecond`.
- Edit `config.luau` line 21: set `laneLength = 272` for a 4-zone map so the first nest stays 32 to 48 studs from spawn and every zone keeps escape margin with default speeds. (320 with 4 zones makes the last zone fail the escape margin check.)
- `src/shared/WorldPlan.luau` lines 303-366 build the new zone floor, entry label and nest; lines 594-623 add the pack and guardian home in `WorldPlan.build`.
- `src/server/World.luau` lines 147-227 and `src/server/Items.luau` lines 162-218 build the new zone floor, nest, label and pack from that plan.
- Edit `tests/rules.spec.luau` line 34: change `config.zoneCount == 3` to the new zone count (the default check pins the zone count to 3).
- Run `python scripts/verify.py`. With a 4-zone map, `laneLength = 272` and default speeds, all rules checks pass (I tested this in a copy of the repo).

## 3. Change guardian speed

- Edit `config.luau` line 77: `guardianSpeed = 15`.
- Keep `guardianSpeed` at least `carry speed + guardianMinGap` (default 12.8 + 2 = 14.8). `Rules.validateConfig` fails below that.
- Keep every zone's escape margin above zero: `tests/rules.spec.luau` lines 59-63 check it. Raising speed above about 18 at default lengths can fail.
- `src/server/Guardians.luau` reads `config.guardianSpeed` in `step`; no code edit is needed.
- Run `python scripts/verify.py`.

## 4. Change income per deposited item

- Edit `config.luau` line 57: `incomePerSecond = { 1, 2, 4 }`.
- One number per zone, 0 or more. Keep the list length equal to `zoneCount`.
- `src/shared/Rules.luau` `incomePerSecond` adds the rates and applies the rebirth multiplier; `src/server/PlayerData.luau` refreshes the `Income` attribute.
- Update the expected values at `tests/rules.spec.luau` lines 85 and 88 if you change the first rates.
- Run `python scripts/verify.py`.

## 5. Change prices

- Edit `config.luau` line 55: `prices = { 10, 30, 60 }`.
- One number per zone, 0 or more. This is the one-time coin payout on deposit.
- Nest labels (`src/shared/WorldPlan.luau` lines 335-366, `nestProp`) read `config.prices` automatically.
- No test edit is needed; `tests/rules.spec.luau` checks array length only.
- Run `python scripts/verify.py`.

## 6. Change map length

- Edit `config.luau` line 21: `laneLength = 320`.
- Safe range at defaults is 204 to 396. A shorter or longer lane moves every nest and guardian home.
- `src/shared/Rules.luau` lines 121-132 split the lane evenly into zones; `src/shared/WorldPlan.luau` lines 303-366 lay out the zone floors and nests, and `src/server/World.luau` lines 147-227 build them.
- If the rules test "first nest is 32 to 48 studs from spawn" (lines 52-53) or an escape margin check (lines 59-63) fails, adjust `laneLength`, `zoneCount` or `guardianHomeOffset` together.
- Run `python scripts/verify.py`.

## 7. Change plot count

- Edit `config.luau` line 18: `plotCount = 7`.
- Odd counts keep one plot centred on x = 0 so the spawn stands on the middle plot. Safe range 3 to 15.
- `src/shared/WorldPlan.luau` lines 246-301 build each plot; `src/server/World.luau` lines 147-227 creates them; `src/server/Plots.luau` and `src/shared/Rules.luau` use `config.plotCount`.
- Update the default check at `tests/rules.spec.luau` line 33 (`config.plotCount == 7`) to the new count.
- Run `python scripts/verify.py`.

## 8. Change carry speed

- Edit `config.luau` line 90: `carrySpeedFactor = 0.8` (carry speed = `walkSpeed` line 88 times this factor).
- The factor must be greater than 0 and at most 1. Raise `guardianSpeed` line 77 if the new carry speed makes it less than carry speed + `guardianMinGap` (line 83).
- Keep escape margins above zero; `tests/rules.spec.luau` lines 59-63 check them.
- Update the default check at `tests/rules.spec.luau` lines 42-43 (`carry speed 12.8`) if you change the default factor.
- Run `python scripts/verify.py`.

## 9. Change HUD text

- Info line: edit `src/client/init.client.luau` lines 140-148 (the `string.format` text; keep the argument list matching the format specifiers).
- Save label: `src/client/init.client.luau` line 149.
- Button labels: lines 96, 103, 110, 117, 152, 156, 162, 166, 170.
- Hint messages: lines 172-179.
- Prompt text (what a player sees at the nest): `src/server/Items.luau` lines 202-203 (`ActionText` and `ObjectText`).
- For safety, keep hints short so they fit the 360 x 36 hint label set in `config.luau` lines 115-116.
- Run `python scripts/verify.py`.

## 10. Change a world look colour

- Edit `src/shared/WorldPlan.luau`: `COLORS` holds the base green, wall light and dark, safe line red, label dark, nest brown, ring gold and guardian face colours. `PLOT_FLOORS`, `LOCKED_COLORS`, `ZONE_FLOORS`, `ZONE_BORDERS`, `PACK_PALETTES` and `GUARDIAN_STATES` hold the prop colours.
- Keep at most three colours per prop: part colours, checker colours and text colours count together. `tests/place.spec.luau` checks every prop.
- Keep every visible world text at 4.5:1 contrast or better against its background. The place check measures it.
- The lane floors use only the three locked game colours (green `#5CA86E`, gold `#FFD040`, red `#DC4646`) and darker shades of them. Each zone starts with a 4-stud border strip in its locked colour (`ZONE_BORDERS`), then its floor in a darker shade (`ZONE_FLOORS`). Zone 1 is green, zone 2 gold, zone 3 red. Do not add a fourth hue to the lane. `tests/place.spec.luau` checks the border strips and shades.
- Sparse lane clutter lives in `ZONE_CLUTTER`: six low green shrubs in zone 1, four gold crates in zone 2 and three larger red rock cubes in zone 3. Keep every clutter part 2 to 4 studs, an axis-aligned `Block` with no mesh, texture, text or script, and outside the centre corridor (`LANE_CLEAR_HALF_WIDTH` = 7.5 studs). `tests/place.spec.luau` checks size, colour, lane bounds and the clear gap.
- Keep zone floor colours dark enough for the white zone entry label (4.5:1), and keep each pack's primary colour at least 3:1 against its zone floor and distinct from the other zone packs.
- Do not add lock, gate, need, speed, unlock or require words to visible world text. The place check scans every label, sign and prompt.
- Run `python scripts/verify.py`. Open `build/game.rbxl` in Studio to confirm the look and text orientation.

## 11. Make the hatch faster

- Edit `config.luau`: `hatchTime = 8` (try `5` or `12`). This is the whole hatch timer in seconds.
- Keep `hatchRipSeconds` smaller than `hatchTime`: the pack rips at `hatchTime - hatchRipSeconds` (default 7.4 s).
- `src/shared/HatchCore.luau` starts each job at `now + config.hatchTime`; `src/server/Hatch.luau` reads the same config for the label and the ring. No code edit is needed.
- `tests/hatch.spec.luau` follows `config.hatchTime` for timing and pins the default `hatchTime == 8`; update that default check only if 8 is no longer the default.
- Full notes: [`HATCH.md`](HATCH.md). Run `python scripts/verify.py`.

## 12. Add a new unit

- Edit `config.luau`: add one row to `config.units`, for example `{ id = "new_id", name = "Plain Text Title", color = { r = 20, g = 80, b = 140 }, incomePerSecond = 5 }`.
- Use a unique, stable `id`: it is the saved key in `PlayerData` `units`. Never rename it without a save migration. Keep the name plain text only; no cover art or character likeness.
- Pick a colour at least 3:1 against every plot floor colour and 90 RGB distance from the other unit colours. `tests/hatch.spec.luau` checks both.
- A pack from zone N hatches variant `((N - 1) % #units) + 1`, so a fourth variant changes the zone mapping; update the zone mapping check in `tests/hatch.spec.luau` and the variant table in `docs/HATCH.md`.
- No rig asset is needed: every unit clones `ServerStorage.GuardianR15`, tints the 15 body parts and adds the variant's `accessories` from config. The R15 facing check runs once per variant.
- Full notes: [`HATCH.md`](HATCH.md). Run `python scripts/verify.py`.

## 13. Give a unit a new look

- Edit `config.luau` in the matching `config.units` entry (for example `id = "shadow"`). Its look is the `accessories` list under it: one entry per box part.
- Each entry: `{ name = "Scarf", weldTo = "UpperTorso", size = { x = 1.8, y = 0.5, z = 0.5 }, offset = { x = 0, y = 0.5, z = -0.6 }, color = { r = 220, g = 60, b = 90 } }`.
- `weldTo` must be one of the 15 R15 body parts; the part is welded there with a `WeldConstraint` (in `src/shared/UnitLook.luau`). `offset` is studs from that part's centre: the rig faces `-Z`, `+Y` is up, `-X` is the rig's left; torso front is `z = -0.5`, back is `z = +0.5`.
- Keep 1 to 10 accessories, every side 0.5 studs or more, names unique and not R15 body part names. Keep one headgear or hair part, one torso piece and one small detail.
- Never add or resize a body part. Only the 15 body parts and their `Motor6D` joints stay as Roblox's R15 body. Do not edit `assets/GuardianR15.rbxm` for a unit look.
- `src/server/Hatch.luau` needs no edit: it calls `UnitLook.apply(model, variant)`.
- `tests/units.spec.luau` builds every variant and checks welds, sizes, colours, roles, distinct looks and the 20-cycle leak count; `tests/hatch.spec.luau` checks the R15 facing rules per variant.
- Full notes: [`HATCH.md`](HATCH.md). Run `python scripts/verify.py`.

## 14. Add a fourth unit look

- Edit `config.luau`: add a fourth entry to `config.units` with a new stable `id`, a plain-text `name`, its own body `color`, an `incomePerSecond`, and its own `accessories` list (copy an existing one and change the names, colours and offsets so the look is its own character).
- Pick a body colour at least 3:1 against every plot floor colour and 90 RGB distance from the other three. Give the accessories different names, colours and silhouette from the other variants; `tests/hatch.spec.luau` checks this.
- Zone mapping `((zone - 1) % #units) + 1` changes with a fourth variant, so update the zone mapping check and the variant table in `docs/HATCH.md`, and the `#config.units == 3` checks in `tests/hatch.spec.luau` and `tests/units.spec.luau`.
- No new rig asset is needed: every unit clones `ServerStorage.GuardianR15` and adds its config accessories through `UnitLook.apply`.
- Full notes: [`HATCH.md`](HATCH.md). Run `python scripts/verify.py`.

## 15. Move the units panel

- Edit `config.luau` in the HUD block: `hudUnitsButtonX = 166`, `hudUnitsButtonY = 184` move the `UNITS` button; `hudUnitsPanelTopOffset = 120` moves the panel vertically. The panel is right-anchored, so its width and the right edge inset (`hudEdgeInset`) set its left edge.
- Keep the `UNITS` button 96 x 44 and clear of the thumbstick keep-out (`hudKeepoutThumbstick`, bottom-left), the Cash readout (`hudReadoutTopOffset` + two `hudReadoutHeight` + `hudReadoutGap`) and the `UnitsLabel` readout (`hudUnitsLeftOffset`). Keep the panel inside 812 x 375 and not over its own button.
- `src/shared/HudLayout.luau` builds `UnitsToggle` and `UnitsPanel` from those config values; `src/client/init.client.luau` places them from HudLayout data with no literals.
- `tests/units_panel.spec.luau` checks safe area, keep-outs and overlap with every visible widget; `tests/hud.spec.luau` checks the button size and handler. Run `python scripts/verify.py`.
- Full notes: [`HUD.md`](HUD.md) and [`HATCH.md`](HATCH.md).

## 16. Add a column to the units panel

- Rows are built in `src/shared/UnitPanel.luau` (`UnitPanel.rows`). Each row is `{ id, name, incomePerSecond, color, text }`; `text` comes from `config.hudText.unitsRow` and `Format.number`. Add a field to that table there (for example count or body colour name) and add the matching text template to `config.hudText`.
- If the new column needs a widget, add it in `src/shared/HudLayout.luau` inside the `UnitsPanel` block (for each row or as one label), keep it 14 px, 4.5:1 contrast, inside `hudUnitsPanelWidth` x `hudUnitsPanelHeight`, and leave room for the footer and the 112 x 44 page buttons. Set its text and colour in `refreshUnits` in `src/client/init.client.luau` from the row data.
- All numbers must go through `Format.number`; do not add `tostring` or numeric format specifiers to the client.
- Update `tests/units_panel.spec.luau` (row text and footer checks) and run `python scripts/verify.py`.
- Full notes: [`HUD.md`](HUD.md).
