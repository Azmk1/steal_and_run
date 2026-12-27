# ANIMATION.md — guardian R15 clips

All three zone guardians use the same seven R15 clips through one animation
module, with the zone index passed as a parameter. The rules come from the vault
`Blue412/vfx-r-scheme` main `docs/ANIMATION.md`: one clip map role -> clip id,
the Animator under the Humanoid, check `track.IsPlaying` after `Play`, hold the
state that started a one-shot until `Stopped` (or `Length + 0.1 s`), and stop an
old loop with the same 0.08 to 0.15 s fade before starting the next.

## Clips

The clip table is [`guardian_clips.json`](guardian_clips.json). The uploaded
asset ids are in [`guardian_asset_ids.json`](guardian_asset_ids.json), the clip
map is `config.guardianClips`, and metadata is mirrored in
`src/shared/GuardianAnimations.luau`.

| Role | Clip name | Length | Loop | Priority | Uploaded asset id |
| --- | --- | --- | --- | --- | --- |
| idle | `GuardianR15_Idle` | 2.0 s | yes | Idle (1) | `75548162677739` |
| wake | `GuardianR15_Wake` | 0.5 s | no | Movement (2) | `139503707780641` |
| chase | `GuardianR15_Chase` | 0.6 s | yes | Movement (2) | `98608705641126` |
| strike | `GuardianR15_Strike` | 0.75 s | no | Action (3) | `97699503611642` |
| carry | `GuardianR15_Carry` | 0.8 s | yes | Movement (2) | `108531676191817` |
| run | `GuardianR15_Run` | 0.6 s | yes | Movement (2) | `99669465243878` |
| celebrate | `GuardianR15_Celebrate` | 1.4 s | no | Action (3) | `73169601368028` |

`idle`, `wake`, `chase`, `strike` and `carry` are the guardian clips requested
for this job. `run` and `celebrate` are in the table and uploaded because the
vault's `tools/animation_check.py` requires all seven roles; `run` is used for
the empty-handed return home and `celebrate` is available for a future win
moment but is not wired into the guardian loop yet.

Strike beats: `ready` at 0 s, `windup` at 0.15 s, `hit` at 0.30 s with a root
drop, and `hold` at 0.75 s after rising part-way. Neck keys stay within 25
degrees. The carry clip leans forward with both arms low and heavy steps, for
dragging the taken pack home after a catch.

## Wiring

`src/shared/GuardianAnimations.luau` is the one controller for all three
guardians; `GuardianAnimations.new(zoneIndex, humanoid, clipMap, runtime)` takes
the zone index. It reads each track from the shared clip map by role, loads it
on the `Animator` found under the `Humanoid` (and creates the `Animator` under
the `Humanoid` when missing), sets priority and loop flags, and checks
`IsPlaying` after every `Play`. The wake and strike one-shots hold their state
until `Stopped` or `Length + 0.1 s`. The server state machine in
`src/server/Guardians.luau` moves from awake to chase only in the wake callback,
and from strike to carry only in the strike callback. `tests/animation.spec.luau`
loads all seven tracks for every zone, and `tests/wake.spec.luau` runs the wake
chain for every zone (1 to `config.zoneCount`) and fails if any zone throws, has
a missing clip id, or has a wake track that never starts.

## Check commands

```sh
python3 tools/animation_check.py --path docs/guardian_clips.json
lune run tests/wake.spec.luau
lune run tests/animation.spec.luau
```

`tools/animation_check.py` is the vault checker copied into this repo unchanged
so the gate can run it offline. `tools/build_guardian_animations.py` rebuilds
the `.rbxmx` KeyframeSequence files and the clip table; `tools/upload_guardian_animations.py`
uploads them with the Open Cloud Assets API under the Steal and Run owner
(user 99454012, universe 10795558420) and records the ids.

## What only Studio can confirm

Headless checks prove joint names, timing, loop flags, priorities, beats, the
clip map, the upload ids and the wake chain logic for all three zones. They do
not prove how the clips look or feel. In Studio, on a phone, check in every
zone: idle loops with feet planted; wake plays once, turns the guardian red and
only then starts chase; chase loops while moving; strike shows wind-up, hit and
hold at phone distance; after a catch the guardian drags the pack home with
carry and then returns to green idle.
