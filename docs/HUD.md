# HUD.md — the phone HUD: widgets, layout, handlers and checks

The HUD is drawn on the client from one widget list, `src/shared/HudLayout.luau`.
`src/client/init.client.luau` turns each widget into a Roblox GUI object and
connects its handler. Every colour, text string, size and offset lives in
`config.luau` (the HUD block, `hudColors` and `hudText`). Every number a player
sees goes through one formatter, `Format.number` in `src/shared/Format.luau`.

Design screen: **812 x 375** (phone landscape safe area). All checks below run
headless in `tests/hud.spec.luau` inside the gate.

## Look

- Navy glass panels (`hudColors.panel`, rgb 24, 28, 40) at
  `hudPanelTransparency` 0.15 with `hudPanelCorner` 12.
- Blue (`hudColors.blue`, rgb 44, 104, 190) for plot, sound steps and a locked
  pack slot; dark navy blue (`blueDark`) for SHOP and SOUND; green for the shop
  BUY and right BUY button; purple for REBIRTH; cyan (`accent`) for the notice
  text and the SOUND panel accents already in use.
- White text (`hudColors.text`) at `hudTextSize` 14 px minimum. No text is
  scaled below 14 px.

## One number formatter

`Format.number(config, value)` is the only formatter:

- Under `numberStep` (1000): whole numbers print as integers (`16`), other
  numbers keep up to `hudNumberDecimals` (1) decimals with trailing zeros
  dropped (`12.8`).
- At or above `numberStep`: divided by the step and given the suffix from
  `hudNumberSuffixes` (`K`, `M`, `B`, `T`), for example `1.2K`, `3.4M`, `1B`.

The client has no `tostring(` and no numeric `string.format` pattern. The gate
fails on either, and on any HUD text line that does not come from
`config.hudText` or `Format.number`.

## Widgets

All positions are pixel offsets from the screen edge in the 812 x 375 design
box. "Group" is a layout tag used by the checks.

| Widget | Where | Size | What it shows | Handler | File that draws it |
| --- | --- | --- | --- | --- | --- |
| `Info` | Top left, 12 px in | 68% width - 24, 48 px tall | `Coins`, `+income/s`, `Rebirths`, `Plot`, `Session` minutes through `Format.number` | none (label) | `src/client/init.client.luau` from `HudLayout` |
| `SaveStatus` | Top right of Info, 48 px tall | 32% width - 24, 48 px tall | Save state text from the `SaveStatus` attribute | none (label) | client |
| `Hint` | Top centre, 68 px from top | 360 x 36 | One hint line from `hudText` (carrying, no plot, rebirth ready, default) | none (label) | client |
| `ShopToggle` | Left side, 12 px in, 68 px from top | 96 x 44 | `SHOP`: opens or closes the shop panel | `toggleShop` | client |
| `IndexToggle` | Left side, 40 px from left, 120 px from top (below `ShopToggle`) | 96 x 44 | `INDEX`: opens or closes the pack index panel | `indexToggle` | client |
| `UnitsToggle` | Left side below the readouts, 166 px from left, 184 px from top (right of the thumbstick keep-out box, so clear of it) | 96 x 44 | `UNITS`: opens or closes the units panel and asks the server for a fresh units list | `unitsToggle` | client |
| `SoundToggle` | Top right, 12 px in, 68 px from top | 96 x 44 | `SOUND`: opens or closes the sound panel (unchanged position and look) | `toggleSound` | client |
| `SpeedLabel` | Bottom left, 144 px from left (right of `IndexToggle`), 120 px from top | 132 x 28 | `Speed: 16` or `Speed: 12.8` from the humanoid WalkSpeed, refreshed every `hudSpeedRefreshSeconds` | none (label) | client |
| `CashLabel` | Bottom left, 144 px from left, below Speed | 132 x 28 | `Cash: 1.2K` from the `Coins` attribute | none (label) | client |
| `UnitsLabel` | Bottom left, 284 px from left (right of Speed), 120 px from top | 132 x 28 | `UNITS n/6`: rigged units on your plot (`Units` attribute, capped at `hatchMaxRigsPerPlot`) over the cap, both through `Format.number`. Same navy glass style, 14 px, no panel of its own. | none (label) | client |
| `IncomeLabel` | Bottom left, 420 px from left (right of `UnitsLabel`), 120 px from top | 120 x 28 | `INCOME 16/s`: total unit income per second from the units list the server sends (`UnitPanel.totalIncome`), through `Format.number`. Same navy glass style, 14 px. Fits beside `UnitsLabel` at 14 px with room before the right buttons. | none (label) | client |
| `HotbarSlot1`..`HotbarSlot5` | Bottom centre, 12 px from bottom | 44 x 44 each, 6 px gap | Slot number; a carried pack locks into the slot that matches its zone index (`CarryingZone`), turns blue and shows the item name in `HotbarSlotNName`; tapping the locked slot drops the pack. Empty slots stay navy with only their number and are not active. | `drop` | client |
| `PlotButton` | Right side, left of the row, 120 px from top | 56 x 56 | `CLAIM PLOT` / `RELEASE PLOT`; shows `DROP FIRST` and disables while carrying on your plot | `plot` | client |
| `UpgradeButton` | Right side, middle of the row | 56 x 56 | `BUY`: buys the next income upgrade; disabled when coins are below the next cost | `upgrade` | client |
| `RebirthButton` | Right side, rightmost, 12 px from right | 56 x 56 | `REBIRTH` | `rebirth` | client |
| `Notice` | Centre of screen | 300 x 36 | One short line: `hudText.noticeSteal` after a pack pickup, `hudText.noticeCaught` after being caught. Fades in over `hudNoticeFadeSeconds`, holds `hudNoticeHoldSeconds`, fades out. Hidden when idle. | server `ShowNotice` remote to that player only | client |
| `ShopPanel` | Left, below SHOP, 120 px from top | 230 x 170, hidden by default | Navy glass panel with `ShopTitle` (`UPGRADES`), three ladder rows `Lv N: cost` from `Rules.upgradeCost`, and `ShopBuy` | `toggleShop` opens it | client |
| `ShopTitle`, `ShopRow1`..`ShopRow3` | Inside ShopPanel | 206 x 24 / 206 x 22 | Upgrade level and cost through `Format.number`; `MAX` at the top of the ladder | none (labels) | client |
| `ShopBuy` | Inside ShopPanel, bottom | 206 x 44 | `BUY <cost>` for the next upgrade; disabled when coins are below cost or at max | `shopBuy` | client |
| `IndexPanel` | Left, below `IndexToggle`, x=12, y=172 | 260 x 196, hidden by default | Navy glass panel listing every pack by zone, paged `hudIndexPageSize` (4) rows per page; hidden by default | `indexToggle` opens it | client |
| `IndexTitle` | Inside IndexPanel, top | 236 x 24 | `INDEX 1/2`: current page and page count through `Format.number` | none (label) | client |
| `IndexRow1`..`IndexRow4` | Inside IndexPanel | 236 x 22 each | One pack row per page: `Zone N  <title>` in the pack colour when found; `Zone N  ???` in `hudColors.dim` when not found. Unfound names are never shown. | none (label) | client |
| `IndexPagePrev` / `IndexPageNext` | Inside IndexPanel, bottom | 112 x 44 each | `PREV` and `NEXT` step one page; inactive at the first and last page | `indexPrev`, `indexNext` | client |
| `UnitsPanel` | Right, under SOUND, 12 px from right (x=540), 120 px from top | 260 x 220, hidden by default | Navy glass panel listing every unit you own, paged `hudUnitsPageSize` (4) rows per page. Sits clear of the left readouts and does not cover its own `UnitsToggle` button. | `unitsToggle` opens it | client |
| `UnitsTitle` | Inside UnitsPanel, top | 236 x 24 | `UNITS` | none (label) | client |
| `UnitsRow1`..`UnitsRow4` | Inside UnitsPanel, right of the chips | 218 x 22 each | One unit per row: plain-text variant name and `+<income>/s` through `Format.number` (for example `Solo Leveling  +2/s`), white 14 px. Rows past the units owned stay empty and hidden. | none (label) | client |
| `UnitsChip1`..`UnitsChip4` | Inside UnitsPanel, left of each row | 12 x 14 each | Small colour chip in the variant body colour (`config.units[i].color`); hidden when its row is empty | none (frame) | client |
| `UnitsEmpty` | Inside UnitsPanel, over the row area | 236 x 94, wrapped | Empty state with no units: `Take a pack from a zone and drop it on your plot.` Hidden as soon as you own one unit. | none (label) | client |
| `UnitsFooter` | Inside UnitsPanel, above the page buttons | 236 x 22 | `Total 26/s` and `Rigs 6/6`: total unit income per second (sum of every owned unit, including units over the rig cap) and rigs walking n/6, through `Format.number` | none (label) | client |
| `UnitsPagePrev` / `UnitsPageNext` | Inside UnitsPanel, bottom | 112 x 44 each | `PREV` and `NEXT` step one page; inactive at the first and last page | `unitsPrev`, `unitsNext` | client |
| `SoundPanel` | Top right, under SOUND, 12 px from right, 120 px from top | 250 x 176, hidden by default | Existing sound panel: Effects, Rewards, Music rows | `toggleSound` opens it | client |
| `Sound<Group>Label` | Inside SoundPanel | 80 x 48 | `Effects`, `Rewards`, `Music` | none (label) | client |
| `Sound<Group>Value` | Inside SoundPanel | 44 x 48 | Current 0 to 100 value through `Format.number` | none (label) | client |
| `Sound<Group>Minus` / `Plus` | Inside SoundPanel | 44 x 44 | `-` and `+` steps by `soundStep` | `soundMinus`, `soundPlus` | client |

Total buttons and slots: 23 (SHOP, INDEX, UNITS, SOUND, 5 hotbar slots, 3 right
buttons, ShopBuy, 6 sound step buttons, 2 INDEX page buttons and 2 UNITS page
buttons). Every one of the 23 has a handler, from a fixed set of 15 handlers,
and every handler has at least one widget.

## Hatch units readout and income readout

The `UNITS n/6` readout is one label in the readout group. `n` is the
number of rigged units on the player's plot (`Rules.rigCountForUnits`), so it
holds at `6/6` while units over `hatchMaxRigsPerPlot` keep paying income.
`IncomeLabel` sits next to it and shows total unit income per second in the
same navy glass style. See [`HATCH.md`](HATCH.md).

## UNITS panel (units you own)

`UNITS` opens `UnitsPanel` (`HudLayout` data: 260 wide, right side at x=540,
120 px from top). It lists every unit you own, one row per unit in
`config.units` order, with a small colour chip, the plain-text variant name
and its income per second. The list pages 4 rows at a time with `PREV` and
`NEXT` (112 x 44). The footer shows the total unit income per second (the sum
of every owned unit) and `Rigs n/6`. With no units the panel shows one
plain-text line, `Take a pack from a zone and drop it on your plot.`, and no
blank rows.

Data comes from the server: `RequestUnits` is fired once when the panel opens,
and the server answers with `UnitsList` (units per variant, known ids only).
The server also sends `UnitsList` on load and each time a unit is added, so the
panel and `IncomeLabel` change with no per-frame remote. `PlayerData` owns the
units listener and `UnitPanel` builds the rows, footer and page maths. All
numbers go through `Format.number`; the texts live in `config.hudText`.

## Pack index (INDEX)

`INDEX` has a real system behind it: the pack list `config.packs`, the saved
`foundPacks` list in `PlayerData` (added in save version 2; save version 3 adds
units), `Rules.normalizeFoundPacks`,
`Rules.markPackFound`, and the `FoundPacks` remote that sends the list to that
player only. The server marks one unfound pack of the taken pack's zone at the
moment the pack is taken, once per pack per player. The index is a collection
and survives rebirth. The button opens `IndexPanel`, which pages through every
pack by zone: found packs in their colour, unfound packs as `???` dimmed.
The full data and rules are in [`INDEX.md`](INDEX.md).

## Layout rules checked in the gate

- **Touch targets:** every button and slot is at least 44 x 44 px (smallest is
  the 44 x 44 hotbar slot and sound step button).
- **Text:** every text widget uses `hudTextSize` 14 px or more.
- **Contrast:** every text colour against its background is at least 4.5:1,
  checked by `tests/hud.spec.luau`. White on blue is 5.47:1, on green 5.42:1,
  on purple 6.75:1, on red 6.10:1 and on navy 16.9:1; cyan notice text on navy
  is 10.91:1.
- **Safe area:** every widget sits inside 812 x 375, and every panel child sits
  inside its panel.
- **Thumbstick and jump keep-out:** `hudKeepoutThumbstick` (bottom-left, 150 x
  168 including the 12 px edge margin) and `hudKeepoutJump` (bottom-right,
  130 x 95 including the 12 px edge margin) are clear of every visible widget.
  `IndexToggle` sits at x=40, y=120 above the thumbstick box; the Speed and
  Cash readouts sit to its right (x=144), the `UnitsLabel` readout sits at
  x=284 and `IncomeLabel` at x=420 on the Speed line, all left of the hotbar
  and above the thumbstick; the right buttons sit in one row at 120 px from
  the top, 8 px below the SOUND button and well above the jump box.
  `UnitsToggle` cannot sit directly under `IndexToggle` at x=40: a 44 px
  button there (y=172 to 216) would cross the thumbstick keep-out box (x 12
  to 162, y 195 down). It sits at x=166, y=184 instead: clear of the
  thumbstick box, below the Cash readout, left of `UnitsLabel`, clear of the
  SOUND panel and not under its own `UnitsPanel`. `tests/units_panel.spec.luau`
  checks every one of these distances.
- **No overlap:** visible widgets do not overlap each other, and the three
  right-side buttons stay clear of the SOUND button. The SHOP and SOUND panels
  are closed by default and overlay the play view when open, as the SOUND panel
  already did.
- **Handlers:** every button/slot widget has a handler name from the fixed set,
  every handler exists in the client `handlers` table and fires a remote or
  toggles a panel, and every handler has at least one widget. The client has no
  button outside the `HudLayout` builder.
- **Formatter:** one formatter module (`src/shared/Format.luau`); the client
  has no `tostring(` and no numeric format specifier.

## Check commands

```sh
lune run tests/hud.spec.luau
lune run tests/index.spec.luau
lune run tests/units_panel.spec.luau
python scripts/verify.py
```

## What only a phone can confirm

Headless checks prove sizes, contrast maths, positions, handlers and text. A
real phone must confirm: the `UNITS n/6` and `INCOME n/s` readouts sit in the
navy glass style and stay clear of the thumbstick, jump button and other
readouts; the `UNITS` button is easy to hit and does not sit under the
thumbstick; the UNITS panel rows, chips, footer and empty line are readable at
14 px on a phone screen; `PREV` and `NEXT` pages units correctly; the panel
does not cover its own button; the widgets sit clear of the actual Roblox
thumbstick and jump button on the device safe area; the 14 px text is readable
in bright zones; tapping SHOP, BUY, PLOT, REBIRTH and the locked hotbar slot
feels right at 44 to 56 px; the notice appears on steal and caught only for
that player and fades cleanly; the panel opens do not cover the hotbar when
playing; and the layout looks calm, not cramped.
