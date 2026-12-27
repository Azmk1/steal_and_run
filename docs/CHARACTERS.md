# CHARACTERS.md — the example R15 character and how to add more

This repo has one example R15 character, `Workspace.ExampleR15`, built in
[`assets/ExampleR15.rbxm`](../assets/ExampleR15.rbxm) and mapped into the
place by [`default.project.json`](../default.project.json). It stands on the
base in front of the gap between plots 4 and 5 as a static display, not as a
gameplay unit.

## The one rule

**The body is Roblox's standard R15 rig and only the accessories are ours.**

- Never build a body from Parts. Never import a custom mesh body.
- Keep the 15 canonical body parts, the `Humanoid`, the `HumanoidRootPart`
  and the 15 canonical `Motor6D` joints exactly as Roblox's R15 rig has them.
- Our work is only box-part accessories (hat, backpack, and future extras).
  Keep accessories to 10 Parts or fewer in total, `Shape = Block`, at least
  0.5 studs on every axis, flat `SmoothPlastic`, at most three colours per
  accessory and at most one `Neon` accent.
- Do not add scripts, gameplay logic, R6 rigs or extra body parts.

## Exact files

| File | What it holds |
| --- | --- |
| `assets/ExampleR15.rbxm` | The whole example character: standard R15 body, 15 `Motor6D` joints, standard attachments, and the `Accessories` folder with `Hat` and `Backpack`. |
| `default.project.json` | Maps `assets/ExampleR15.rbxm` to `Workspace.ExampleR15`. |
| `tests/rig.spec.luau` | The R15 rig gate. Checks the real place, prints the rig counts, and fails a bad rig or a place with no rig. |
| `scripts/verify.py` | Runs the rig gate in the full verify step. |
| `docs/CHARACTERS.md` | This file. |

## Where the accessories live

In Studio the accessories live under the rig's **`Accessories`** folder:

```
Workspace
  ExampleR15                  -- Model (the display rig)
    Humanoid                  -- RigType = R15
    HumanoidRootPart          -- anchored, transparent
    Head, UpperTorso, ...     -- 15 standard R15 body parts
    Accessories               -- Folder
      Hat                     -- Model, 3 Parts
        HatBrim
        HatCrown
        HatBand
      Backpack                -- Model, 3 Parts
        BackpackBody
        BackpackPocket
        BackpackBand
```

The source of both accessory models is the same file,
`assets/ExampleR15.rbxm`. There are 6 accessory Parts in total, under the
limit of 10. Each accessory has three colours and one `Neon` accent. The
accessory Parts are `Anchored = false`, `Massless = true`, `CanCollide = false`
and welded with `WeldConstraint` to the body or to the accessory root part, so
they follow the body when a builder copies the rig and unanchors it for play.
The body parts stay `Anchored = true` in this display copy.

## Attachment points

Use the standard R15 attachment points on the body as the mount points:

| Accessory | Body attachment point | Parent part | Local CFrame | Used by |
| --- | --- | --- | --- | --- |
| Hat | `HatAttachment` | `Head` | `(0, 0.6, 0)` | `Accessories.Hat` |
| Backpack | `BodyBackAttachment` | `UpperTorso` | `(0, -0.2, 0.5)` | `Accessories.Backpack` |
| Front item (future) | `BodyFrontAttachment` | `UpperTorso` | `(0, -0.2, -0.5)` | none yet |
| Hair (future) | `HairAttachment` | `Head` | `(0, 0.6, 0)` | none yet |
| Hand item (future) | `LeftGripAttachment` / `RightGripAttachment` | `LeftHand` / `RightHand` | `(0, -0.15, 0)` | none yet |

The example positions its accessories from those points:

- `Hat` sits on `Head.HatAttachment`: `HatBrim` is 2.8 x 0.5 x 2.8 studs,
  `HatCrown` is 2.2 x 0.9 x 2.2, `HatBand` is 2.3 x 0.5 x 2.3.
- `Backpack` sits on `UpperTorso.BodyBackAttachment`: `BackpackBody` is
  1.8 x 2.2 x 1.0 studs, `BackpackPocket` is 1.4 x 0.8 x 0.5, `BackpackBand`
  is 1.86 x 0.5 x 1.06.

The rig also keeps the other standard R15 attachments (`NeckAttachment`,
`FaceFrontAttachment`, collar and waist points, and the limb rig attachments)
for future accessories and animation.

## How to add a character

1. Open `build/game.rbxl` or the repo in Studio and copy
   `Workspace.ExampleR15` as the pattern. Keep the 15 body parts, `Humanoid`,
   `HumanoidRootPart` and 15 `Motor6D` joints unchanged.
2. Rename the copy and set the new `HumanoidRootPart` CFrame. The current
   display root is at `(16, 3, -1.2)`, so its feet sit at `y = 0` on the base
   and it faces `-Z` toward spawn.
3. For a static display, anchor the body parts. For a live character, unanchor
   the body parts and leave the accessory welds in place.
4. Add accessories under the copy's `Accessories` folder, not directly under
   the rig. Use plain `Part` objects with `Shape = Block`. Place each
   accessory root from the body attachment world CFrame (`Head.CFrame *
   Head.HatAttachment.CFrame` or `UpperTorso.CFrame *
   UpperTorso.BodyBackAttachment.CFrame`).
5. Weld each accessory root to the body part with a `WeldConstraint`, and weld
   the other parts of the accessory to its root. Keep 10 accessory Parts or
   fewer in total.
6. If you change `assets/ExampleR15.rbxm`, run:

   ```sh
   export PATH="$HOME/.rokit/bin:$PATH"
   python3 scripts/verify.py
   ```

   The rig gate must print the rig with 15 body parts, 15 `Motor6D` joints and
   a facing dot of 0.99 or more. A rig with a missing part, hand-built body,
   missing joint, wrong joint link, turned Head or more than 10 accessory
   Parts fails the gate.

## What the rig gate checks

`tests/rig.spec.luau` scans every `Model` with a `Humanoid` in the built
place. It checks:

- at least one rig exists (zero rigs is a gate failure);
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
expected colours, the hat and backpack sit correctly on the body, the display
is visible from spawn, and the Humanoid does not fall or show a name/health
bar at Play. The body is anchored and Humanoid speed is zero in this display
copy.
