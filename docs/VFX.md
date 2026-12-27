# VFX rules
Read this before you build or change a game effect. Numbers are starting points, not measured results. The full Blender to Studio workflow is in [skills/vfx/SKILL.md](../skills/vfx/SKILL.md).
## 1. Readability first
An effect exists to tell the player something. If a player cannot say what happened, cut layers before you add any. A steal-and-run game needs five moments:
1. **Taking a pack.** You have it now; your hands and speed change.
2. **The guardian waking.** The chase is on.
3. **Being caught.** You lost the pack.
4. **Depositing on your plot.** Coins and income went up.
5. **A rebirth or big milestone.** You reached a new level.
## 2. Spec per moment
| Moment | What it looks like | Length | Where it sits | Must not |
|---|---|---|---|---|
| pack_take | gold flash and 4 to 6 short gold shards at the hand | 0.25 to 0.5 s | at the pack, 1 to 2 studs in front of the player | hide the guardian; fill the screen; flash over twice |
| guardian_wake | red ring, shape change from green to red, 8 sparks, 1 light | 0.4 to 0.8 s | on the guardian, just above the ground | hide the guardian body; pull the eye off the red shape |
| caught | red burst at the hands and short red sparks, 1 light | 0.4 to 0.8 s | between player and guardian, 2 to 3 studs | hide the guardian or safe line; fill the screen |
| deposit | gold ring at the plot edge, coins rise, no light | 0.3 to 0.6 s | on your plot edge, 2 to 3 studs from the player | hide the HUD numbers or the plot; fill the screen |
| milestone | gold pillar, cyan accent ring, sparks, 1 light | 0.8 to 1.5 s | at the player, 3 to 4 studs tall | cover the HUD; fill the screen; flash over twice |
No effect covers the whole screen. No effect flashes more than twice.
## 3. Layer order
Build one effect in this order: **core flash, then shape, then debris or sparks, then light.**
Core tells the eye where; shape says what it is; debris adds motion; light lifts the scene last. Four layers is the cap; five or more is too many on a phone. Drop the light first, then debris.
## 4. Cheap rules
| Rule | Limit per effect |
|---|---|
| Parts (anchored or attached to something) | pack 6, wake 10, caught 12, deposit 8, milestone 16 |
| Emitters | 3 or fewer |
| Particles | pack 16, wake 24, caught 30, deposit 20, milestone 40 |
| Lights | 1 at a time; 0 is fine (pack and deposit use 0) |
| Texture | 256 x 256 px or smaller; reuse one texture per moment |
| Motion | tween size, transparency and position; no per-frame script work unless a tween cannot do it |
Effects whose parts live in the place count toward the 3,000 part budget in [NUMBER_RULES.md](NUMBER_RULES.md). Destroy or pool each effect when it ends and check the count returns to baseline.
## 5. Size at phone distance
The one thing that makes an effect read at phone size is its **size in studs at the distance the player stands**, never pixels on a monitor. Use the band: pack 3 studs at 15 to 25 studs away, wake 5 at 20 to 35, caught 4 at 12 to 20, deposit 3.5 at 12 to 25, milestone 8 at 20 to 40. Look from the play camera, not the edit view.
## 6. Colour
The game's three colours are **green #5CA86E** (calm, asleep), **red #DC4646** (danger, awake) and **gold #FFD040** (the pack and reward). The one accent is **cyan #78DCFF**. These are the template values in `Guardians.luau` and `Items.luau`.
Use the three colours first. One accent, on one layer, at one moment. A second accent makes a scene look cheap: every effect gets its own colour, and the eye can no longer group "danger" as red or "reward" as gold.
## 7. What cannot be checked headless, and the phone check
Headless cannot show how bright an effect reads, whether it hides the guardian, safe line or HUD, or its frame cost on a phone. A person with a real phone confirms these, in order:
1. Open the test place and stand at normal play distance.
2. Take a pack: the gold effect reads; the guardian stays visible.
3. Wake a guardian: the red effect reads on the guardian; after it ends the red body is still clear.
4. Get caught: the red burst reads; the ghost pack on the nest is still visible.
5. Deposit: gold reads on your plot; the coin and income labels stay readable.
6. Rebirth: the milestone effect reads; nothing covers the HUD.
7. Hatch: the gold rip at 7.4 s and the gold burst at 8 s read on the plot pad; the unit, timer label and HUD stay visible.
8. Watch the lane and sky: no effect fills the screen; no moment flashes more than twice.
9. Frame cost: on a low-end Android (2 to 4 GB), run 3 chases with 2 or 3 effects at once. Note any drop you can feel; read baseline, active and recovered frame time in MicroProfiler. No measured phone frame times exist in the vault yet; record real ones.
10. Write pass or fail for each step and look at a frame strip. Record what you saw.
### Hatch cues (0.9.0)

Two more short moments reuse the existing palette (gold only, no new asset ids)
and the budgets of the pack_take and deposit rows:

| Moment | What it looks like | Length | Where it sits | Budget |
| --- | --- | --- | --- | --- |
| `hatchRip` | small gold core pulse and 4 gold shards as the pack parts spread | 0.4 s | at the plot pad, on the pack | 5 parts, 1 emitter, 8 particles, 0 lights |
| `hatchBurst` | gold ring expands, core pulse, 3 gold shards | 0.45 s | at the plot pad, where the unit appears | 8 parts, 1 emitter, 14 particles, 0 lights |

Both tween and destroy their folder when done. The matching sound cues are
existing moments: `hatchRipSound = "packTake"`, `hatchBurstSound = "deposit"`.
See `docs/HATCH.md`.

## 8. Checklist: a new effect
- Name the moment and the one thing the player must know.
- Fill one table row: layers in order, parts, emitters, particles, lights, duration, flashes, size_studs, distance_studs, texture_size_px, colours.
- Use green, red, gold, and at most the cyan accent; 1 light; tween motion.
- Check: never hides the guardian, safe line or HUD; not full screen; 2 flashes at most.
- Run `python tools/vfx_check.py --path <effects.json>`; all checks PASS.
- Do the phone check in order and look at a frame strip before you call it done.
