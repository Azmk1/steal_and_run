# INDEX.md — the pack index: what is stored, what is shown, what survives rebirth

The pack index is the player's collection of packs. It is saved per player and
survives rebirth. This file covers the data side (`config.luau`, `Rules.luau`,
`PlayerData.luau`, `Items.luau`) and the panel side (`HudLayout.luau`,
`init.client.luau`). See [`HUD.md`](HUD.md) for the rest of the HUD.

## Pack list: `config.packs`

Every pack in the game is one entry in `config.packs`:

| Field | What it is |
| --- | --- |
| `id` | Stable saved key (for example `z1_solo`). Saved in player data; never rename it without a save migration. |
| `zone` | Zone index 1 to `zoneCount` whose nest can give this pack. |
| `name` | The manhwa title shown after the pack is found. Plain text only: no cover art, no character art, no logos. |
| `color` | RGB colour of the row text when the pack is found. Must be at least 4.5:1 on `hudColors.panel` (checked in the gate). |

At defaults there are 6 packs, 2 per zone: Zone 1 has *Solo Leveling* and
*Noblesse*; Zone 2 has *Tower of God* and *Lookism*; Zone 3 has *God of High
School* and *Omniscient Reader*. The list is small and readable; add a pack by
adding one row to the table. The gate fails if an id is duplicated, a zone is
missing, or a pack colour is under 4.5:1 on navy.

## What is stored

`PlayerData` keeps `state.foundPacks`, an array of pack ids. It is saved in the
same DataStore record as coins, items, rebirths, upgrades, plot index and sound
settings.

- **Save version 2** added `foundPacks`. Save version 3 (the current
  `SAVE_VERSION` in `PlayerData.luau`, from the hatch stage) adds `units` and
  keeps `foundPacks` unchanged.
- **Old saves:** a version 1 save has no `foundPacks` field. It loads with an
  empty found list (`{}`) and no units, nothing is lost, and the next save
  writes the record as version 3 with `foundPacks` and `units`.
- **Normalize rule:** `Rules.normalizeFoundPacks(config, raw)` drops unknown
  ids, removes duplicates and returns the list in `config.packs` order, so the
  saved and shown order never depends on the order of the save. A wrong type or
  `nil` returns `{}`. The same rule runs on load, on save output and before the
  panel builds its rows.

## How a pack is marked found

In `Items.tryPickup`, at the moment the server accepts a pack take, the server
calls `PlayerData.markFound(player, zoneIndex)` before the pickup hooks run.

- `Rules.markPackFound` picks the first pack of that zone in `config.packs`
  order that is not found yet. The first Zone 1 take marks `z1_solo`; the next
  Zone 1 take marks `z1_noblesse`; after that a Zone 1 take marks nothing new.
- A pack is marked once per player. Taking an already found pack adds nothing.
- The server then sends the new list with `foundPacks:FireClient(player, list)`
  to that player only. It is the only extra send at pickup: no notice, no
  sound, no reward. The same remote sends the saved list once on player load.
- Drop, catch, death and leaving do not remove a found pack. The index is a
  collection of packs ever taken, not a record of what the player holds.

## What survives rebirth

**The index survives rebirth.** The player's choice: the index is a collection.

- `Rules.rebirth` returns only coins, items and rebirths.
- `Economy.rebirth` copies only those three fields onto the player state.
  `state.foundPacks` is never touched.
- `PlayerData.save` writes `state.foundPacks` on every save, before and after
  any rebirth.
- A rebirth clears deposited items and income, but the INDEX panel still shows
  every pack found so far, in its colour.

`tests/index.spec.luau` checks this: a found list before rebirth is the same
list after rebirth, and the next take still adds only a new pack.

## What is shown

The `INDEX` button (`IndexToggle`, 96 x 44 at x=40, y=120, below `SHOP`) opens
and closes `IndexPanel`, a navy glass panel at x=12, y=172, 260 x 196, hidden
by default. The panel lists every pack in `config.packs` order, grouped by zone
because the list is ordered by zone:

- **Found pack:** row text is `Zone N  <title>` in that pack's `color`.
- **Unfound pack:** row text is `Zone N  ???` in `hudColors.dim`. Its title is
  never sent to or shown by the client. Rows are labels, not buttons.
- **Paging:** the list is longer than the panel when `config.packs` has more
  than `hudIndexPageSize` (4) entries. It is paged, not scrolled: `PREV` and
  `NEXT` buttons (112 x 44) step one page, and the title shows `INDEX 1/2`
  through `Format.number`. With 6 packs there are 2 pages. PREV is inactive on
  page 1 and NEXT is inactive on the last page. `Rules.indexRows` builds the
  rows for one page, so the client never decides what is found.

All text, sizes, colours and page rules come from `config.luau` (`packs`,
`hudIndex*`, `hudText.index*`, `hudColors.dim`). No dead widgets:
`IndexToggle`, `IndexPagePrev` and `IndexPageNext` all have handlers in the
client, and the gate fails if a HUD button has no handler.

## Checks

```sh
lune run tests/index.spec.luau
lune run tests/hud.spec.luau
python scripts/verify.py
```

`tests/index.spec.luau` checks: the pack list in config and pack colour
contrast, the normalize rule (unknown ids, duplicates, stable order, old
saves), one mark per take and no pack counted twice, every pack shown across
pages with unfound packs never named, no dead INDEX button, sizes and contrast
inside 812 x 375, save version 3 and the per-player send, and that found packs
survive rebirth.

## What only a phone can confirm

Headless checks prove the data rules, sizes, colours and row text. A real phone
must confirm: the INDEX button is easy to hit at 96 x 44 below SHOP and clear
of the real thumbstick; PREV and NEXT are easy to hit; the dim `???` rows and
the coloured found rows are readable in bright zones; the panel does not cover
the hotbar or the play view in a way that gets in the way; and the panel opens
and pages smoothly while playing.
