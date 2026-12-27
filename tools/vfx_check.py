"""Check an effects table JSON against the VFX rules in docs/VFX.md.

    python tools/vfx_check.py --path tools/vfx_sample.json
    python tools/vfx_check.py --self-check

Stdlib only. The JSON is a small effects table (shape: tools/vfx_sample.json):
one entry per effect with the moment it serves, its layers in order, part,
emitter, particle and light counts, duration, flashes, size in studs at the
player's distance, texture size, colours and safety flags. It checks the table
against the budgets in docs/VFX.md, not the rendered effect: it cannot show
how bright it reads, whether it hides the guardian or HUD, or its frame cost
on a phone. Those need the phone check in the sheet. Exits 1 on any FAIL.
"""
from __future__ import annotations
import argparse, copy, json
from pathlib import Path

# moment: (parts max, particles max, duration min, max, size min, max, distance min, max)
MOMENTS = {
    "pack_take": (6, 16, 0.25, 0.5, 2.5, 4.0, 15, 25),
    "guardian_wake": (10, 24, 0.4, 0.8, 4.0, 6.0, 20, 35),
    "caught": (12, 30, 0.4, 0.8, 3.0, 5.0, 12, 20),
    "deposit": (8, 20, 0.3, 0.6, 2.5, 4.5, 12, 25),
    "milestone": (16, 40, 0.8, 1.5, 6.0, 10.0, 20, 40),
}
LAYERS = ("core", "shape", "debris", "light")
MAX_LAYERS = 4
MAX_EMITTERS = 3
MAX_LIGHTS = 1
MAX_FLASHES = 2
MAX_TEXTURE = 256
ALLOWED_COLOURS = {"#5CA86E", "#DC4646", "#FFD040", "#78DCFF"}
BASE_COLOURS = {"#5CA86E", "#DC4646", "#FFD040"}
EPS = 1e-6


def is_num(value) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def effect_problems(effect):
    """Return (problems, info); each problem is (detail, fix)."""
    problems = []
    def fail(detail, fix):
        problems.append((detail, fix))

    moment = effect.get("moment")
    if moment not in MOMENTS:
        return [(f"unknown moment {moment!r}", "use one of: " + ", ".join(MOMENTS))], {}
    part_max, particle_max, dmin, dmax, smin, smax, distmin, distmax = MOMENTS[moment]

    layers = effect.get("layers")
    if not isinstance(layers, list) or not layers:
        fail("layers must be a non-empty list", "list layers in order: core, shape, debris, light")
    else:
        if len(layers) > MAX_LAYERS:
            fail(f"{len(layers)} layers, cap is {MAX_LAYERS} on a phone", "drop the light first, then debris")
        for layer in layers:
            if layer not in LAYERS:
                fail(f"unknown layer {layer!r}", "use core, shape, debris or light")
        known = [LAYERS.index(layer) for layer in layers if layer in LAYERS]
        if any(b <= a for a, b in zip(known, known[1:])):
            fail("layers are not in order core, shape, debris, light",
                 "reorder the layers: core flash, shape, debris or sparks, then light")
        if layers[0] != "core":
            fail("first layer is not core", "start with the core flash that tells the eye where")
        if "shape" not in layers:
            fail("no shape layer", "add a shape layer so the effect says what it is")

    def check_int(key, limit, label, fix):
        value = effect.get(key)
        if not isinstance(value, int) or isinstance(value, bool) or value < 0:
            fail(f"{key} must be a whole number 0 or more", f"set {key} to a whole number")
            return
        if value > limit:
            fail(f"{value} {label}, budget is {limit}", fix)

    check_int("parts", part_max, f"parts for {moment}", f"cut parts to {part_max} or fewer")
    check_int("emitters", MAX_EMITTERS, "emitters", f"cut emitters to {MAX_EMITTERS} or fewer")
    check_int("particles", particle_max, f"particles for {moment}", f"cut particles to {particle_max} or fewer")
    check_int("lights", MAX_LIGHTS, "lights", "keep 1 light at a time")
    check_int("flashes", MAX_FLASHES, "flashes", f"cut flashes to {MAX_FLASHES} or fewer")

    duration = effect.get("duration_seconds")
    if not is_num(duration) or duration <= 0:
        fail("duration_seconds must be a positive number", "give the effect length in seconds")
    elif not (dmin - EPS <= duration <= dmax + EPS):
        fail(f"duration {duration:g} s outside {dmin:g} to {dmax:g} s for {moment}",
             f"set duration_seconds between {dmin:g} and {dmax:g}")

    size = effect.get("size_studs")
    distance = effect.get("distance_studs")
    if not is_num(size) or size <= 0:
        fail("size_studs must be a positive number", "give the effect size in studs, not pixels")
    elif not (smin - EPS <= size <= smax + EPS):
        fail(f"size {size:g} studs outside {smin:g} to {smax:g} studs for {moment}",
             f"set size_studs between {smin:g} and {smax:g}")
    if not is_num(distance) or distance <= 0:
        fail("distance_studs must be a positive number", "give the player distance in studs")
    elif not (distmin - EPS <= distance <= distmax + EPS):
        fail(f"distance {distance:g} studs outside the {distmin:g} to {distmax:g} studs band for {moment}",
             f"use the distance the player stands ({distmin:g} to {distmax:g} studs)")

    texture = effect.get("texture_size_px")
    if not isinstance(texture, int) or isinstance(texture, bool) or texture <= 0:
        fail("texture_size_px must be a whole number above 0", f"use a texture {MAX_TEXTURE} px or smaller")
    elif texture > MAX_TEXTURE:
        fail(f"texture {texture} px is over the {MAX_TEXTURE} px limit", f"use a texture {MAX_TEXTURE} px or smaller")

    colours = effect.get("colours")
    if not isinstance(colours, list) or not colours:
        fail("colours must be a non-empty list of hex values", "use green, red, gold and at most cyan accent")
    else:
        normal = []
        for value in colours:
            if not isinstance(value, str):
                fail("colour value must be a hex string", "use #RRGGBB like #FFD040")
                continue
            upper = value.upper()
            normal.append(upper)
            if upper not in ALLOWED_COLOURS:
                fail(f"colour {value} is not one of the game colours",
                     "use green #5CA86E, red #DC4646, gold #FFD040, or cyan accent #78DCFF")
        if not any(c in BASE_COLOURS for c in normal) and normal:
            fail("effect uses no base colour", "use at least one of green, red or gold first")

    tween = effect.get("tween")
    if tween is not True:
        fail("tween is not true", "tween size, transparency and position; do not hand-animate every frame")
    per_frame = effect.get("per_frame_work")
    if per_frame is not False:
        fail("per_frame_work must be false", "replace per-frame script work with a tween")
    hides = effect.get("hides_guardian")
    if hides is not False:
        fail("hides_guardian must be false", "move or shrink the effect so the guardian stays visible")
    full = effect.get("full_screen")
    if full is not False:
        fail("full_screen must be false", "keep the effect local and under 10 studs")

    info = {"moment": moment, "name": effect.get("name", "(unnamed)"), "parts": effect.get("parts"),
            "particles": effect.get("particles"), "lights": effect.get("lights"),
            "duration": duration, "size": size, "layers": len(layers) if isinstance(layers, list) else 0}
    return problems, info


def check_data(data):
    if not isinstance(data, dict) or not isinstance(data.get("effects"), list):
        return "bad effects table: JSON root needs an effects list", 1
    effects = data["effects"]
    failures, lines, seen = [], [], set()
    for effect in effects:
        if not isinstance(effect, dict):
            failures.append(("effect entry is not an object", "use an object with moment, name and fields"))
            continue
        moment = effect.get("moment")
        if moment in MOMENTS:
            seen.add(moment)
        problems, info = effect_problems(effect)
        for detail, fix in problems:
            failures.append((f"{moment or 'effect'} ({effect.get('name', '(unnamed)')}): {detail}", fix))
        if info:
            lines.append(f"Effect {info['moment']} ({info['name']}): {info['layers']} layers, "
                         f"parts {info['parts']}, particles {info['particles']}, lights {info['lights']}, "
                         f"{info['duration']:g} s, {info['size']:g} studs")
    for moment in MOMENTS:
        if moment not in seen:
            failures.append((f"required moment missing: {moment}", f"add one effect for {moment}"))
    out = ["VFX check: " + str(len(effects)) + " effects"]
    out.extend(lines)
    for detail, fix in failures:
        out.append(f"FAIL {detail} | fix: {fix}")
    if failures:
        out.append(f"FAIL: {len(failures)} problem(s); fix the FAILs above")
        return "\n".join(out), 1
    out.append(f"PASS: {len(effects)} effects pass table checks (five moments, layers, parts, particles, "
               "lights, duration, size, flashes, colours). Not checked: how bright it reads, whether it "
               "hides something, frame cost on a phone.")
    return "\n".join(out), 0


def check_input(path: Path) -> tuple[str, int]:
    if not path.is_file():
        return f"not a file: {path}", 1
    try:
        data = json.loads(path.read_text(encoding="utf8"))
    except (ValueError, UnicodeDecodeError) as error:
        return f"bad VFX JSON in {path}: {error}", 1
    return check_data(data)


def sample_data() -> dict:
    def effect(name, moment, layers, parts, emitters, particles, lights, duration, size, distance,
               texture, colours, flashes=1):
        return {"name": name, "moment": moment, "layers": layers, "parts": parts, "emitters": emitters,
                "particles": particles, "lights": lights, "duration_seconds": duration, "flashes": flashes,
                "size_studs": size, "distance_studs": distance, "texture_size_px": texture,
                "colours": colours, "tween": True, "per_frame_work": False,
                "hides_guardian": False, "full_screen": False}

    return {"effects": [
        effect("Pack Take", "pack_take", ["core", "shape", "debris"], 6, 1, 16, 0, 0.35, 3.0, 20, 128,
               ["#FFD040", "#78DCFF"]),
        effect("Guardian Wake", "guardian_wake", ["core", "shape", "debris", "light"], 10, 2, 24, 1, 0.6,
               5.0, 25, 256, ["#DC4646", "#5CA86E"]),
        effect("Caught", "caught", ["core", "shape", "debris", "light"], 12, 3, 30, 1, 0.5, 4.0, 15, 256,
               ["#DC4646"]),
        effect("Deposit", "deposit", ["core", "shape", "debris"], 8, 2, 20, 0, 0.4, 3.5, 18, 128,
               ["#FFD040", "#5CA86E"]),
        effect("Milestone", "milestone", ["core", "shape", "debris", "light"], 16, 3, 40, 1, 1.2, 8.0, 30,
               256, ["#FFD040", "#78DCFF"], flashes=2),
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
    check("sample with five moments passes", code == 0 and "PASS: 5 effects pass table checks" in text)

    data = copy.deepcopy(sample_data())
    data["effects"] = [e for e in data["effects"] if e["moment"] != "caught"]
    text, code = run(data)
    check("missing caught moment fails", code == 1 and "required moment missing: caught" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][1]["layers"] = ["core", "shape", "debris", "light", "light"]
    text, code = run(data)
    check("five layers fail", code == 1 and "5 layers, cap is 4" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][1]["layers"] = ["shape", "core"]
    text, code = run(data)
    check("layers out of order fail", code == 1 and "not in order" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][2]["lights"] = 2
    text, code = run(data)
    check("two lights fail", code == 1 and "2 lights, budget is 1" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][4]["particles"] = 41
    text, code = run(data)
    check("particles over milestone budget fail", code == 1 and "41 particles for milestone, budget is 40" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][0]["parts"] = 7
    text, code = run(data)
    check("parts over pack budget fail", code == 1 and "7 parts for pack_take, budget is 6" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][1]["duration_seconds"] = 1.2
    text, code = run(data)
    check("wake duration too long fails", code == 1 and "outside 0.4 to 0.8 s for guardian_wake" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][4]["flashes"] = 3
    text, code = run(data)
    check("three flashes fail", code == 1 and "3 flashes, budget is 2" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][2]["hides_guardian"] = True
    data["effects"][4]["full_screen"] = True
    text, code = run(data)
    check("hiding guardian and full screen fail",
          code == 1 and "hides_guardian must be false" in text and "full_screen must be false" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][0]["size_studs"] = 1.2
    data["effects"][0]["distance_studs"] = 60
    text, code = run(data)
    check("size and distance outside band fail",
          code == 1 and "size 1.2 studs outside" in text and "distance 60 studs outside" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][0]["texture_size_px"] = 512
    text, code = run(data)
    check("texture over 256 px fails", code == 1 and "texture 512 px" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][0]["colours"] = ["#FF00FF"]
    text, code = run(data)
    check("colour outside the game colours fails", code == 1 and "#FF00FF is not one of the game colours" in text)

    data = copy.deepcopy(sample_data())
    data["effects"][0]["per_frame_work"] = True
    data["effects"][0]["tween"] = False
    text, code = run(data)
    check("per-frame work and no tween fail",
          code == 1 and "per_frame_work must be false" in text and "tween is not true" in text)

    text, code = check_input(Path("/nonexistent/effects.json"))
    check("missing file fails", code == 1 and "not a file" in text)
    if failures:
        print(f"FAIL: vfx_check self-check ({failures} failed)")
        return 1
    print("PASS: vfx_check self-check")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description="Check an effects table JSON against docs/VFX.md.")
    parser.add_argument("--path", type=Path, help="effects table JSON (shape: tools/vfx_sample.json)")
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
