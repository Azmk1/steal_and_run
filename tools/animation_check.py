"""Check a clip table JSON against the animation rules in docs/ANIMATION.md.

    python tools/animation_check.py --path tools/animation_sample.json
    python tools/animation_check.py --self-check

Stdlib only. The JSON is a small keyframe table (shape:
tools/animation_sample.json): one entry per clip with its role, length, loop
flag, AnimationPriority number, keys (time, joint, angle_deg) and beats
(time, pose label). It checks the table, not the rendered motion: joint names
are stock R15, key and beat times rise and fit the length, loop flags and
priorities match the role, every clip has a wind-up where needed, a hold at
the end and a new pose label on each beat, and Neck keys stay at 25 degrees
or less. Foot sliding, snap between clips and how a clip feels need a person
on a phone. Exits 1 on any FAIL.
"""
from __future__ import annotations
import argparse, copy, json, math
from pathlib import Path

R15_JOINTS = {
    "Neck", "Waist", "RootJoint",
    "LeftShoulder", "LeftElbow", "LeftWrist",
    "RightShoulder", "RightElbow", "RightWrist",
    "LeftHip", "LeftKnee", "LeftAnkle",
    "RightHip", "RightKnee", "RightAnkle",
}
ROLES = {
    # role: (loop, min seconds, max seconds, priority rule text)
    "idle": (True, 1.0, 4.0, "below chase"),
    "run": (True, 0.4, 1.0, "above idle, below strike"),
    "wake": (False, 0.3, 0.8, "above idle, below strike"),
    "chase": (True, 0.4, 1.0, "above idle, below strike"),
    "strike": (False, 0.4, 1.0, "above chase"),
    "carry": (True, 0.4, 1.2, "above idle, below strike"),
    "celebrate": (False, 1.0, 2.5, "above idle"),
}
NECK_MAX_DEG = 25.0
HOLD_MIN_SECONDS = 0.08
EPS = 1e-6


def is_number(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def clip_problems(clip, priority_of):
    """Return (problems, info). Each problem is (detail, fix)."""
    problems = []
    def fail(detail, fix):
        problems.append((detail, fix))

    role = clip.get("role")
    name = clip.get("name", "(unnamed)")
    if role not in ROLES:
        return [(f"unknown role {role!r}", "use one of: " + ", ".join(sorted(ROLES)))], {}
    loop_rule, min_len, max_len, _ = ROLES[role]

    length = clip.get("length_seconds")
    if not is_number(length) or length <= 0:
        fail("length_seconds must be a positive number", "give the clip length in seconds")
        length = None
    elif not (min_len - EPS <= length <= max_len + EPS):
        fail(f"length {length:g} s outside {min_len:g} to {max_len:g} s for {role}",
             f"set length_seconds between {min_len:g} and {max_len:g}")

    loop = clip.get("loop")
    if not isinstance(loop, bool):
        fail("loop must be true or false", f"set loop to {str(loop_rule).lower()} for {role}")
    elif loop != loop_rule:
        fail(f"loop is {str(loop).lower()}, {role} must be {str(loop_rule).lower()}",
             f"set loop to {str(loop_rule).lower()}")

    priority = clip.get("priority")
    if not is_number(priority) or priority != int(priority) or not (0 <= priority <= 6):
        fail("priority must be a whole AnimationPriority number 0 to 6", "use 1 Idle, 2 Movement, 3 Action")
    else:
        priority = int(priority)
        idle_p = priority_of.get("idle")
        chase_p = priority_of.get("chase")
        if role == "idle" and chase_p is not None and priority >= chase_p:
            fail(f"idle priority {priority} is not below chase priority {chase_p}",
                 f"set idle priority to {chase_p - 1}")
        if role in ("run", "wake", "chase", "carry") and idle_p is not None and priority <= idle_p:
            fail(f"{role} priority {priority} must be above idle priority {idle_p}",
                 f"set {role} priority to {idle_p + 1}")
        if role == "strike" and chase_p is not None and priority <= chase_p:
            fail(f"strike priority {priority} must be above chase priority {chase_p} so chase is not cut",
                 f"set strike priority to {chase_p + 1}")
        if role in ("celebrate", "strike") and priority < 3:
            fail(f"{role} priority {priority} is too low for a one-shot action", f"set {role} priority to 3 (Action)")

    joints = clip.get("joints")
    if not isinstance(joints, list) or not joints:
        fail("joints must be a non-empty list of R15 joint names", "list the joints the clip animates")
        joints = []
    for joint in joints:
        if joint not in R15_JOINTS:
            fail(f"joint {joint!r} is not a stock R15 joint", "use a joint name from R15_RIGS.md (Neck, Waist, ...)")

    keys = clip.get("keys")
    if not isinstance(keys, list) or len(keys) < 3:
        fail("keys must be a list of at least 3 rows", "add time, joint and angle_deg rows from 0 to length")
        keys = []
    key_times = []
    for key in keys:
        if not isinstance(key, dict) or not is_number(key.get("time")) or not is_number(key.get("angle_deg")) \
                or not isinstance(key.get("joint"), str):
            fail("key row needs time, joint and angle_deg", "use {time, joint, angle_deg} on every key row")
            continue
        t, joint, angle = float(key["time"]), key["joint"], float(key["angle_deg"])
        if joint not in R15_JOINTS:
            fail(f"key joint {joint!r} is not a stock R15 joint", "use a joint name from R15_RIGS.md")
        if joint not in joints:
            fail(f"key joint {joint!r} is not in this clip's joints list", f"add {joint} to joints or fix the key")
        if abs(angle) > 180:
            fail(f"key angle {angle:g} deg on {joint} is beyond 180", "keep angles within -180 to 180")
        if joint == "Neck" and abs(angle) > NECK_MAX_DEG:
            fail(f"Neck key at {t:g} s turns {angle:g} deg; head must not twist past {NECK_MAX_DEG:g} deg from the torso",
                 f"turn the body with Waist and keep Neck within {NECK_MAX_DEG:g} deg")
        if length is not None and not (-EPS <= t <= length + EPS):
            fail(f"key time {t:g} s is outside the clip length {length:g} s", "keep key times from 0 to length_seconds")
        key_times.append(t)
    if key_times:
        if abs(key_times[0]) > EPS:
            fail(f"first key is at {key_times[0]:g} s, not 0", "start the keys at time 0")
        for before, after in zip(key_times, key_times[1:]):
            if after < before - EPS:
                fail(f"key times go backwards: {before:g} s then {after:g} s", "sort key rows by time")
                break
        if length is not None and abs(key_times[-1] - length) > 0.001:
            fail(f"last key is at {key_times[-1]:g} s, not at the clip end {length:g} s",
                 "end the keys at length_seconds to hold the last pose")

    beats = clip.get("beats")
    if not isinstance(beats, list) or len(beats) < 3:
        fail("beats must be a list of at least 3 rows", "add beats from 0 to length, one pose label per beat")
        beats = []
    beat_times, beat_names = [], []
    for beat in beats:
        if not isinstance(beat, dict) or not is_number(beat.get("time")) or not isinstance(beat.get("pose"), str) \
                or not beat["pose"].strip():
            fail("beat row needs time and a non-empty pose label", "use {time, pose} on every beat row")
            continue
        t, pose = float(beat["time"]), beat["pose"].strip()
        if length is not None and not (-EPS <= t <= length + EPS):
            fail(f"beat time {t:g} s is outside the clip length {length:g} s", "keep beat times from 0 to length_seconds")
        beat_times.append(t)
        beat_names.append(pose)
    if beat_times:
        if abs(beat_times[0]) > EPS:
            fail(f"first beat is at {beat_times[0]:g} s, not 0", "start the first beat at time 0")
        for before, after in zip(beat_times, beat_times[1:]):
            if after <= before + EPS:
                fail(f"beat times must rise: {before:g} s then {after:g} s", "give each beat its own later time")
                break
        if length is not None and abs(beat_times[-1] - length) > 0.001:
            fail(f"last beat is at {beat_times[-1]:g} s, not at the clip end {length:g} s",
                 "end the last beat at length_seconds as the hold")
        for before, after in zip(beat_names, beat_names[1:]):
            if before == after:
                fail(f"two beats share the pose label {before!r}; no silhouette change",
                     "give each beat a new pose label and change at least two limbs")
                break
        if len(beat_times) >= 2:
            hold = beat_times[-1] - beat_times[-2]
            if hold < HOLD_MIN_SECONDS - EPS:
                fail(f"end hold is {hold:.2f} s, needs at least {HOLD_MIN_SECONDS:g} s",
                     f"move the last beat {HOLD_MIN_SECONDS:g} s or more after the one before")
            if role == "strike":
                names = [n.lower() for n in beat_names]
                for needed in ("windup", "hit", "hold"):
                    if not any(needed in n for n in names):
                        fail(f"strike has no {needed!r} beat", f"add a beat labelled with {needed}")
                wind = next((i for i, n in enumerate(names) if "windup" in n), None)
                hit = next((i for i, n in enumerate(names) if "hit" in n), None)
                hold_i = next((i for i, n in enumerate(names) if "hold" in n), None)
                if wind is not None and hit is not None and wind >= hit:
                    fail("wind-up beat must come before the hit beat", "move the windup beat earlier than hit")
                if hit is not None and hold_i is not None and hit >= hold_i:
                    fail("hit beat must come before the hold beat", "move the hit beat earlier than hold")
                if hit is not None and names[hit] != "hit" and wind is not None and hit - wind == 1 and beat_times[hit] - beat_times[wind] < 0.05:
                    fail("wind-up is under 0.05 s before the hit; too short to read", "make windup to hit at least 0.1 s")
    info = {"role": role, "name": name, "length": length, "loop": loop, "priority": priority,
            "keys": len(keys), "beats": len(beats)}
    return problems, info


def check_data(data):
    if not isinstance(data, dict) or not isinstance(data.get("clips"), list):
        return "bad clip table: JSON root needs a clips list", 1
    rig = data.get("rig", "R15")
    clips = data["clips"]
    failures = []
    if rig != "R15":
        failures.append((f"rig is {rig!r}, clips are authored on the stock R15 rig", "set rig to R15"))
    priority_of = {}
    for clip in clips:
        if isinstance(clip, dict) and clip.get("role") in ROLES and is_number(clip.get("priority")):
            priority_of.setdefault(clip["role"], int(clip["priority"]))
    seen = {}
    lines = []
    for clip in clips:
        if not isinstance(clip, dict):
            failures.append(("clip entry is not an object", "use an object with role, name and fields"))
            continue
        role = clip.get("role")
        if role in ROLES and role in seen:
            failures.append((f"role {role} appears more than once", f"keep one clip per role; second is {clip.get('name', '(unnamed)')}"))
        if role in ROLES:
            seen[role] = True
        problems, info = clip_problems(clip, priority_of)
        for detail, fix in problems:
            failures.append((f"{role or 'clip'} ({clip.get('name', '(unnamed)')}): {detail}", fix))
        if info:
            lines.append(f"Clip {info['role']} ({info['name']}): {info['keys']} keys, {info['beats']} beats, "
                         f"{info['length']:g} s, loop {'yes' if info['loop'] else 'no'}, priority {info['priority']}")
    for role in ROLES:
        if role not in seen:
            failures.append((f"required clip role missing: {role}", f"add a {role} clip to the clip table"))
    out = ["Animation check: " + str(len(clips)) + " clips"]
    out.extend(lines)
    for detail, fix in failures:
        out.append(f"FAIL {detail} | fix: {fix}")
    if failures:
        out.append(f"FAIL: {len(failures)} problem(s); fix the FAILs above")
        return "\n".join(out), 1
    out.append(f"PASS: {len(clips)} clips pass table checks (R15 joints, timing, loop, priority, beats). "
               "Not checked: foot sliding, snap between clips, how it feels.")
    return "\n".join(out), 0


def check_input(path: Path) -> tuple[str, int]:
    if not path.is_file():
        return f"not a file: {path}", 1
    try:
        data = json.loads(path.read_text(encoding="utf8"))
    except (ValueError, UnicodeDecodeError) as error:
        return f"bad animation JSON in {path}: {error}", 1
    return check_data(data)


def sample_data() -> dict:
    def keys(pairs):
        return [{"time": t, "joint": j, "angle_deg": a} for t, j, a in pairs]

    def beats(pairs):
        return [{"time": t, "pose": p} for t, p in pairs]

    return {"rig": "R15", "clips": [
        {"role": "idle", "name": "R15_Idle", "length_seconds": 2.0, "loop": True, "priority": 1,
         "joints": ["Waist", "RightShoulder", "LeftShoulder"],
         "keys": keys([(0.0, "Waist", 0), (1.0, "Waist", 4), (2.0, "Waist", 0)]),
         "beats": beats([(0.0, "tall"), (1.0, "breath"), (2.0, "settle")])},
        {"role": "run", "name": "R15_Run", "length_seconds": 0.6, "loop": True, "priority": 2,
         "joints": ["LeftHip", "RightHip", "LeftKnee", "RightKnee"],
         "keys": keys([(0.0, "LeftHip", 30), (0.3, "LeftHip", -30), (0.6, "LeftHip", 30)]),
         "beats": beats([(0.0, "stride_left"), (0.3, "stride_right"), (0.6, "pass")])},
        {"role": "wake", "name": "R15_Wake", "length_seconds": 0.5, "loop": False, "priority": 2,
         "joints": ["Waist", "Neck"],
         "keys": keys([(0.0, "Waist", 20), (0.25, "Waist", -10), (0.5, "Waist", -10)]),
         "beats": beats([(0.0, "low"), (0.2, "up"), (0.5, "alert")])},
        {"role": "chase", "name": "R15_Chase", "length_seconds": 0.5, "loop": True, "priority": 2,
         "joints": ["LeftHip", "RightHip", "LeftShoulder", "RightShoulder"],
         "keys": keys([(0.0, "LeftHip", 40), (0.25, "LeftHip", -35), (0.5, "LeftHip", 40)]),
         "beats": beats([(0.0, "reach"), (0.25, "drive"), (0.5, "pass")])},
        {"role": "strike", "name": "R15_Strike", "length_seconds": 0.9, "loop": False, "priority": 3,
         "joints": ["RightShoulder", "RightElbow", "Waist", "Neck"],
         "keys": keys([(0.0, "RightShoulder", 0), (0.15, "RightShoulder", -60), (0.35, "RightShoulder", 70),
                       (0.9, "RightShoulder", 70), (0.9, "Neck", 12)]),
         "beats": beats([(0.0, "ready"), (0.15, "windup"), (0.35, "hit"), (0.9, "hold")])},
        {"role": "carry", "name": "R15_Carry", "length_seconds": 0.8, "loop": True, "priority": 2,
         "joints": ["LeftShoulder", "RightShoulder", "LeftHip", "RightHip"],
         "keys": keys([(0.0, "LeftShoulder", -20), (0.4, "LeftShoulder", -15), (0.8, "LeftShoulder", -20)]),
         "beats": beats([(0.0, "step_left"), (0.4, "step_right"), (0.8, "pass")])},
        {"role": "celebrate", "name": "R15_Celebrate", "length_seconds": 1.6, "loop": False, "priority": 3,
         "joints": ["RightShoulder", "LeftShoulder", "Waist", "Neck"],
         "keys": keys([(0.0, "RightShoulder", 0), (0.3, "RightShoulder", -150), (1.0, "RightShoulder", -160),
                       (1.6, "RightShoulder", -10), (1.6, "Neck", -8)]),
         "beats": beats([(0.0, "crouch"), (0.3, "jump"), (1.0, "arms_up"), (1.6, "land")])},
    ]}


def self_check():
    failures = 0

    def check(label, ok):
        nonlocal failures
        print(("PASS: " if ok else "FAIL: ") + label)
        failures += 0 if ok else 1

    def run(data):
        return check_data(data)

    text, code = run(sample_data())
    check("sample with 7 roles passes", code == 0 and "PASS: 7 clips pass table checks" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][0]["keys"][1]["joint"] = "Elbow"
    text, code = run(data)
    check("unknown joint fails", code == 1 and "Elbow" in text and "not a stock R15 joint" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][4]["keys"][2]["time"] = 0.1
    text, code = run(data)
    check("key times going backwards fail", code == 1 and "go backwards" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][0]["keys"][1]["time"] = 3.0
    text, code = run(data)
    check("key outside clip length fails", code == 1 and "outside the clip length" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][4]["keys"][-1]["angle_deg"] = 35
    text, code = run(data)
    check("Neck twist over 25 deg fails", code == 1 and "head must not twist past 25" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][0]["priority"] = 2
    data["clips"][3]["priority"] = 2
    text, code = run(data)
    check("idle at chase priority fails", code == 1 and "idle priority 2 is not below chase priority 2" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][4]["priority"] = 2
    text, code = run(data)
    check("strike at chase priority fails", code == 1 and "must be above chase priority" in text)

    data = copy.deepcopy(sample_data())
    data["clips"] = [c for c in data["clips"] if c["role"] != "wake"]
    text, code = run(data)
    check("missing wake role fails", code == 1 and "required clip role missing: wake" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][4]["beats"] = [{"time": 0, "pose": "ready"}, {"time": 0.35, "pose": "hit"},
                                 {"time": 0.9, "pose": "hold"}]
    text, code = run(data)
    check("strike without wind-up beat fails", code == 1 and "no 'windup' beat" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][3]["beats"][2]["pose"] = "drive"
    text, code = run(data)
    check("repeated pose label (no silhouette change) fails", code == 1 and "no silhouette change" in text)

    data = copy.deepcopy(sample_data())
    data["clips"][1]["length_seconds"] = 2.5
    text, code = run(data)
    check("run clip too long fails", code == 1 and "outside 0.4 to 1 s for run" in text)

    text, code = check_input(Path("/nonexistent/animation.json"))
    check("missing file fails", code == 1 and "not a file" in text)
    if failures:
        print(f"FAIL: animation_check self-check ({failures} failed)")
        return 1
    print("PASS: animation_check self-check")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Check a clip table JSON against docs/ANIMATION.md.")
    parser.add_argument("--path", type=Path, help="clip table JSON (shape: tools/animation_sample.json)")
    parser.add_argument("--self-check", action="store_true", help="run built-in checks and exit")
    args = parser.parse_args(argv)
    if args.self_check:
        return self_check()
    if args.path is None:
        parser.error("--path is required (or use --self-check)")
    text, code = check_input(args.path)
    print(text)
    return code


if __name__ == "__main__":
    raise SystemExit(main())
