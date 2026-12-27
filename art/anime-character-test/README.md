# Blocky R15 anime street thief — test of `roblox-anime-character`

Test of the `roblox-anime-character` skill from <https://github.com/yorusd1/yoruskills>
(folder `skills/roblox-anime-character`), **quick version**. The character was built in
the cloud in a scratch folder, not in the game repository's `src`.

## Files

| File | What it is |
| --- | --- |
| `01_concept.png` | The one concept drawing made by the image model from the idea. |
| `02_grey_views.png` | The model in grey: front, left, back, right, in the layout frame. |
| `03_painted_views.png` | The same four views with the painted sheet on the model. |
| `04_face_open.png` | Face texture, open eyes. |
| `05_face_closed.png` | Face texture with the eyes closed (hand-finished from the open face; no blink step was run). |
| `06_face_open_closed.png` | The two face textures side by side. |
| `07_match_round2.jpg` | Second outline match picture against the concept. |
| `triangles.txt` | Triangle count, built and exported. |
| `export_check.log` | Full output of `export.py` (budget reducer, FBX read-back). |

Every picture is under 2 MB. `03_painted_views.png` is 2520 x 1080; the full 5040 x 2160
render is in the scratch folder only.

## Environment check

The attached `cloud_setup.sh` could not be read (attachment returned unavailable), so its
steps were recreated: the skill repository was copied to `$HOME/yoruskills`, a Python venv
was made with `numpy`, `opencv-python-headless` and `pillow`, and the Blender 4.5.18 already
installed in this cloud was used (`BLENDER` set to its wrapper with the bundled system
libraries). `python3 scripts/check.py` inside `skills/roblox-anime-character` exited **0**:

```
ok       Blender 4.5: .../blender/blender
ok       Python packages: numpy, opencv-python, pillow
... helper skills ...
Ready.
```

Blender 4.2.3 from the posted script was not downloaded or tested; the skill accepted 4.5.

## Steps: run and skipped

1. **Read the picture** — skipped the picture read: the idea was words only, no picture.
2. **Draw the concept** — one concept drawn on `layout.png` with `generate_image` (21:9).
   The image model shifted each view horizontally and drew a second front view in the
   fourth slot instead of the right side; `layout.json` view `x` values were updated to the
   drawing's real view centres so `rough` and `match` use the right pixels.
3. **The body** — run: R15, `blocky` (no muscular body).
4. **The clothes** — run in code with `kit`: shirt, slim trousers, belt + buckle, open short
   jacket with hood, short sleeves, wrapped forearms, boots + thick soles. `views.py --holes`
   run after building; hood moved down 0.29 stud by script after it covered the mouth.
5. **The hair** — starter `spiky` (`seed=4`, height 0.84, round 0.58), six narrow top locks
   removed, the rest widened, plus two side wings, two crests, one back spike, two temples.
   58 locks.
6. **Paint it** — run: `sheet.py lay`, `rough` against the concept, one `generate_image`
   painted sheet (1024 px because of the tool), `sheet.py take`. No hand mends of the sheet.
7. **The face** — run: `face.py example --look hard`, edited `face.json`, `face.py layout`,
   one `generate_image` finished face, `face.py lay` (no `--blink`, no blink script).
   Closed-eye texture for the PR was finished by hand with Pillow from the open face.
8. **Make it match** — run: match after hair 1 (not kept), then after hair 2
   (`match_clay.jpg`, not kept) and once more after face/paint (`07_match_round2.jpg`).
   Same outline: front 0.708, left 0.659, back 0.689, right 0.494 (right is meaningless
   because the concept's fourth view is a duplicate front).
9. **Into Roblox** — `export.py --budget 5000` run: FBX + GLB + manifest + `attach_to_rig.luau`,
   FBX read-back checked. **Skipped:** Roblox Studio import, `attach_to_rig.luau` run, matte
   material setup, texture upload, in-game animation check. No Roblox account upload was done.

Also skipped by quick version: muscular body, extra concept tries, hair built lock by lock from
scratch, blink image generation and blink texture lay, extra poses/turnarounds beyond what
was used for checking, pose holes in all seven poses after the final texture.

## What the skill did well

- `check.py` was clear and quick; the environment was easy to stand up once the Blender path
  was given.
- `body.py` gave a clean blocky R15 project and a detailed `layout.json`; the whole pipeline
  keeps body-part names, dimensions and face mapping consistent.
- `kit.py` is the best part: tube, sleeves, trousers, belt band, buckle plate, wraps and
  `shoe()` produced practical, mostly clean blocky clothes with little code. `scarf()` made a
  convincing hood-down shape.
- `hairdo.py` starter `spiky` plus a few `over`/`lay` rows gave a usable chunky hair silhouette
  fast; 58 locks was enough.
- `views.py --holes` found real issues by itself (hood covering the mouth was visible in the
  painted render; the hole check named hair gaps and flicker pairs precisely).
- `sheet.py lay`/`rough`/`take` and `face.py` are solid automation. `take` re-aligned the
  1024 painted sheet to the 4096 layout and removed colours that pieces never had (including
  the extra buckles the painter put on the belt strips).
- `export.py` produced FBX, GLB, manifest, `attach_to_rig.luau`, read back every piece in its
  place, and hit the 5000-triangle budget.

## What was slow or broken

- **Setup attachment:** `cloud_read_document` could not read the attached `cloud_setup.sh`
  (unavailable), so the setup was recreated with existing Blender 4.5.18 + a venv.
- **Image model limits:** `generate_image` gives one reference image only (the skill asks for
  two: rough + concept), 1 MP (1024 px) output rather than 2K/4K, and it returned a "busy"
  error once on the face. The 1024 sheet had to be upscaled to 4096, and the painted sheet
  added buckles on the belt strips and heavy wood-grain-like folds on the sand wraps.
- **Concept registration:** the model ignored the layout (views shifted left by 50-92 px and
  the fourth view became a front view, not the right side). The layout had to be adjusted by
  hand; `match.py` right-view numbers are not trustworthy on this concept.
- **Sheet colour drift:** `take` removed "added" colours from many pieces (100% of several
  hair locks and scalp, 94% of one sleeve); hair ended up mostly plain tone with blue ridges,
  not the hand-painted cel the skill expects.
- **Triangle budget:** built 6537 triangles (body 1514, hair 1566, clothes 3457), over the
  5000 blocky limit. `export.py` cut 1537 (24%; 14% of what is seen) and warned that soft
  shapes get lumpy. This should have been caught while building; the 58 small hauling locks
  and 928-triangle wraps were the main cost.
- **Holes:** final `--holes` still reports 2 tiny hair inside holes and 7 small sky gaps
  (about 0.01 sq studs each), 0 bare strips, 0 body-through-clothes, 0 flicker pairs.
- **Not run:** Roblox Studio import and in-game check. Matte look, texture upload,
  `attach_to_rig.luau` and animation are untested.

## Is it worth using for 55 characters and 6 guardians?

**Worth using as the base pipeline, but not yet as-is for 61 characters.**

The code side (layout, kit, hairdo, sheet, face, export) is strong and repeatable; the
cost is not the code, it is the image-model gaps and the hand fixing around them. For 61
characters you would need:

1. A proper image model with **two reference images and 2K/4K output** (the skill's own
   `references/image-models.md` says this; `generate_image` here is below that bar).
2. **One concept retry or a layout-preserving edit** to fix registration; otherwise every
   character needs the per-view `layout.json` adjustment.
3. **A triangle check while building** (not at export) to stay under 5000 without the
   warning; cost target is about body 1514 + hair 1400 + clothes 2000.
4. A short cleanup pass after `sheet.py take` for stray buckles/pattern folds and wrap
   texture noise.

With those four fixes, 61 characters is a reasonable production run (one artist-day per
batch of a few characters, one focused review pass each). Without them, each character
takes extra hand-fixing and the 5000 budget warning will cause visible shards in game.
Recommend a pilot of 3–5 characters with a 4K two-reference model before committing all 61.
