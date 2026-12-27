#!/usr/bin/env python3
"""Build the seven R15 guardian clips as KeyframeSequence .rbxmx files and a clip table.

Run from the game folder:
    python3 tools/build_guardian_animations.py

What it writes:
  build/animations/<name>.rbxmx     Roblox KeyframeSequence model files for upload
  docs/guardian_clips.json          clip table for tools/animation_check.py
  build/animations/build_summary.json

The clips are authored from scratch on the stock R15 joint names. The KeyframeSequence
poses use pure local joint rotations (plus a root drop on the HumanoidRootPart pose)
because a Roblox animation Pose CFrame is a joint transform relative to the rest pose.
"""
from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT_DIR = ROOT / "build" / "animations"
CLIP_TABLE = ROOT / "docs" / "guardian_clips.json"

# Joint name in the clip table -> part Pose that carries the joint rotation.
# RootJoint is the joint between HumanoidRootPart and LowerTorso. The root drop
# lives on the HumanoidRootPart Pose translation.
JOINT_POSE_PART = {
    "RootJoint": "LowerTorso",
    "Waist": "UpperTorso",
    "Neck": "Head",
    "LeftShoulder": "LeftUpperArm",
    "LeftElbow": "LeftLowerArm",
    "LeftWrist": "LeftHand",
    "RightShoulder": "RightUpperArm",
    "RightElbow": "RightLowerArm",
    "RightWrist": "RightHand",
    "LeftHip": "LeftUpperLeg",
    "LeftKnee": "LeftLowerLeg",
    "LeftAnkle": "LeftFoot",
    "RightHip": "RightUpperLeg",
    "RightKnee": "RightLowerLeg",
    "RightAnkle": "RightFoot",
}

# Pose hierarchy of the stock R15 rig.
POSE_HIERARCHY = {
    "HumanoidRootPart": ["LowerTorso"],
    "LowerTorso": ["UpperTorso", "LeftUpperLeg", "RightUpperLeg"],
    "UpperTorso": ["Head", "LeftUpperArm", "RightUpperArm"],
    "Head": [],
    "LeftUpperArm": ["LeftLowerArm"],
    "LeftLowerArm": ["LeftHand"],
    "LeftHand": [],
    "RightUpperArm": ["RightLowerArm"],
    "RightLowerArm": ["RightHand"],
    "RightHand": [],
    "LeftUpperLeg": ["LeftLowerLeg"],
    "LeftLowerLeg": ["LeftFoot"],
    "LeftFoot": [],
    "RightUpperLeg": ["RightLowerLeg"],
    "RightLowerLeg": ["RightFoot"],
    "RightFoot": [],
}

POSE_TO_JOINT = {part: joint for joint, part in JOINT_POSE_PART.items()}

# Keyframe times and joint angles (Euler XYZ degrees, R15 rest frame: Y up, -Z forward).
# A pose maps joint -> (rx, ry, rz). Missing joints are zero. "root_drop" is a
# translation in studs on the HumanoidRootPart pose; negative lowers the body.
CLIPS = [
    {
        "role": "idle",
        "name": "GuardianR15_Idle",
        "description": "Guardian rest idle: small breathing sway while it watches the lane.",
        "length_seconds": 2.0,
        "loop": True,
        "priority": 1,
        "beats": [
            {"time": 0.0, "pose": "tall"},
            {"time": 0.8, "pose": "breath"},
            {"time": 1.4, "pose": "watch_left"},
            {"time": 2.0, "pose": "settle"},
        ],
        "frames": [
            (0.0, {}, 0.0),
            (0.8, {
                "Waist": (-3, 0, 0),
                "Neck": (2, 0, 0),
                "LeftShoulder": (0, 0, -6),
                "RightShoulder": (0, 0, 6),
            }, 0.0),
            (1.4, {
                "Waist": (-2, 8, 2),
                "Neck": (-2, -10, 0),
                "LeftShoulder": (0, 0, -3),
                "RightShoulder": (0, 0, 3),
            }, 0.0),
            (2.0, {}, 0.0),
        ],
    },
    {
        "role": "wake",
        "name": "GuardianR15_Wake",
        "description": "Guardian notices the steal: rises from a low squat and turns toward the carrier.",
        "length_seconds": 0.5,
        "loop": False,
        "priority": 2,
        "beats": [
            {"time": 0.0, "pose": "crouched"},
            {"time": 0.2, "pose": "rise"},
            {"time": 0.32, "pose": "notice"},
            {"time": 0.5, "pose": "alert"},
        ],
        "frames": [
            (0.0, {
                "RootJoint": (-12, 0, 0),
                "Waist": (-15, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (15, 0, -8),
                "RightShoulder": (15, 0, 8),
                "LeftHip": (24, 0, 0),
                "RightHip": (24, 0, 0),
                "LeftKnee": (-36, 0, 0),
                "RightKnee": (-36, 0, 0),
            }, -0.35),
            (0.2, {
                "RootJoint": (-4, 8, 0),
                "Waist": (2, 10, 0),
                "Neck": (2, -8, 0),
                "LeftShoulder": (-8, 0, -10),
                "RightShoulder": (-12, 0, 10),
                "LeftHip": (8, 0, 0),
                "RightHip": (8, 0, 0),
                "LeftKnee": (-12, 0, 0),
                "RightKnee": (-12, 0, 0),
            }, -0.12),
            (0.32, {
                "RootJoint": (-6, 18, 0),
                "Waist": (-4, 16, 0),
                "Neck": (0, -18, 0),
                "LeftShoulder": (-18, 0, -16),
                "RightShoulder": (-24, 0, 16),
                "RightElbow": (28, 0, 0),
                "LeftHip": (6, 0, 0),
                "RightHip": (-4, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightKnee": (-6, 0, 0),
            }, 0.0),
            (0.5, {
                "RootJoint": (-6, 18, 0),
                "Waist": (-4, 16, 0),
                "Neck": (0, -18, 0),
                "LeftShoulder": (-18, 0, -16),
                "RightShoulder": (-24, 0, 16),
                "RightElbow": (28, 0, 0),
                "LeftHip": (6, 0, 0),
                "RightHip": (-4, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightKnee": (-6, 0, 0),
            }, 0.0),
        ],
    },
    {
        "role": "chase",
        "name": "GuardianR15_Chase",
        "description": "Guardian chase: long forward-leaning stride with reaching arms.",
        "length_seconds": 0.6,
        "loop": True,
        "priority": 2,
        "beats": [
            {"time": 0.0, "pose": "stride_left"},
            {"time": 0.15, "pose": "drive_left"},
            {"time": 0.3, "pose": "stride_right"},
            {"time": 0.45, "pose": "drive_right"},
            {"time": 0.6, "pose": "reach_again"},
        ],
        "frames": [
            (0.0, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (34, 0, -8),
                "RightShoulder": (-38, 0, 8),
                "LeftElbow": (24, 0, 0),
                "RightElbow": (38, 0, 0),
                "LeftHip": (34, 0, 0),
                "LeftKnee": (-12, 0, 0),
                "RightHip": (-28, 0, 0),
                "RightKnee": (-34, 0, 0),
            }, 0.0),
            (0.15, {
                "RootJoint": (-10, 0, 0),
                "Waist": (-10, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (8, 0, -8),
                "RightShoulder": (-8, 0, 8),
                "LeftElbow": (32, 0, 0),
                "RightElbow": (42, 0, 0),
                "LeftHip": (4, 0, 0),
                "LeftKnee": (-28, 0, 0),
                "RightHip": (-6, 0, 0),
                "RightKnee": (-48, 0, 0),
            }, -0.06),
            (0.3, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (-38, 0, -8),
                "RightShoulder": (34, 0, 8),
                "LeftElbow": (38, 0, 0),
                "RightElbow": (24, 0, 0),
                "LeftHip": (-28, 0, 0),
                "LeftKnee": (-34, 0, 0),
                "RightHip": (34, 0, 0),
                "RightKnee": (-12, 0, 0),
            }, 0.0),
            (0.45, {
                "RootJoint": (-10, 0, 0),
                "Waist": (-10, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (-8, 0, -8),
                "RightShoulder": (8, 0, 8),
                "LeftElbow": (42, 0, 0),
                "RightElbow": (32, 0, 0),
                "LeftHip": (-6, 0, 0),
                "LeftKnee": (-48, 0, 0),
                "RightHip": (4, 0, 0),
                "RightKnee": (-28, 0, 0),
            }, -0.06),
            (0.6, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (34, 0, -8),
                "RightShoulder": (-38, 0, 8),
                "LeftElbow": (24, 0, 0),
                "RightElbow": (38, 0, 0),
                "LeftHip": (34, 0, 0),
                "LeftKnee": (-12, 0, 0),
                "RightHip": (-28, 0, 0),
                "RightKnee": (-34, 0, 0),
            }, 0.0),
        ],
    },
    {
        "role": "strike",
        "name": "GuardianR15_Strike",
        "description": "Guardian grab at the catch: wind-up, hit with a body drop, then a held pose.",
        "length_seconds": 0.75,
        "loop": False,
        "priority": 3,
        "beats": [
            {"time": 0.0, "pose": "ready"},
            {"time": 0.15, "pose": "windup"},
            {"time": 0.3, "pose": "hit"},
            {"time": 0.75, "pose": "hold"},
        ],
        "frames": [
            (0.0, {
                "RootJoint": (-4, 0, 0),
                "Waist": (-4, 0, 0),
                "LeftShoulder": (16, 0, -8),
                "LeftElbow": (26, 0, 0),
                "RightShoulder": (10, 0, 8),
                "RightElbow": (36, 0, 0),
                "LeftHip": (8, 0, 0),
                "RightHip": (-6, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightKnee": (-8, 0, 0),
            }, 0.0),
            (0.15, {
                "RootJoint": (-2, 8, 0),
                "Waist": (4, 22, 0),
                "Neck": (2, -16, 0),
                "LeftShoulder": (28, 0, -18),
                "LeftElbow": (38, 0, 0),
                "RightShoulder": (-76, 0, 26),
                "RightElbow": (72, 0, 0),
                "LeftHip": (12, 0, 0),
                "RightHip": (-8, 0, 0),
                "LeftKnee": (-16, 0, 0),
                "RightKnee": (-12, 0, 0),
            }, 0.08),
            (0.3, {
                "RootJoint": (-10, -8, 0),
                "Waist": (-18, -20, 0),
                "Neck": (10, -8, 0),
                "LeftShoulder": (-26, 0, -22),
                "LeftElbow": (30, 0, 0),
                "RightShoulder": (86, 0, -12),
                "RightElbow": (6, 0, 0),
                "LeftHip": (18, 0, 0),
                "RightHip": (8, 0, 0),
                "LeftKnee": (-22, 0, 0),
                "RightKnee": (-26, 0, 0),
            }, -0.25),
            (0.75, {
                "RootJoint": (-5, -8, 0),
                "Waist": (-14, -20, 0),
                "Neck": (8, -8, 0),
                "LeftShoulder": (-18, 0, -20),
                "LeftElbow": (28, 0, 0),
                "RightShoulder": (74, 0, -10),
                "RightElbow": (12, 0, 0),
                "LeftHip": (15, 0, 0),
                "RightHip": (6, 0, 0),
                "LeftKnee": (-16, 0, 0),
                "RightKnee": (-18, 0, 0),
            }, -0.15),
        ],
    },
    {
        "role": "carry",
        "name": "GuardianR15_Carry",
        "description": "Guardian drags the taken pack home: low arms, bent back and heavy steps.",
        "length_seconds": 0.8,
        "loop": True,
        "priority": 2,
        "beats": [
            {"time": 0.0, "pose": "step_left"},
            {"time": 0.2, "pose": "heave"},
            {"time": 0.4, "pose": "step_right"},
            {"time": 0.6, "pose": "drag"},
            {"time": 0.8, "pose": "reset_step"},
        ],
        "frames": [
            (0.0, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-12, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (52, 0, -10),
                "LeftElbow": (34, 0, 0),
                "RightShoulder": (52, 0, 10),
                "RightElbow": (34, 0, 0),
                "LeftHip": (18, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightHip": (-12, 0, 0),
                "RightKnee": (-20, 0, 0),
            }, 0.0),
            (0.2, {
                "RootJoint": (-12, 0, 0),
                "Waist": (-18, 0, 0),
                "Neck": (6, 0, 0),
                "LeftShoulder": (64, 0, -8),
                "LeftElbow": (24, 0, 0),
                "RightShoulder": (64, 0, 8),
                "RightElbow": (24, 0, 0),
                "LeftHip": (4, 0, 0),
                "LeftKnee": (-18, 0, 0),
                "RightHip": (4, 0, 0),
                "RightKnee": (-18, 0, 0),
            }, -0.12),
            (0.4, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-12, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (52, 0, -10),
                "LeftElbow": (34, 0, 0),
                "RightShoulder": (52, 0, 10),
                "RightElbow": (34, 0, 0),
                "LeftHip": (-12, 0, 0),
                "LeftKnee": (-20, 0, 0),
                "RightHip": (18, 0, 0),
                "RightKnee": (-8, 0, 0),
            }, 0.0),
            (0.6, {
                "RootJoint": (-10, 0, 0),
                "Waist": (-15, 0, 0),
                "Neck": (7, 0, 0),
                "LeftShoulder": (58, 0, -9),
                "LeftElbow": (28, 0, 0),
                "RightShoulder": (58, 0, 9),
                "RightElbow": (28, 0, 0),
                "LeftHip": (4, 0, 0),
                "LeftKnee": (-16, 0, 0),
                "RightHip": (4, 0, 0),
                "RightKnee": (-16, 0, 0),
            }, -0.06),
            (0.8, {
                "RootJoint": (-8, 0, 0),
                "Waist": (-12, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (52, 0, -10),
                "LeftElbow": (34, 0, 0),
                "RightShoulder": (52, 0, 10),
                "RightElbow": (34, 0, 0),
                "LeftHip": (18, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightHip": (-12, 0, 0),
                "RightKnee": (-20, 0, 0),
            }, 0.0),
        ],
    },
    {
        "role": "run",
        "name": "GuardianR15_Run",
        "description": "Stock-role run loop for the clip table: fast stride with a flight lift.",
        "length_seconds": 0.6,
        "loop": True,
        "priority": 2,
        "beats": [
            {"time": 0.0, "pose": "launch"},
            {"time": 0.15, "pose": "flight"},
            {"time": 0.3, "pose": "contact"},
            {"time": 0.45, "pose": "push"},
            {"time": 0.6, "pose": "launch_again"},
        ],
        "frames": [
            (0.0, {
                "RootJoint": (-14, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (-54, 0, -6),
                "LeftElbow": (76, 0, 0),
                "RightShoulder": (50, 0, 6),
                "RightElbow": (70, 0, 0),
                "LeftHip": (44, 0, 0),
                "LeftKnee": (-18, 0, 0),
                "RightHip": (-38, 0, 0),
                "RightKnee": (-56, 0, 0),
            }, 0.0),
            (0.15, {
                "RootJoint": (-16, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (-12, 0, -6),
                "LeftElbow": (82, 0, 0),
                "RightShoulder": (8, 0, 6),
                "RightElbow": (78, 0, 0),
                "LeftHip": (6, 0, 0),
                "LeftKnee": (-46, 0, 0),
                "RightHip": (-8, 0, 0),
                "RightKnee": (-64, 0, 0),
            }, 0.16),
            (0.3, {
                "RootJoint": (-14, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (50, 0, -6),
                "LeftElbow": (70, 0, 0),
                "RightShoulder": (-54, 0, 6),
                "RightElbow": (76, 0, 0),
                "LeftHip": (-38, 0, 0),
                "LeftKnee": (-56, 0, 0),
                "RightHip": (44, 0, 0),
                "RightKnee": (-18, 0, 0),
            }, 0.0),
            (0.45, {
                "RootJoint": (-16, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (8, 0, -6),
                "LeftElbow": (78, 0, 0),
                "RightShoulder": (-12, 0, 6),
                "RightElbow": (82, 0, 0),
                "LeftHip": (-8, 0, 0),
                "LeftKnee": (-64, 0, 0),
                "RightHip": (6, 0, 0),
                "RightKnee": (-46, 0, 0),
            }, 0.16),
            (0.6, {
                "RootJoint": (-14, 0, 0),
                "Waist": (-8, 0, 0),
                "Neck": (8, 0, 0),
                "LeftShoulder": (-54, 0, -6),
                "LeftElbow": (76, 0, 0),
                "RightShoulder": (50, 0, 6),
                "RightElbow": (70, 0, 0),
                "LeftHip": (44, 0, 0),
                "LeftKnee": (-18, 0, 0),
                "RightHip": (-38, 0, 0),
                "RightKnee": (-56, 0, 0),
            }, 0.0),
        ],
    },
    {
        "role": "celebrate",
        "name": "GuardianR15_Celebrate",
        "description": "Stock-role win one-shot for the clip table: crouch, hop, arms up, land.",
        "length_seconds": 1.4,
        "loop": False,
        "priority": 3,
        "beats": [
            {"time": 0.0, "pose": "crouch"},
            {"time": 0.3, "pose": "jump"},
            {"time": 0.7, "pose": "arms_up"},
            {"time": 1.1, "pose": "pump"},
            {"time": 1.4, "pose": "land"},
        ],
        "frames": [
            (0.0, {
                "Waist": (-10, 0, 0),
                "LeftShoulder": (20, 0, -14),
                "LeftElbow": (30, 0, 0),
                "RightShoulder": (20, 0, 14),
                "RightElbow": (30, 0, 0),
                "LeftHip": (16, 0, 0),
                "RightHip": (16, 0, 0),
                "LeftKnee": (-30, 0, 0),
                "RightKnee": (-30, 0, 0),
            }, -0.25),
            (0.3, {
                "Waist": (4, 0, 0),
                "Neck": (-8, 0, 0),
                "LeftShoulder": (160, 0, -20),
                "LeftElbow": (12, 0, 0),
                "RightShoulder": (160, 0, 20),
                "RightElbow": (12, 0, 0),
                "LeftHip": (-6, 0, 0),
                "RightHip": (-6, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightKnee": (-8, 0, 0),
            }, 0.35),
            (0.7, {
                "Waist": (0, 0, 0),
                "Neck": (-10, 0, 0),
                "LeftShoulder": (170, 0, -24),
                "LeftElbow": (8, 0, 0),
                "RightShoulder": (170, 0, 24),
                "RightElbow": (8, 0, 0),
                "LeftHip": (4, 0, 0),
                "RightHip": (-4, 0, 0),
                "LeftKnee": (-8, 0, 0),
                "RightKnee": (-8, 0, 0),
            }, 0.10),
            (1.1, {
                "Waist": (-4, 0, 0),
                "Neck": (-6, 0, 0),
                "LeftShoulder": (150, 0, -18),
                "LeftElbow": (26, 0, 0),
                "RightShoulder": (150, 0, 18),
                "RightElbow": (26, 0, 0),
                "LeftHip": (6, 0, 0),
                "RightHip": (6, 0, 0),
                "LeftKnee": (-12, 0, 0),
                "RightKnee": (-12, 0, 0),
            }, 0.0),
            (1.4, {
                "Waist": (-5, 0, 0),
                "Neck": (0, 0, 0),
                "LeftShoulder": (60, 0, -12),
                "LeftElbow": (30, 0, 0),
                "RightShoulder": (60, 0, 12),
                "RightElbow": (30, 0, 0),
                "LeftHip": (10, 0, 0),
                "RightHip": (10, 0, 0),
                "LeftKnee": (-18, 0, 0),
                "RightKnee": (-18, 0, 0),
            }, -0.10),
        ],
    },
]

PRIORITY_TOKEN = {1: 0, 2: 1, 3: 2}


def fmt(value: float) -> str:
    rounded = round(value * 1e7) / 1e7
    if rounded == 0:
        return "0"
    return str(rounded)


def esc(text: str) -> str:
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def euler_xyz_matrix(rx: float, ry: float, rz: float):
    """R = Rz(rz) @ Ry(ry) @ Rx(rx), angles in degrees (matches Roblox X, then Y, then Z)."""
    ax, ay, az = math.radians(rx), math.radians(ry), math.radians(rz)
    cx, sx = math.cos(ax), math.sin(ax)
    cy, sy = math.cos(ay), math.sin(ay)
    cz, sz = math.cos(az), math.sin(az)
    rx_m = ((1, 0, 0), (0, cx, -sx), (0, sx, cx))
    ry_m = ((cy, 0, sy), (0, 1, 0), (-sy, 0, cy))
    rz_m = ((cz, -sz, 0), (sz, cz, 0), (0, 0, 1))
    def mul(a, b):
        return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))
    return mul(rz_m, mul(ry_m, rx_m))


def pose_cframe(joint_angles, part_name: str, root_drop: float):
    """Return (x, y, z, r00..r22) for one Pose relative to the rest pose."""
    if part_name == "HumanoidRootPart":
        return (0.0, -root_drop, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)
    joint = POSE_TO_JOINT[part_name]
    rx, ry, rz = joint_angles.get(joint, (0.0, 0.0, 0.0))
    m = euler_xyz_matrix(rx, ry, rz)
    return (0.0, 0.0, 0.0, m[0][0], m[0][1], m[0][2], m[1][0], m[1][1], m[1][2], m[2][0], m[2][1], m[2][2])


def clip_to_rbxmx(clip) -> str:
    ref = 0
    lines: list[str] = []

    def next_ref() -> str:
        nonlocal ref
        value = f"RBX{ref:08X}"
        ref += 1
        return value

    def ind(level: int) -> str:
        return "\t" * level

    def prop(level: int, tag: str, name: str, text) -> None:
        lines.append(f"{ind(level)}<{tag} name=\"{name}\">{esc(str(text))}</{tag}>")

    lines.append('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">')
    lines.append(f'\t<Item class="KeyframeSequence" referent="{next_ref()}">')
    lines.append("\t\t<Properties>")
    prop(3, "bool", "Loop", "true" if clip["loop"] else "false")
    prop(3, "string", "Name", clip["name"])
    prop(3, "token", "Priority", PRIORITY_TOKEN[clip["priority"]])
    lines.append("\t\t</Properties>")

    t0, ang0, drop0 = clip["frames"][0]
    root_cf = pose_cframe(ang0, "HumanoidRootPart", drop0)

    def emit_pose(part_name: str, joint_angles, root_drop: float, level: int) -> None:
        cf = pose_cframe(joint_angles, part_name, root_drop)
        lines.append(f'{ind(level)}<Item class="Pose" referent="{next_ref()}">')
        lines.append(f"{ind(level + 1)}<Properties>")
        lines.append(f'{ind(level + 2)}<CoordinateFrame name="CFrame">')
        for field, value in zip(("X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"), cf):
            lines.append(f"{ind(level + 3)}<{field}>{fmt(value)}</{field}>")
        lines.append(f"{ind(level + 2)}</CoordinateFrame>")
        prop(level + 2, "token", "EasingDirection", 0)
        prop(level + 2, "token", "EasingStyle", 0)
        prop(level + 2, "float", "MaskWeight", 0)
        prop(level + 2, "string", "Name", part_name)
        prop(level + 2, "float", "Weight", 1)
        lines.append(f"{ind(level + 1)}</Properties>")
        for child in POSE_HIERARCHY[part_name]:
            emit_pose(child, joint_angles, root_drop, level + 1)
        lines.append(f"{ind(level)}</Item>")

    for t, angles, drop in clip["frames"]:
        lines.append(f'\t\t<Item class="Keyframe" referent="{next_ref()}">')
        lines.append("\t\t\t<Properties>")
        prop(4, "string", "Name", "Keyframe")
        prop(4, "float", "Time", fmt(t))
        lines.append("\t\t\t</Properties>")
        emit_pose("HumanoidRootPart", angles, drop, 3)
        lines.append("\t\t</Item>")
    lines.append("\t</Item>")
    lines.append("</roblox>")
    return "\n".join(lines) + "\n"


def key_table(clip):
    joints = sorted({joint for _, angles, _ in clip["frames"] for joint in angles})
    if "RootJoint" in joints:
        joints.remove("RootJoint")
        joints.insert(0, "RootJoint")
    keys = []
    for t, angles, _ in clip["frames"]:
        for joint in joints:
            rx, ry, rz = angles.get(joint, (0.0, 0.0, 0.0))
            dominant = max((rx, ry, rz), key=abs)
            keys.append({"time": t, "joint": joint, "angle_deg": round(dominant, 3)})
    keys.sort(key=lambda row: row["time"])
    return {
        "role": clip["role"],
        "name": clip["name"],
        "length_seconds": clip["length_seconds"],
        "loop": clip["loop"],
        "priority": clip["priority"],
        "joints": joints,
        "keys": keys,
        "beats": clip["beats"],
    }


def validate(clip) -> None:
    length = clip["length_seconds"]
    frames = clip["frames"]
    if abs(frames[0][0]) > 1e-9 or abs(frames[-1][0] - length) > 1e-9:
        raise SystemExit(f"{clip['name']}: key times must run from 0 to {length}")
    for (ta, _, _), (tb, _, _) in zip(frames, frames[1:]):
        if tb <= ta:
            raise SystemExit(f"{clip['name']}: key times must rise")
    if clip["loop"] and frames[0][1] != frames[-1][1]:
        raise SystemExit(f"{clip['name']}: loop clip start pose must equal end pose")
    for _, angles, _ in frames:
        neck = angles.get("Neck", (0, 0, 0))
        if max(abs(neck[0]), abs(neck[1]), abs(neck[2])) > 25:
            raise SystemExit(f"{clip['name']}: Neck over 25 deg")
        for joint, (rx, ry, rz) in angles.items():
            if joint not in JOINT_POSE_PART:
                raise SystemExit(f"{clip['name']}: unknown joint {joint}")
            if max(abs(rx), abs(ry), abs(rz)) > 180:
                raise SystemExit(f"{clip['name']}: {joint} angle over 180 deg")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    table = {"rig": "R15", "clips": []}
    summary = []
    for clip in CLIPS:
        validate(clip)
        xml = clip_to_rbxmx(clip)
        path = OUT_DIR / f"{clip['name']}.rbxmx"
        path.write_text(xml, encoding="utf8")
        table["clips"].append(key_table(clip))
        summary.append({
            "role": clip["role"],
            "name": clip["name"],
            "length_seconds": clip["length_seconds"],
            "loop": clip["loop"],
            "priority": clip["priority"],
            "keyframes": len(clip["frames"]),
            "rbxmx": str(path.relative_to(ROOT)),
            "bytes": len(xml.encode("utf8")),
        })
        print(f"wrote {path.relative_to(ROOT)} ({len(xml)} bytes, {clip['length_seconds']}s, {'loop' if clip['loop'] else 'once'})")
    CLIP_TABLE.write_text(json.dumps(table, indent=2) + "\n", encoding="utf8")
    (OUT_DIR / "build_summary.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf8")
    print(f"wrote {CLIP_TABLE.relative_to(ROOT)} ({len(table['clips'])} clips)")


if __name__ == "__main__":
    main()
