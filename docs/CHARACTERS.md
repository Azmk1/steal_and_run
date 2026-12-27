# CHARACTERS.md — the R15 characters and how to add more

This repo has two standard R15 characters, both built from Roblox's mesh R15 rig:

- `Workspace.ExampleR15` — the static display example rig on the base, made from
  [`assets/ExampleR15.rbxm`](../assets/ExampleR15.rbxm).
- `ServerStorage.GuardianR15` — the zone 1 gameplay guardian template, made from
  [`assets/GuardianR15.rbxm`](../assets/GuardianR15.rbxm). `Guardians.luau` clones
  it into `Workspace.World.Guardians` at play time. Zones 2 and 3 keep the plain
  box-part guardians from `WorldPlan.guardianTemplate` for now; only zone 1 is R15.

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
| `assets/GuardianR15.rbxm` | The zone 1 guardian template: standard R15 body, 15 `Motor6D` joints, standard attachments, and the `Accessories` folder with 9 box-part guardian Parts. |
| `tools/build_guardian_rig.luau` | Rebuilds `assets/GuardianR15.rbxm` from the example rig pattern (`lune run tools/build_guardian_rig.luau`). |
| `default.project.json` | Maps `ExampleR15.rbxm` to `Workspace.ExampleR15` and `GuardianR15.rbxm` to `ServerStorage.GuardianR15`. |
| `tests/rig.spec.luau` | The R15 rig gate. Checks both rigs in the real place, requires `GuardianR15` under `ServerStorage`, prints rig counts, and fails a bad rig or a place with no rig. |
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

GuardianR15 (zone 1 gameplay guardian):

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

`GuardianR15` has **9 accessory Parts** (under the limit of 10). Every accessory
Part is a plain `Part` with `Shape = Block`, at least 0.5 studs on every axis,
`SmoothPlastic`, `Anchored = false`, `Massless = true`, `CanCollide = false`, and
is held by a `WeldConstraint` to a body part. The body parts stay `Anchored = true`
in the template. At play time the root stays anchored, the body parts unanchor so
the R15 `Motor6D` joints and clips can move the limbs, and the welds carry the
accessories.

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
- the built place has `GuardianR15` under `ServerStorage`;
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

The headless gate proves structure and facing math, not rendering. Open
`build/game.rbxl` in Studio to confirm the R15 body meshes load with the
expected colours, the guardian horns, brow, eyes, shoulder pads, chest plate and
back fin sit correctly on the body, the display rig is visible from spawn, and
the zone 1 guardian does not fall, slide, or show a name/health bar at Play.
Studio is also the only place to see the clips play and blend (foot sliding,
snap between clips, and how the strike reads at phone distance).
