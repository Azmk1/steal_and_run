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
                            seconds = wav.getnframes() / float(wave.getframerate())
                    except (wave.Error, OSError, ZeroDivisionError) as error:
                        fail(f"'¶ÖöÖVçGÓ¢6ææ÷B&VB7VRf–ÆR¶7VWÓ¢¶W'&÷'Ò"Â'&V'V–ÆBF†R7VRv—F‚FööÇ2ö'V–ÆE÷6÷VæEö7VW2ç6‚"¢VÇ6S ¢–b6V6öæG2â5TUôÔ…õ4T4ôäE2²U3 ¢f–Â†b'¶ÖöÖVçGÓ¢7VR¶7VWÒ—2·6V6öæG3¢ã&gÒ2Â÷fW"´5TUôÔ…õ4T4ôäE3¦wÒ2"Â&Ö¶RF†R7VRVæFW"6V6öæB"¢–b—5öçVÒ†GW&F–öâ’æB'2†GW&F–öâÒ6V6öæG2’âã ¢f–Â†b'¶ÖöÖVçGÓ¢GW&F–öå6V6öæG2¶GW&F–öã¦wÒFöW2æ÷BÖF6‚7VR¶7VWÒ‡·6V6öæG3¢ã&gÒ2’"Â'6WBGW&F–öå6V6öæG2FòF†R7VRÆVæwF‚"¢Æ–æW2æVæB€¢b%6÷VæB¶ÖöÖVçGÒ‡·6Æ÷GÒ“¢w&÷W¶VçG'’ævWB‚vw&÷Wr—ÒÂföÇVÖR·föÇVÖWÒÂ7VVB·7VVGÒÂ ¢b&–B¶76WEö–B÷"r‡6–ÆVçB’wÒÂ7FFR¶VçG'’ævWB‚vÖöFW&F–öå7FFRrÂwVæ¶æ÷vâr—ÒÂ ¢b&7VR¶7VWÒ·6V6öæG3¢ã&gÒ2 ¢¢6öçF–çVP¢–b—5öçVÒ†GW&F–öâ’æBGW&F–öââ5TUôÔ…õ4T4ôäE2²U3 ¢f–Â†b'¶ÖöÖVçGÓ¢GW&F–öå6V6öæG2¶GW&F–öã¦wÒ—2÷fW"´5TUôÔ…õ4T4ôäE3¦wÒ2"Â&¶VW7VW2VæFW"6V6öæB"¢Æ–æW2æVæB€¢b%6÷VæB¶ÖöÖVçGÒ‡·6Æ÷GÒ“¢w&÷W¶VçG'’ævWB‚vw&÷Wr—ÒÂföÇVÖR·föÇVÖWÒÂ7VVB·7VVGÒÂ ¢b–B¶76WEö–B÷"r‡6–ÆVçB’wÒÂ7FFR¶VçG'’ævWB‚vÖöFW&F–öå7FFRrÂwVæ¶æ÷vâr—Ò ¢ ¢f÷"ÖöÖVçB–âÔôÔTåE3 ¢–bÖöÖVçBæ÷B–â6VVã ¢f–Â†b'&WV—&VBÖöÖVçBÖ—76–æs¢¶ÖöÖVçGÒ"Âb&FBöæR6÷VæB6Æ÷Bf÷"¶ÖöÖVçGÒ" ¢÷WBÒ¶b%6÷VæB6†V6³¢¶ÆVâ‡6÷VæG2—Ò6÷VæBVçG&–W2Â¶ÆVâ†w&÷W2—Òw&÷W2%Ð¢÷WBæW‡FVæB†Æ–æW2¢f÷"FWF–ÂÂf—‚–âf–ÇW&W3 ¢÷WBæVæB†b$d”Â¶FWF–ÇÒÂf—ƒ¢¶f—‡Ò"¢–bf–ÇW&W3 ¢÷WBæVæB†b$d”Ã¢¶ÆVâ†f–ÇW&W2—Ò&ö&ÆVÒ‡2“²f—‚F†Rd”Ç2&÷fR"¢&WGW&â%Æâ"æ¦ö–â†÷WB’Â¢÷WBæVæB€¢b%53¢¶ÆVâ‡6÷VæG2—Ò6÷VæB6Æ÷G272F&ÆR6†V6·2†WfW'’ÖöÖVçB†26Æ÷BÂföÇVÖR–ç6–FRÆ–Ö—G2Â ¢'Æ–&6²7VVBÂw&÷WæBÆö÷fÆs²7VRf–ÆW2W†—7BæB&RVæFW"6V6öæB’â ¢$æ÷B6†V6¶VC¢&VÂÆ–&6²ÂÆ÷VFæW72Â÷fW&Æ÷"F†RÖ—‚öâ†öæRâ ¢¢&WGW&â%Æâ"æ¦ö–â†÷WB’Â   ¦FVb6†V6µö–çWB‡Fƒ¢F‚“ ¢–bæ÷BF‚æ—5öf–ÆR‚“ ¢&WGW&âb&æ÷Bf–ÆS¢·F‡Ò"Â¢G'“ ¢FFÒ§6öâæÆöG2‡F‚ç&VE÷FW‡B†Væ6öF–æsÒ'WFc‚"’¢W†6WB…fÇVTW'&÷"ÂVæ–6öFTFV6öFTW'&÷"’2W'&÷# ¢&WGW&âb&&B6÷VæB¥4ôâ–â·F‡Ó¢¶W'&÷'Ò"Â¢&WGW&â6†V6µöFF†FFÂ$ôõB  ¦FVb6×ÆUöFF‚’ÓâF–7C ¢&WGW&â°¢&w&÷W2#¢°¢&VffV7G2#¢²&ö&¦V7B#¢$VffV7G2"Â'föÇVÖR#¢ã‡ÒÀ¢'&Wv&G2#¢²&ö&¦V7B#¢%&Wv&G2"Â'föÇVÖR#¢ã‡ÒÀ¢&×W6–2#¢²&ö&¦V7B#¢$×W6–2"Â'föÇVÖR#¢ãGÒÀ¢ÒÀ¢'6÷VæG2#¢°¢²&ÖöÖVçB#¢'6µ÷F¶R"Â'6Æ÷B#¢'6µF¶R"Â&–B#¢""Â'föÇVÖR#¢ãrÂ'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢&VffV7G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢&wV&F–å÷v¶R"Â'6Æ÷B#¢&wV&F–åv¶R"Â&–B#¢""Â'föÇVÖR#¢ã‚Â'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢&VffV7G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢&6Vv‡B"Â'6Æ÷B#¢&6Vv‡B"Â&–B#¢""Â'föÇVÖR#¢ãƒRÂ'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢&VffV7G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢&FW÷6—B"Â'6Æ÷B#¢&FW÷6—B"Â&–B#¢""Â'föÇVÖR#¢ãrÂ'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢'&Wv&G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢'&V&—'F‚"Â'6Æ÷B#¢'&V&—'F‚"Â&–B#¢""Â'föÇVÖR#¢ã‚Â'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢'&Wv&G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢'Ww&FR"Â'6Æ÷B#¢'Ww&FR"Â&–B#¢""Â'föÇVÖR#¢ãrÂ'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢'&Wv&G2"Â&Æö÷VB#¢fÇ6WÒÀ¢²&ÖöÖVçB#¢&×W6–2"Â'6Æ÷B#¢&×W6–2"Â&–B#¢""Â'föÇVÖR#¢ã3RÂ'Æ–&6µ7VVB#¢ãÂ&w&÷W#¢&×W6–2"Â&Æö÷VB#¢G'VWÒÀ¢ÒÀ¢Ð  ¦FVb6VÆeö6†V6²‚’Óâ–çC ¢f–ÇW&W2Ò  ¢FVb6†V6²†Æ&VÂÂö²“ ¢æöæÆö6Âf–ÇW&W0¢&–çB‚‚%5C¢"–bö²VÇ6R$d”Ã¢"’²Æ&VÂ¢f–ÇW&W2³Ò–bö²VÇ6R ¢FW‡BÂ6öFRÒ6†V6µöFF‡6×ÆUöFF‚’¢6†V6²‚'6×ÆRv—F‚6WfVâÖöÖVçG276W2"Â6öFRÓÒæB%53¢r6÷VæB6Æ÷G272F&ÆR6†V6·2"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%ÒÒ¶Rf÷"R–âFF²'6÷VæG2%Ò–bU²&ÖöÖVçB%ÒÒ'6µ÷F¶R%Ð¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&Ö—76–ær6µ÷F¶R6Æ÷Bf–Ç2"Â6öFRÓÒæB'&WV—&VBÖöÖVçBÖ—76–æs¢6µ÷F¶R"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³Õ²'föÇVÖR%ÒÒã“P¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚'föÇVÖR÷fW"VffV7G2Æ–Ö—Bf–Ç2"Â6öFRÓÒæB'föÇVÖRã“R÷WG6–FRFòã’"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³eÕ²'föÇVÖR%ÒÒã`¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&×W6–2föÇVÖR÷fW"×W6–2Æ–Ö—Bf–Ç2"Â6öFRÓÒæB'föÇVÖRãb÷WG6–FRFòãRf÷"w&÷W×W6–2"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FVÂFF²'6÷VæG2%Õ³5Õ²&w&÷W%Ð¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&Ö—76–ærw&÷Wf–Ç2"Â6öFRÓÒæB&Ö—76–ær÷"Væ¶æ÷vâw&÷W"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³5Õ²&w&÷W%ÒÒ&×W6–2 ¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚'w&öærw&÷Wf–Ç2"Â6öFRÓÒæB&w&÷Wv×W6–2r—2w&öærÂW‡V7FVBw&Wv&G2r"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FVÂFF²&w&÷W2%Õ²&×W6–2%Ð¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&Ö—76–ær×W6–2w&÷Wf–Ç2"Â6öFRÓÒæB&w&÷W×W6–2Ö—76–ær"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³Õ²'Æ–&6µ7VVB%ÒÒ"ã ¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚'Æ–&6²7VVB÷fW"Æ–Ö—Bf–Ç2"Â6öFRÓÒæB'Æ–&6µ7VVB"÷WG6–FRãRFòãR"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³Õ²'6Æ÷B%ÒÒ'w&öæu6Æ÷B ¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚'6Æ÷BæÖRÖ—6ÖF6‚f–Ç2"Â6öFRÓÒæB&FöW2æ÷BÖF6‚w6µF¶Rr"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³Õ²&–B%ÒÒ##3CR ¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&–çfÆ–B76WB–Bf–Ç2"Â6öFRÓÒæB&æ÷BV×G’÷"&'†76WF–C¢òóÆF–v—G3â"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%ÒæVæB†6÷’æFVW6÷’†FF²'6÷VæG2%Õ³Ò’¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&GWÆ–6FRÖöÖVçBf–Ç2"Â6öFRÓÒæB&GWÆ–6FR6÷VæB6Æ÷Bf÷"ÖöÖVçB6µ÷F¶R"–âFW‡B ¢FFÒ6÷’æFVW6÷’‡6×ÆUöFF‚’¢FF²'6÷VæG2%Õ³Õ²&f–ÆR%ÒÒ&76WG2÷6÷VæG2öÖ—76–ærçvb ¢FW‡BÂ6öFRÒ6†V6µöFF†FF¢6†V6²‚&Ö—76–ær7VRf–ÆRf–Ç2"Â6öFRÓÒæB&7VRf–ÆR76WG2÷6÷VæG2öÖ—76–ærçvb—2Ö—76–ær"–âFW‡B ¢FW‡BÂ6öFRÒ6†V6µö–çWB…F‚‚"öæöæW†—7FVçB÷6÷VæG2æ§6öâ"’¢6†V6²‚&Ö—76–ærf–ÆRf–Ç2"Â6öFRÓÒæB&æ÷Bf–ÆR"–âFW‡B¢–bf–ÇW&W3 ¢&–çB†b$d”Ã¢6÷VæEö6†V6²6VÆbÖ6†V6²‡¶f–ÇW&W7Òf–ÆVB’"¢&WGW&â¢&–çB‚%53¢6÷VæEö6†V6²6VÆbÖ6†V6²"¢&WGW&â   ¦FVbÖ–â†&wcÔæöæR’Óâ–çC ¢'6W"Ò&w'6Rä&wVÖVçE'6W"†FW67&—F–öãÒ$6†V6²Fö72÷6÷VæG2æ§6öâv–ç7BF†R6÷VæB'VÆW2â"¢'6W"æFEö&wVÖVçB‚"Ò×F‚"ÂG—SÕF‚Â†VÇÒ'6÷VæBF&ÆR¥4ôâ†FVfVÇC¢Fö72÷6÷VæG2æ§6öâ’"¢'6W"æFEö&wVÖVçB‚"Ò×6VÆbÖ6†V6²"Â7F–öãÒ'7F÷&U÷G'VR"Â†VÇÒ''Vâ'V–ÇBÖ–â6†V6·2æBW†—B"¢&w2Ò'6W"ç'6Uö&w2†&wb¢–b&w2ç6VÆeö6†V6³ ¢&WGW&â6VÆeö6†V6²‚¢F‚Ò&w2çF‚÷"…$ôõBò&Fö72"ò'6÷VæG2æ§6öâ"¢FW‡BÂ6öFRÒ6†V6µö–çWB‡F‚¢&–çB‡FW‡B¢&WGW&â6öFP  ¦–bõöæÖUõòÓÒ%õöÖ–åõò# ¢&—6R7—7FVÔW†—B†Ö–â‚’