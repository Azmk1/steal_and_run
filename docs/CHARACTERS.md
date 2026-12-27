# CHARACTERS.md — the R15 characters and how to add more

This repo has a standard R15 display character and three standard R15 guardian
templates, all built from Roblox's mesh R15 rig:

- `Workspace.ExampleR15` — the static display example rig on the base, made from
  [`assets/ExampleR15.rbxm`](../assets/ExampleR15.rbxm).
- `ServerStorage.GuardianR15` — the zone 1 guardian template, made from
  [`assets/GuardianR15.rbxm`](../assets/GuardianR15.rbxm), with 9 accessory Parts.
- `ServerStorage.GuardianR15Zone2` — the zone 2 guardian template, made from
  [`assets/GuardianR15Zone2.rbxm`](../assets/GuardianR15Zone2.rbxm), with 10
  accessory Parts for a bigger, wider silhouette.
- `ServerStorage.GuardianR15Zone3` — the zone 3 guardian template, made from
  [`assets/GuardianR15Zone3.rbxm`](../assets/GuardianR15Zone3.rbxm), with 10
  accessory Parts for the tallest, thinnest silhouette.

`Guardians.luau` clones the matching template for each zone into
`Workspace.World.Guardians` at play time. All three use the same R15 body, the
same seven clips and the same colour states.

Walking units from a hatch (`docs/HATCH.md`) use the same rule with their own
accessories. `Hatch.luau` clones `ServerStorage.GuardianR15` for each unit rig
and calls `UnitLook.apply` (`src/shared/UnitLook.luau`). That tints the 15
standard R15 body parts to the variant colour, removes the guardian accessories
that came with the template (face, horns, chest plate, back fin, shoulder pads)
and adds the variant's own box-part accessories from `config.units[i].accessories`,
each welded to its R15 body part with a `WeldConstraint`. All three unit looks
live only in `config.luau`; nothing is hardcoded in the server script.
`tests/hatch.spec.luau` runs the R15 facing rules once per unit variant from
`assets/GuardianR15.rbxm`, and `tests/units.spec.luau` checks the accessories,
welds, body sizes and the no-leak cycle count.

## Unit looks

| Variant | Body | Headgear or hair | Torso piece | Small detail | Accessory Parts |
| --- | --- | --- | --- | --- | --- |
| `shadow` | rgb(90, 40, 160) | `HairTop`, `HairFringe` (dark violet, on `Head`) | `Cape` (deep purple) and `CoatLeft` / `CoatRight` lapels on `UpperTorso` | `Belt` and gold `Buckle` on `LowerTorso` | 7 |
| `noble` | rgb(128, 18, 30) | gold `CrownBand`, `CrownSpikeLeft`, `CrownSpikeRight` on `Head` | dark crimson `Mantle` on `UpperTorso`, `CoatTail` on `LowerTorso` | gold `Brooch` on `UpperTorso` | 6 |
| `tower` | rgb(0, 70, 60) | pale teal `Headband` on `Head` | bright teal `ChestPlate` on `UpperTorso` | silver `Blade` and dark `Hilt` on the back (`UpperTorso`) | 4 |

Each accessory has a `name`, a `weldTo` R15 body part, a `size`, an `offset`
from the weld part centre and a `color`. The limits are the rig gate limits:
10 accessory Parts or fewer, plain box `Part` with `Shape = Block`, at least 0.5
studs on every axis, `SmoothPlastic`, `Transparency = 0`, `Anchored = false`,
`Massless = true`, `CanCollide = false`, in the rig's `Accessories` folder. The
15 body parts are never added to, resized or replaced.

## The one rule

**The body is Roblox's standard R15 rig and only the accessories are ours.**

- Never build a body from Parts. Never import a custom mesh body.
- Keep the 15 canonical body parts, the `Humanoid`, the `HumanoidRootPart`
  and the 15 canonical `Motor6D` joints exactly as Roblox's R15 rig has them.
- Our work is only box-part accessories. Keep accessories to 10 Parts or
  fewer in total, `Shape = Block`, at least 0.5 studs on every axis, flat
  `SmoothPlastic`, at most three colours per accessory and at most one
  `Neon` accent.
- Do not add scripts, gameplay logic, R6 rigs or extra body parts.

## Exact files

| File | What it holds |
| --- | --- |
| `assets/ExampleR15.rbxm` | The static example character: standard R15 body, 15 `Motor6D` joints, standard attachments, and the `Accessories` folder with `Hat` and `Backpack` (6 accessory Parts). |
| `assets/GuardianR15.rbxm` | Zone 1 guardian template, also the unit rig template: standard R15 body, 15 `Motor6D` joints, standard attachments, and 9 box-part guardian accessories (replaced at unit spawn by the variant look). |
| `assets/GuardianR15Zone2.rbxm` | Zone 2 guardian template: same body and joints, 10 box-part accessories for a wider, bigger silhouette. |
| `assets/GuardianR15Zone3.rbxm` | Zone 3 guardian template: same body and joints, 10 box-part accessories for a tall, thin silhouette. |
| `tools/build_guardian_rig.luau` | Rebuilds all three guardian `.rbxm` templates from the example rig pattern (`lune run tools/build_guardian_rig.luau`). |
| `default.project.json` | Maps `ExampleR15.rbxm` to `Workspace.ExampleR15` and all three guardian `.rbxm` files to `ServerStorage`. |
| `tests/rig.spec.luau` | The R15 rig gate. Checks every rig in the real place, requires all three guardian rigs under `ServerStorage`, checks their silhouettes, prints rig counts, and fails a bad rig or a place with no rig. |
| `src/shared/UnitLook.luau` | Builds a unit variant's look on a cloned R15 rig: body tint, template accessories removed, config accessories added as box `Part`s in `Accessories` and welded with `WeldConstraint`. |
| `tests/units.spec.luau` | Unit look checks: R15 (never R6), 15 body parts unchanged, every accessory welded to its R15 part, accessory count per variant matches config, distinct colours and silhouettes, no part leak over 20 spawn/despawn cycles, bad-accessory config rejection. |
| `scripts/verify.py` | Runs the rig gate in the full verify step. |
| `docs/CHARACTERS.md` | This file. |

## Where the accessories live

In Studio all accessories live under the rig's **`Accessories`** folder.

ExampleR15 (static display):

```
Workspace
  ExampleR15                  -- Model (the display rig)
    Humanoid                  -- RigType = R15
    HumanoidRootPart          -- anchored, transparent
    Head, UpperTorso, ...     -- 15 standard R15 body parts
    Accessories               -- Folder
      Hat                     -- Model, 3 Parts
      Backpack                -- Model, 3 Parts
```

GuardianR15 (zone 1 guardian; zones 2 and 3 use `GuardianR15Zone2` and `GuardianR15Zone3` with the same body and different accessories):

```
ServerStorage
  GuardianR15                 -- Model (cloned for zone 1 at play time)
    Humanoid                  -- RigType = R15, Animator under it
    HumanoidRootPart          -- anchored at (0, 3, 0), transparent
    Head, UpperTorso, ...     -- 15 standard R15 body parts, resting green
    Accessories               -- Folder
      Horns                   -- Model: HornLeft, HornRight (2 dark Parts)
      Face                    -- Model: Brow, EyeLeft, EyeRight (1 dark, 2 white Parts)
      Armor                   -- Model: ShoulderPadLeft, ShoulderPadRight, ChestPlate, BackFin (4 Parts)
```

`GuardianR15` has **9 accessory Parts**; zones 2 and 3 each have **10** (under
the limit of 10). Every accessory Part is a plain `Part` with `Shape = Block`,
at least 0.5 studs on every axis, `SmoothPlastic`, `Anchored = false`,
`Massless = true`, `CanCollide = false`, and is held by a `WeldConstraint` to a
body part. The body parts stay `Anchored = true` in the template. At play time
the root stays anchored, the body parts unanchor so the R15 `Motor6D` joints and
clips can move the limbs, and the welds carry the accessories.

Silhouette sizes (width x height in studs): zone 1 is 4.50 x 6.25, zone 2 is
6.90 x 6.80 (bigger and wider), and zone 3 is 4.00 x 7.55 (tallest and
thinnest). The gate checks these bounds.

## Guardian colour and face

- At rest (`asleep`) the body parts and shoulder pads are green `rgb(84, 190, 110)`.
- When it wakes the same parts turn red `rgb(230, 64, 64)`.
- While returning home they turn grey-blue `rgb(160, 170, 190)`.
- Horns and brow are dark `rgb(28, 36, 50)`, eyes are white, the chest plate is gold
  `rgb(255, 214, 64)`. The colours live in `WorldPlan.GUARDIAN_STATES` and the fixed
  accessory colours are set by `tools/build_guardian_rig.luau`.

## Attachment points

Use the standard R15 attachment points on the body as mount points:

| Accessory | Body attachment point | Parent part | Local CFrame | Used by |
| --- | --- | --- | --- | --- |
| Example hat | `HatAttachment` | `Head` | `(0, 0.6, 0)` | `ExampleR15.Accessories.Hat` |
| Example backpack | `BodyBackAttachment` | `UpperTorso` | `(0, -0.2, 0.5)` | `ExampleR15.Accessories.Backpack` |
| Guardian horns and face | Head top / front | `Head` | placed around the head | `GuardianR15.Accessories.Horns`, `.Face` |
| Guardian shoulder pads | Arm top | `LeftUpperArm`, `RightUpperArm` | placed on the shoulder top | `GuardianR15.Accessories.Armor` |
| Guardian plate and fin | Torso front / back | `UpperTorso` | placed on the torso front / back | `GuardianR15.Accessories.Armor` |
| Front item (future) | `BodyFrontAttachment` | `UpperTorso` | `(0, -0.2, -0.5)` | none yet |
| Hand item (future) | `LeftGripAttachment` / `RightGripAttachment` | `LeftHand` / `RightHand` | `(0, -0.15, 0)` | none yet |

## How to add a character

1. Open `build/game.rbxl` or the repo in Studio and copy
   `Workspace.ExampleR15` or `ServerStorage.GuardianR15` as the pattern. Keep
   the 15 body parts, `Humanoid`, `HumanoidRootPart` and 15 `Motor6D` joints unchanged.
2. Rename the copy and set the new `HumanoidRootPart` CFrame. The example display
   root is at `(16, 3, -1.2)`. The guardian template root is at `(0, 3, 0)`, with
   feet at `y = 0` and facing `-Z`.
3. For a static display, anchor the body parts. For a live R15 unit, keep only
   `HumanoidRootPart` anchored, unanchor the other body parts, and leave the
   accessory welds in place.
4. Add accessories under the copy's `Accessories` folder, not directly under
   the rig. Use plain `Part` objects with `Shape = Block`. Keep 10 accessory
   Parts or fewer in total.
5. Weld each accessory Part to a body part with a `WeldConstraint`.
6. If you change either rig asset, run:

   ```sh
   export PATH="$HOME/.rokit/bin:$PATH"
   python3 scripts/verify.py
   ```

   The rig gate must print every rig with 15 body parts, 15 `Motor6D` joints and
   a facing dot of 0.99 or more. A rig with a missing part, hand-built body,
   missing joint, wrong joint link, turned Head or more than 10 accessory
   Parts fails the gate.

## What the rig gate checks

`tests/rig.spec.luau` scans every `Model` with a `Humanoid` in the built
place. It checks:

- at least one rig exists (zero rigs is a gate failure);
- the built place has all three guardian rigs (`GuardianR15`, `GuardianR15Zone2`, `GuardianR15Zone3`) under `ServerStorage`;
- the three guardian silhouettes differ as required: zone 2 is wider and taller than zone 1, and zone 3 is the tallest and thinnest;
- the rig has a `Humanoid` and a `HumanoidRootPart`;
- exactly the 15 canonical R15 body parts, all direct children of the rig;
- all 15 body parts are Roblox mesh parts (`MeshPart`, or the R15 `Head` with
  its `SpecialMesh`);
- exactly the 15 canonical `Motor6D` joints, each linking the standard pair
  of parts (including `Root`: `HumanoidRootPart` to `LowerTorso`);
- `Head` and `UpperTorso` face the same way (facing dot 0.99 or more);
- accessory Parts stay in the rig's `Accessories` folder, are plain `Part`
  boxes, at least 0.5 studs on every axis, and 10 Parts or fewer in total.

To test the gate against a temporary bad copy without touching the real place,
set `STEAL_PLACE_PATH`:

```sh
STEAL_PLACE_PATH=build/game_bad_head.rbxl lune run tests/rig.spec.luau
```

The gate fails the copy with
`Head faces away from the torso: facing dot is -1.000, needs 0.99 or more`.
Delete the copy after the check.

## What only Studio can confirm

The headless gate proves structure, facing math and silhouette bounds, not
rendering. Open `build/game.rbxl` in Studio to confirm the R15 body meshes load
with the expected colours, each zone's accessories sit correctly on the body and
are easy to tell apart from far away, the display rig is visible from spawn, and
none of the three guardians falls, slides, or shows a name/health bar at Play.
Studio is also the only place to see the clips play and blend (foot sliding,
snap between clips, and how the strike reads at phone distance).
