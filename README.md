# Steal and Run

A small, phone-first Roblox steal-and-run game. Claim a 30 x 26 plot, take a
free pack from a zone nest, carry it home to your plot, and deposit it for
coins, coins per second and an 8 second hatch. The hatch turns the pack into a
walking R15 character (a unit) that pays its own income per second and wanders
your plot. Buy income upgrades with coins, then rebirth to clear deposited
packs and raise your income; units and found packs stay. Progress saves to
Roblox DataStore.

Hard rules: free packs only, no PvP, no zone gates, flat blocky look, R15 rigs
only with the facing test, private until 1.0.0.

## One build command

```sh
rojo build default.project.json -o build/game.rbxl
```

## One test command

```sh
python scripts/verify.py
```

Setup on a fresh clone (once): run `rokit install`, then add `$HOME/.rokit/bin`
to `PATH` if `rojo`, `lune` or `selene` are not found. Tools are pinned in
`rokit.toml`: Lune 0.11.2, Rojo 7.8.1, Selene 0.33.0.

The test gate runs Selene lint, Lune rules checks, Lune economy checks, the
vault animation table check, clip map checks, the sound table check, sound
controller checks, the headless guardian wake-chain test, the phone HUD check,
the pack index check, the hatch and unit check, the unit looks check, the units
panel check, a Rojo build to `build/game.rbxl`, Lune place structure checks and
the R15 facing gate. It does not run the Roblox engine.

The economy spec (`tests/economy.spec.luau`) is the check that protects the
first five minutes.

## First 10 minutes

1. Clone the repo and open its folder.
2. Run `rokit install`, then `export PATH="$HOME/.rokit/bin:$PATH"`.
3. Run `rojo build default.project.json -o build/game.rbxl`.
4. Run `python scripts/verify.py`. Wait for `PASS: steal-and-run template verify gate`.
5. Open `build/game.rbxl` in Roblox Studio and press Play.
6. You spawn on the middle plot behind the red SAFE LINE. You already own that plot.
7. Walk forward to the first zone nest and press E (or tap) on the prompt to take a pack. Your speed drops from 16 to 12.8 studs/s, and the guardian wakes after 0.4 s.
8. Run back across the red line to your plot. Stand on your plot to deposit: you get +10 coins and +1 coin/s, an 8 second hatch starts on your plot pad, and the pack respawns at its nest after 5 s. At the end of the hatch a walking R15 unit appears and pays its variant income (2, 4 or 7 coins/s).
9. Look at the HUD: Coins goes up every second. This is the loop working: **take pack -> run home -> deposit -> watch Coins and +/s rise.**
10. Open `config.luau` and change one number (try `prices`, `guardianSpeed` or `hatchTime`), run the test command again, rebuild, and press Play to feel the change.

## Numbers

The simple look is built from code parts only: a bright green checker base,
tall checker side walls, a coloured floor and plain label per zone, box packs,
block guardians with home rings, and plots with low borders and signs. The
shared layout plan is [`src/shared/WorldPlan.luau`](src/shared/WorldPlan.luau).

An example R15 display character stands on the base in front of the gap between
plots 4 and 5. Its body is Roblox's standard R15 rig and its hat and backpack
are plain box-part accessories. All three zone guardians are standard R15 rigs
with box-part accessories and the same seven real R15 clips (idle, wake, chase,
strike, carry, run and celebrate). Zone 2 is wider and bigger; zone 3 is tallest
and thinnest. See [`docs/CHARACTERS.md`](docs/CHARACTERS.md) for the character
rule and [`docs/ANIMATION.md`](docs/ANIMATION.md) for the clips and wiring.

Every number a player can feel is in one file: [`config.luau`](config.luau).
See [`docs/CONFIG.md`](docs/CONFIG.md) for every setting, its default, its safe
range and what breaks outside it. For common edits with exact file and line
ranges, see [`docs/HOW_TO_CHANGE.md`](docs/HOW_TO_CHANGE.md).

All seven sound moments (pack take, guardian wake, caught, deposit, rebirth,
upgrade and a 40 s looping music bed) use three `SoundService` groups: Effects,
Rewards and Music. The sound table is [`docs/sounds.json`](docs/sounds.json) and
the full notes are in [`docs/SOUND.md`](docs/SOUND.md); an empty asset id is the
silent fallback (plays nothing, logs once, carries on). The HUD `SOUND` button
opens a small panel with 0 to 100 controls for Effects, Rewards and Music; the
values save with player data. Run `python3 tools/sound_check.py --path
docs/sounds.json` to check the table alone.

The phone HUD is drawn from one widget list, [`src/shared/HudLayout.luau`](src/shared/HudLayout.luau):
top info and save status, a hint line, left SHOP button, top-right SOUND
button and panel, bottom-left Speed and Cash readouts, a numbered 5-slot
hotbar, three right-side buttons (plot, buy, rebirth) and a centre notice for
steal and caught. Every number on the HUD goes through one formatter,
[`src/shared/Format.luau`](src/shared/Format.luau) (1.2K, 3.4M). See
[`docs/HUD.md`](docs/HUD.md) for every widget, its size and its job.

The `INDEX` button opens the pack index: every pack in `config.packs` (plain
text manhwa titles, no cover art) listed by zone. Found packs show their title
in their colour, unfound packs show `???`. One new pack of the taken zone is
marked found on the server at pickup once per player; the list saves in save
version 2 (version 3 adds units) and survives rebirth. See
[`docs/INDEX.md`](docs/INDEX.md).

A deposited pack hatches into a walking R15 unit on your plot: an 8 second
timer with a label and a filling ring, a rip, then a burst and a unit that
stands up and walks inside your plot only. Three variants (`shadow`, `noble`,
`tower`) have plain-text manhwa names, one colour each and different income per
second; zone N hatches variant `((N - 1) % 3) + 1`. Up to 6 rigs walk on a
plot; extra units still pay. Units save in save version 3 and survive rebirth.
Each unit is the standard R15 body plus its own box-part accessories from
`config.units` (hair, a cape or crown, a belt, brooch or back sword), so the
three variants read as three different characters.
A `UNITS n/6` readout shows the rig count and `INCOME n/s` next to it shows
total unit income per second. The `UNITS` button opens the UNITS panel: one row
per unit you own (colour chip, plain-text name, income per second), 4 rows per
page with PREV/NEXT, a footer with total income and rigs n/6, and a plain-text
empty line when you own no units. See [`docs/HATCH.md`](docs/HATCH.md) and
[`docs/HUD.md`](docs/HUD.md).

## For an AI or new developer

Read [`AGENTS.md`](AGENTS.md) first. It has the folder map, the never-break
rules, build and test commands, and the never-touch list.
