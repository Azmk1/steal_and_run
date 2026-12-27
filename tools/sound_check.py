"""Check the sound table docs/sounds.json against the sound rules.

    python3 tools/sound_check.py --path docs/sounds.json
    python3 tools/sound_check.py --self-check

Stdlib only. Every required moment must have one entry with a slot, a volume,
a playback speed and one of the effects, rewards or music groups. Volumes must
stay inside the group limits, playback speed inside 0.5 to 1.5, and any cue file
listed must exist and be 1 second or shorter. An empty id is allowed: it means
the silent fallback is active. This checks the table, not real playback, loudness,
overlap or the mix on a phone. Exits 1 on any FAIL.
"""
from __future__ import annotations

import argparse
import copy
import json
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
EPS = 1e-6

# moment: (slot, required group, max volume, looped expected)
MOMENTS = {
    "pack_take": ("packTake", "effects", 0.9, False),
    "guardian_wake": ("guardianWake", "effects", 0.9, False),
    "caught": ("caught", "effects", 0.9, False),
    "deposit": ("deposit", "rewards", 0.9, False),
    "rebirth": ("rebirth", "rewards", 0.9, False),
    "upgrade": ("upgrade", "rewards", 0.9, False),
    "music": ("music", "music", 0.5, True),
}
GROUPS = {
    "effects": ("Effects", 0.9),
    "rewards": ("Rewards", 0.9),
    "music": ("Music", 0.5),
}
SPEED_MIN = 0.5
SPEED_MAX = 1.5
CUE_MAX_SECONDS = 1.0


def is_num(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def check_data(data, root: Path | None = None):
    root = root or ROOT
    if not isinstance(data, dict) or not isinstance(data.get("sounds"), list):
        return "bad sound table: JSON root needs a sounds list", 1

    failures = []
    lines = []

    def fail(detail, fix):
        failures.append((detail, fix))

    groups = data.get("groups")
    if not isinstance(groups, dict):
        fail("groups must be an object with effects, rewards and music", "add groups effects, rewards and music")
        groups = {}
    for key, (object_name, max_volume) in GROUPS.items():
        group = groups.get(key)
        if not isinstance(group, dict):
            fail(f"group {key} missing", f"add group {key} with object {object_name} and a volume")
            continue
        if group.get("object") != object_name:
            fail(f"group {key} object is {group.get('object')!r}, expected {object_name!r}", f"set object to {object_name}")
        volume = group.get("volume")
        if not is_num(volume) or not (0 <= volume <= max_volume + EPS):
            fail(f"group {key} volume {volume!r} outside 0 to {max_volume:g}", f"set group {key} volume between 0 and {max_volume:g}")

    sounds = data["sounds"]
    seen = set()
    for entry in sounds:
        if not isinstance(entry, dict):
            fail("sound entry is not an object", "use an object with moment, slot, id, volume, playbackSpeed and group")
            continue
        moment = entry.get("moment")
        if moment not in MOMENTS:
            fail(f"unknown moment {moment!r}", "use one of: " + ", ".join(MOMENTS))
            continue
        if moment in seen:
            fail(f"duplicate sound slot for moment {moment}", f"keep only one entry for {moment}")
        seen.add(moment)
        slot, required_group, max_volume, looped_expected = MOMENTS[moment]

        if entry.get("slot") != slot:
            fail(f"{moment}: slot {entry.get('slot')!r} does not match {slot!r}", f"set slot to {slot}")

        asset_id = entry.get("id")
        if not isinstance(asset_id, str):
            fail(f"{moment}: id must be a string", "use \"\" for silent fallback or rbxassetid://<digits>")
        elif asset_id and not asset_id.startswith("rbxassetid://") or asset_id.startswith("rbxassetid://") and not asset_id[len("rbxassetid://"):].isdigit():
            fail(f"{moment}: id {asset_id!r} is not empty or rbxassetid://<digits>", "leave id empty or use the uploaded rbxassetid://<digits>")

        volume = entry.get("volume")
        if not is_num(volume):
            fail(f"{moment}: volume must be a number", f"set volume between 0 and {max_volume:g}")
        elif not (0 <= volume <= max_volume + EPS):
            fail(f"{moment}: volume {volume:g} outside 0 to {max_volume:g} for group {required_group}", f"set volume between 0 and {max_volume:g}")

        speed = entry.get("playbackSpeed")
        if not is_num(speed):
            fail(f"{moment}: playbackSpeed must be a number", "set playbackSpeed between 0.5 and 1.5")
        elif not (SPEED_MIN - EPS <= speed <= SPEED_MAX + EPS):
            fail(f"{moment}: playbackSpeed {speed:g} outside {SPEED_MIN:g} to {SPEED_MAX:g}", "set playbackSpeed between 0.5 and 1.5")

        group = entry.get("group")
        if group not in GROUPS:
            fail(f"{moment}: missing or unknown group {group!r}", f"set group to {required_group}")
        elif group != required_group:
            fail(f"{moment}: group {group!r} is wrong, expected {required_group!r}", f"set group to {required_group}")

        looped = entry.get("looped")
        if not isinstance(looped, bool):
            fail(f"{moment}: looped must be true or false", f"set looped to {str(looped_expected).lower()}")
        elif looped != looped_expected:
            fail(f"{moment}: looped is {str(looped).lower()}, expected {str(looped_expected).lower()}", f"set looped to {str(looped_expected).lower()}")

        cue = entry.get("file")
        duration = entry.get("durationSeconds")
        if cue not in (None, ""):
            if not isinstance(cue, str):
                fail(f"{moment}: file must be a path string", "use a relative path like assets/sounds/pack_take.wav")
            else:
                path = root / cue
                if not path.is_file():
                    fail(f"{moment}: cue file {cue} is missing", "run bash tools/build_sound_cues.sh or clear the file field")
                elif path.suffix.lower() != ".wav":
                    fail(f"{moment}: cue file {cue} is not a .wav", "use a .wav cue under assets/sounds")
                else:
                    try:
                        with wave.open(str(path), "rb") as wav:
                            seconds = wav.getnframes() / float(wav.getframerate())
                    except (wave.Error, OSError, ZeroDivisionError) as error:
                        fail(f"{moment}: cannot read cue file {cue}: {error}", "rebuild the cue with tools/build_sound_cues.sh")
                    else:
                        if seconds > CUE_MAX_SECONDS + EPS:
                            fail(f"{moment}: cue {cue} is {seconds:.2f} s, over {CUE_MAX_SECONDS:g} s", "make the cue under 1 second")
                        if is_num(duration) and abs(duration - seconds) > 0.01:
                            fail(f"{moment}: durationSeconds {duration:g} does not match cue {cue} ({seconds:.2f} s)", "set durationSeconds to the cue length")
                        lines.append(
                            f"Sound {moment} ({slot}): group {entry.get('group')}, volume {volume}, speed {speed}, "
                            f"id {asset_id or '(silent)'}, state {entry.get('moderationState', 'unknown')}, "
                            f"cue {cue} {seconds:.2f} s"
                        )
                        continue
        if is_num(duration) and duration > CUE_MAX_SECONDS + EPS:
            fail(f"{moment}: durationSeconds {duration:g} is over {CUE_MAX_SECONDS:g} s", "keep cues under 1 second")
        lines.append(
            f"Sound {moment} ({slot}): group {entry.get('group')}, volume {volume}, speed {speed}, "
            f"id {asset_id or '(silent)'}, state {entry.get('moderationState', 'unknown')}"
        )

    for moment in MOMENTS:
        if moment not in seen:
            fail(f"required moment missing: {moment}", f"add one sound slot for {moment}")

    out = [f"Sound check: {len(sounds)} sound entries, {len(groups)} groups"]
    out.extend(lines)
    for detail, fix in failures:
        out.append(f"FAIL {detail} | fix: {fix}")
    if failures:
        out.append(f"FAIL: {len(failures)} problem(s); fix the FAILs above")
        return "\n".join(out), 1
    out.append(
        f"PASS: {len(sounds)} sound slots pass table checks (every moment has a slot, volume inside limits, "
        "playback speed, group and loop flag; cue files exist and are under 1 second). "
        "Not checked: real playback, loudness, overlap or the mix on a phone."
    )
    return "\n".join(out), 0


def check_input(path: Path):
    if not path.is_file():
        return f"not a file: {path}", 1
    try:
        data = json.loads(path.read_text(encoding="utf8"))
    except (ValueError, UnicodeDecodeError) as error:
        return f"bad sound JSON in {path}: {error}", 1
    return check_data(data, ROOT)


def sample_data() -> dict:
    return {
        "groups": {
            "effects": {"object": "Effects", "volume": 0.8},
            "rewards": {"object": "Rewards", "volume": 0.8},
            "music": {"object": "Music", "volume": 0.4},
        },
        "sounds": [
            {"moment": "pack_take", "slot": "packTake", "id": "", "volume": 0.7, "playbackSpeed": 1.0, "group": "effects", "looped": False},
            {"moment": "guardian_wake", "slot": "guardianWake", "id": "", "volume": 0.8, "playbackSpeed": 1.0, "group": "effects", "looped": False},
            {"moment": "caught", "slot": "caught", "id": "", "volume": 0.85, "playbackSpeed": 1.0, "group": "effects", "looped": False},
            {"moment": "deposit", "slot": "deposit", "id": "", "volume": 0.7, "playbackSpeed": 1.0, "group": "rewards", "looped": False},
            {"moment": "rebirth", "slot": "rebirth", "id": "", "volume": 0.8, "playbackSpeed": 1.0, "group": "rewards", "looped": False},
            {"moment": "upgrade", "slot": "upgrade", "id": "", "volume": 0.7, "playbackSpeed": 1.0, "group": "rewards", "looped": False},
            {"moment": "music", "slot": "music", "id": "", "volume": 0.35, "playbackSpeed": 1.0, "group": "music", "looped": True},
        ],
    }


def self_check() -> int:
    failures = 0

    def check(label, ok):
        nonlocal failures
        print(("PASS: " if ok else "FAIL: ") + label)
        failures += 0 if ok else 1

    text, code = check_data(sample_data())
    check("sample with seven moments passes", code == 0 and "PASS: 7 sound slots pass table checks" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"] = [e for e in data["sounds"] if e["moment"] != "pack_take"]
    text, code = check_data(data)
    check("missing pack_take slot fails", code == 1 and "required moment missing: pack_take" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][0]["volume"] = 0.95
    text, code = check_data(data)
    check("volume over effects limit fails", code == 1 and "volume 0.95 outside 0 to 0.9" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][6]["volume"] = 0.6
    text, code = check_data(data)
    check("music volume over music limit fails", code == 1 and "volume 0.6 outside 0 to 0.5 for group music" in text)

    data = copy.deepcopy(sample_data())
    del data["sounds"][3]["group"]
    text, code = check_data(data)
    check("missing group fails", code == 1 and "missing or unknown group" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][3]["group"] = "music"
    text, code = check_data(data)
    check("wrong group fails", code == 1 and "group 'music' is wrong, expected 'rewards'" in text)

    data = copy.deepcopy(sample_data())
    del data["groups"]["music"]
    text, code = check_data(data)
    check("missing music group fails", code == 1 and "group music missing" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][0]["playbackSpeed"] = 2.0
    text, code = check_data(data)
    check("playback speed over limit fails", code == 1 and "playbackSpeed 2 outside 0.5 to 1.5" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][0]["slot"] = "wrongSlot"
    text, code = check_data(data)
    check("slot name mismatch fails", code == 1 and "does not match 'packTake'" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][0]["id"] = "12345"
    text, code = check_data(data)
    check("invalid asset id fails", code == 1 and "not empty or rbxassetid://<digits>" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"].append(copy.deepcopy(data["sounds"][0]))
    text, code = check_data(data)
    check("duplicate moment fails", code == 1 and "duplicate sound slot for moment pack_take" in text)

    data = copy.deepcopy(sample_data())
    data["sounds"][0]["file"] = "assets/sounds/missing.wav"
    text, code = check_data(data)
    check("missing cue file fails", code == 1 and "cue file assets/sounds/missing.wav is missing" in text)

    text, code = check_input(Path("/nonexistent/sounds.json"))
    check("missing file fails", code == 1 and "not a file" in text)
    if failures:
        print(f"FAIL: sound_check self-check ({failures} failed)")
        return 1
    print("PASS: sound_check self-check")
    return 0


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="Check docs/sounds.json against the sound rules.")
    parser.add_argument("--path", type=Path, help="sound table JSON (default: docs/sounds.json)")
    parser.add_argument("--self-check", action="store_true", help="run built-in checks and exit")
    args = parser.parse_args(argv)
    if args.self_check:
        return self_check()
    path = args.path or (ROOT / "docs" / "sounds.json")
    text, code = check_input(path)
    print(text)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
