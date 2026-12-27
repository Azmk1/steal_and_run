"""Verify gate for the steal-and-run template. Stdlib Python 3.10+.

Run from the game folder:
    python scripts/verify.py
    uv run --no-project python scripts/verify.py

What: one stop/go gate for the game. Every step prints what it protects, so a
stranger's AI can tell what it broke.
Reads: required project files, rokit.toml tools on PATH (selene, lune, rojo),
config.luau, src/, tests/ and build/game.rbxl.
Calls: selene lint, lune tests/rules.spec.luau, lune tests/economy.spec.luau,
animation table check, animation spec, sound cue build (when cues are missing),
sound table check, sound spec, wake spec, HUD spec, pack index spec, hatch
spec, unit looks spec, rojo build into build/game.rbxl, place spec, rig spec. It does not run
the Roblox engine.
"""
from __future__ import annotations
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "game.rbxl"
BINARY_MAGIC = b"<roblox!\x89\xff\r\n\x1a\n"
TOOLS = ("selene", "lune", "rojo")
REQUIRED_FILES = [
    "AGENTS.md", "README.md", "docs/CONFIG.md", "docs/HOW_TO_CHANGE.md", "docs/CHARACTERS.md",
    "assets/ExampleR15.rbxm", "assets/GuardianR15.rbxm", "assets/GuardianR15Zone2.rbxm", "assets/GuardianR15Zone3.rbxm",
    "config.luau", "default.project.json", "rokit.toml", "selene.toml",
    "src/shared/Rules.luau", "src/shared/WorldPlan.luau", "src/shared/GuardianAnimations.luau", "src/shared/Sound.luau",
    "src/shared/Format.luau", "src/shared/HudLayout.luau", "src/shared/UnitLook.luau", "src/shared/UnitPanel.luau",
    "src/server/init.server.luau", "src/server/World.luau",
    "src/server/PlayerData.luau", "src/server/Plots.luau", "src/server/Items.luau",
    "src/server/Guardians.luau", "src/server/Economy.luau", "src/server/Sound.luau", "src/client/init.client.luau",
    "src/server/Hatch.luau", "src/server/VFX.luau", "src/shared/HatchCore.luau",
    "tests/rules.spec.luau", "tests/economy.spec.luau", "tests/place.spec.luau",
    "tests/rig.spec.luau", "tests/animation.spec.luau", "tests/sound.spec.luau", "tests/wake.spec.luau",
    "tests/hud.spec.luau", "tests/index.spec.luau", "tests/hatch.spec.luau", "tests/units.spec.luau", "tests/units_panel.spec.luau",
    "tools/animation_check.py", "docs/guardian_clips.json", "docs/guardian_asset_ids.json",
    "tools/sound_check.py", "tools/build_sound_cues.sh", "tools/upload_sound_cues.py", "docs/sounds.json",
    "docs/SOUND.md", "docs/HUD.md", "docs/INDEX.md", "docs/HATCH.md",
]
CUE_FILES = [
    "assets/sounds/pack_take.wav", "assets/sounds/guardian_wake.wav", "assets/sounds/caught.wav",
    "assets/sounds/deposit.wav", "assets/sounds/rebirth.wav", "assets/sounds/upgrade.wav",
    "assets/sounds/music.wav",
]


def fail(message: str) -> int:
    print(f"FAIL: {message}", file=sys.stderr)
    return 1


def run(command: list[str], label: str, protects: str) -> int:
    result = subprocess.run(command, cwd=ROOT)
    if result.returncode != 0:
        print(
            f"FAIL: {label} exited with code {result.returncode}. "
            f"This breaks: {protects}",
            file=sys.stderr,
        )
        return result.returncode or 1
    return 0


def main() -> int:
    print("Verify gate: steal-and-run template")
    missing = [name for name in REQUIRED_FILES if not (ROOT / name).is_file()]
    if missing:
        return fail("missing required files: " + ", ".join(missing) + ". This breaks: the documented template layout")
    print("  pass  required files exist (protects: AGENTS.md, docs, game scripts and tests are all present)")

    tools: dict[str, str] = {}
    for name in TOOLS:
        path = shutil.which(name)
        if not path:
            return fail(f"{name} not found on PATH. Run: rokit install. This breaks: the gate cannot lint, test or build")
        tools[name] = path

    code = run(
        [tools["selene"], "config.luau", "src", "tests"],
        "selene lint",
        "Luau code parses and has no lint errors in config, src and tests",
    )
    if code != 0:
        return code
    print("  pass  selene lint (protects: no syntax or lint errors in game code)")

    code = run(
        [tools["lune"], "run", "tests/rules.spec.luau"],
        "rules checks",
        "config validity, free packs only, no PvP, speeds, timing and economy rules",
    )
    if code != 0:
        return code
    print("  pass  rules checks (protects: config defaults and pure game rules)")

    code = run(
        [tools["lune"], "run", "tests/economy.spec.luau"],
        "economy checks",
        "the first five minutes: first deposit, first upgrade, second zone, rising income and fair upgrade costs",
    )
    if code != 0:
        return code
    print("  pass  economy checks (protects: the first five minutes a new player feels)")

    code = run(
        [sys.executable, "tools/animation_check.py", "--path", "docs/guardian_clips.json"],
        "animation table check",
        "R15 joint names, timing, loop, priority, wind-up, hold and beats from vault docs/ANIMATION.md",
    )
    if code != 0:
        return code
    print("  pass  animation table check (protects: every guardian clip follows the animation rules)")

    code = run(
        [tools["lune"], "run", "tests/animation.spec.luau"],
        "clip map checks",
        "one clip id per role, approved uploaded asset ids and clip table metadata",
    )
    if code != 0:
        return code
    print("  pass  clip map checks (protects: the guardian reads each track from the clip map)")

    missing_cues = [name for name in CUE_FILES if not (ROOT / name).is_file()]
    if missing_cues:
        code = run(
            ["bash", "tools/build_sound_cues.sh"],
            "sound cue build",
            "the six short ffmpeg cues and the music bed under assets/sounds used by the sound table check",
        )
        if code != 0:
            return code
        print("  pass  sound cues built (protects: the sound table check can read every cue file)")

    code = run(
        [sys.executable, "tools/sound_check.py", "--path", "docs/sounds.json"],
        "sound table check",
        "every sound moment has a slot, volume inside limits, playback speed, group and under-1-second cue",
    )
    if code != 0:
        return code
    print("  pass  sound table check (protects: no moment is missing a sound slot or over a volume limit)")

    code = run(
        [tools["lune"], "run", "tests/sound.spec.luau"],
        "sound controller checks",
        "three SoundService groups, config volumes, silent fallback logs once, never throws, wake sound once per wake",
    )
    if code != 0:
        return code
    print("  pass  sound controller checks (protects: sound never errors or blocks gameplay)")

    code = run(
        [tools["lune"], "run", "tests/wake.spec.luau"],
        "guardian wake-chain checks",
        "headless wake chain: clip map track, Animator under Humanoid, IsPlaying, held one-shot, wake sound once and chase only after wake ends",
    )
    if code != 0:
        return code
    print("  pass  guardian wake-chain checks (protects: the wake chain cannot throw or skip a track start)")

    code = run(
        [tools["lune"], "run", "tests/hud.spec.luau"],
        "HUD checks",
        "one number formatter, every HUD button has a real handler, touch targets 44 px, text 14 px, contrast 4.5:1, 812 x 375 safe area and keep-out zones",
    )
    if code != 0:
        return code
    print("  pass  HUD checks (protects: no dead HUD button, one formatter, readable phone layout)")

    code = run(
        [tools["lune"], "run", "tests/index.spec.luau"],
        "pack index checks",
        "pack list in config, found-list normalize rule, one mark per take, every pack shown and unfound never named, saved and kept through rebirth",
    )
    if code != 0:
        return code
    print("  pass  pack index checks (protects: found packs are saved, shown and kept through rebirth)")

    code = run(
        [tools["lune"], "run", "tests/hatch.spec.luau"],
        "hatch and unit checks",
        "3 unit variants, hatch only on own-plot deposit, 8 s timing with rip and burst, income per variant, 6-rig cap, save version 3 and old saves, units kept through rebirth, rig count on leave and respawn, throttled walking AI, R15 facing for every unit, HUD UNITS readout",
    )
    if code != 0:
        return code
    print("  pass  hatch and unit checks (protects: packs hatch into saved walking units on your own plot)")

    code = run(
        [tools["lune"], "run", "tests/units.spec.luau"],
        "unit looks checks",
        "every unit variant is R15 (never R6), 15 body parts, welded box accessories from config, no resized or replaced body part, distinct variant looks, and no part leak over 20 spawn/despawn cycles",
    )
    if code != 0:
        return code
    print("  pass  unit looks checks (protects: unit characters stay R15 with accessories only)")

    code = run(
        [tools["lune"], "run", "tests/units_panel.spec.luau"],
        "units panel checks",
        "UNITS button and panel in the safe area, page count for 0/1/4/5/6 units, 14 px rows, footer total equal to the sum of unit incomes, empty state, income readout, and units data flow",
    )
    if code != 0:
        return code
    print("  pass  units panel checks (protects: every unit you own is visible with its income)")

    BUILD.parent.mkdir(exist_ok=True)
    if BUILD.exists():
        BUILD.unlink()
    code = run(
        [tools["rojo"], "build", "default.project.json", "-o", str(BUILD.relative_to(ROOT))],
        "place build",
        "the Rojo project maps config, server, shared and client into one place file",
    )
    if code != 0:
        return code
    if BUILD.read_bytes()[:len(BINARY_MAGIC)] != BINARY_MAGIC:
        return fail("built place does not start with the binary .rbxl header. This breaks: a place file Studio can open")
    print("  pass  place builds as a binary .rbxl (protects: Studio can open build/game.rbxl)")

    code = run(
        [tools["lune"], "run", "tests/place.spec.luau"],
        "place structure checks",
        "the built place contains Config, Rules, every server module and the client script",
    )
    if code != 0:
        return code
    print("  pass  place structure checks (protects: the built place has the full script tree)")

    code = run(
        [tools["lune"], "run", "tests/rig.spec.luau"],
        "R15 rig facing checks",
        "the R15 rule: Humanoid, 15 mesh body parts, 15 Motor6D joints, Head facing the torso and box accessories in a folder",
    )
    if code != 0:
        return code
    print("  pass  R15 rig facing checks (protects: no bad R15 rig can ship later)")

    print("PASS: steal-and-run template verify gate")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
