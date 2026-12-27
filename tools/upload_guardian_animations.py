#!/usr/bin/env python3
"""Upload the guardian KeyframeSequence clips to Roblox as Animation assets.

Run from the game folder with ROBLOX_API_KEY set:
    python3 tools/build_guardian_animations.py
    python3 tools/upload_guardian_animations.py

The creator is the owner of Steal and Run (universe 10795558420, user 99454012).
The script is idempotent: an asset already recorded in docs/guardian_asset_ids.json
is skipped unless --force is given. Pending upload operations are kept in
build/animations/pending_ops.json so a timed-out run can resume without a duplicate.
It never prints the API key.
"""
from __future__ import annotations

import argparse
import json
import os
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BUILD_DIR = ROOT / "build" / "animations"
TABLE_PATH = ROOT / "docs" / "guardian_clips.json"
IDS_PATH = ROOT / "docs" / "guardian_asset_ids.json"
OPS_PATH = BUILD_DIR / "pending_ops.json"
API = "https://apis.roblox.com"
CREATOR = {"userId": "99454012"}
CLIP_ORDER = ["idle", "wake", "chase", "strike", "carry", "run", "celebrate"]


def redact(text, key: str) -> str:
    return str(text).replace(key, "<REDACTED>") if key else str(text)


def request(label: str, method: str, path: str, key: str, body: bytes | None = None, headers: dict | None = None):
    req = urllib.request.Request(f"{API}{path}", data=body, method=method)
    req.add_header("x-api-key", key)
    for name, value in (headers or {}).items():
        req.add_header(name, value)
    try:
        with urllib.request.urlopen(req, timeout=60) as response:
            text = response.read().decode("utf8", "replace")
            status = response.status
    except urllib.error.HTTPError as error:
        text = error.read().decode("utf8", "replace")
        status = error.code
    try:
        parsed = json.loads(text)
    except ValueError:
        parsed = None
    if status >= 400 and status != 404:
        print(f"[{label}] HTTP {status}: {redact(text[:1000], key)}")
    return status, parsed, redact(text, key)


def multipart(display_name: str, description: str, filename: str, data: bytes):
    boundary = "----GuardianAnimationsBoundary7f3a9c"
    parts = []

    def add(name: str, value, content_type: str | None = None, file_name: str | None = None):
        head = f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\""
        if file_name:
            head += f"; filename=\"{file_name}\""
        if content_type:
            head += f"\r\nContent-Type: {content_type}"
        parts.append(head.encode("utf8") + b"\r\n\r\n" + (value if isinstance(value, bytes) else value.encode("utf8")) + b"\r\n")

    add("request", json.dumps({
        "assetType": "Animation",
        "displayName": display_name,
        "description": description,
        "creationContext": {"creator": CREATOR},
    }))
    add("fileContent", data, "model/x-rbxm", filename)
    parts.append(f"--{boundary}--\r\n".encode("utf8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def read_json(path: Path, default):
    if path.is_file():
        try:
            return json.loads(path.read_text(encoding="utf8"))
        except ValueError:
            pass
    return default


def write_ids(by_name: dict, by_role: dict) -> None:
    clips = []
    for role in CLIP_ORDER:
        name = by_role[role]["name"]
        if name in by_name:
            clips.append(by_name[name])
    out = {
        "creator": CREATOR,
        "universe": "10795558420",
        "rig": "R15",
        "note": "Uploaded with the Open Cloud Assets API for Steal and Run. assetId is ready for Animation.AnimationId.",
        "clips": clips,
    }
    IDS_PATH.write_text(json.dumps(out, indent=2) + "\n", encoding="utf8")


def make_entry(role: str, clip: dict, asset_id: str, meta: dict, display_name: str) -> dict:
    return {
        "role": role,
        "name": clip["name"],
        "id": str(asset_id),
        "assetId": f"rbxassetid://{asset_id}",
        "displayName": display_name,
        "assetType": meta.get("assetType"),
        "moderationState": (meta.get("moderationResult") or {}).get("moderationState"),
        "length_seconds": clip["length_seconds"],
        "loop": clip["loop"],
        "priority": clip["priority"],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    table = read_json(TABLE_PATH, {"clips": []})
    by_role = {clip["role"]: clip for clip in table.get("clips", [])}
    missing = [role for role in CLIP_ORDER if role not in by_role]
    if missing:
        print(f"clip table missing roles: {', '.join(missing)}")
        return 1
    existing = read_json(IDS_PATH, {"clips": []})
    by_name = {entry["name"]: entry for entry in existing.get("clips", [])}
    pending = read_json(OPS_PATH, {})

    if args.dry_run:
        for role in CLIP_ORDER:
            clip = by_role[role]
            print(f"{role}: {clip['name']} -> {by_name.get(clip['name'], {}).get('id', '(not uploaded)')}")
        return 0

    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        print("ROBLOX_API_KEY is not set")
        return 1

    # 1. Create operations for every clip that has no asset id yet.
    for role in CLIP_ORDER:
        clip = by_role[role]
        if clip["name"] in by_name and not args.force:
            print(f"{role}: already uploaded as {by_name[clip['name']]['id']}, skipping")
            continue
        if not args.force and clip["name"] in pending:
            print(f"{role}: resuming pending operation {pending[clip['name']]['operationId']}")
            continue
        path = BUILD_DIR / f"{clip['name']}.rbxmx"
        if not path.is_file():
            print(f"missing {path.relative_to(ROOT)}; run python3 tools/build_guardian_animations.py first")
            return 1
        data = path.read_bytes()
        display_name = f"Steal and Run R15 {clip['name']}"
        description = f"Steal and Run zone 1 guardian R15 animation, role {role}."
        body, content_type = multipart(display_name, description, f"{clip['name']}.rbxmx", data)
        status, parsed, text = request(f"create {role}", "POST", "/assets/v1/assets", key, body, {"Content-Type": content_type})
        if status in (401, 403) or status >= 400 or not parsed or not parsed.get("path"):
            print(f"create failed for {role}: {text[:1000]}")
            return 3
        op_path = parsed["path"]
        pending[clip["name"]] = {"role": role, "operationId": parsed.get("operationId"), "path": op_path, "displayName": display_name}
        OPS_PATH.write_text(json.dumps(pending, indent=2) + "\n", encoding="utf8")
        print(f"{role}: created operation {parsed.get('operationId')}")

    # 2. Poll all pending operations together.
    started = time.time()
    while pending and time.time() - started < 270:
        for name, op in list(pending.items()):
            role = op["role"]
            clip = by_role[role]
            status, parsed, text = request(f"poll {role}", "GET", f"/assets/v1/{op['path']}", key)
            if status != 200 or not parsed:
                continue
            if not parsed.get("done"):
                continue
            if parsed.get("error"):
                print(f"{role}: operation error: {redact(json.dumps(parsed['error']), key)}")
                del pending[name]
                OPS_PATH.write_text(json.dumps(pending, indent=2) + "\n", encoding="utf8")
                continue
            asset = parsed.get("response") or {}
            asset_id = str(asset.get("assetId"))
            meta = asset
            state = (asset.get("moderationResult") or {}).get("moderationState")
            wait_started = time.time()
            while state not in ("Approved", "Rejected") and time.time() - wait_started < 30:
                time.sleep(2)
                meta_status, meta_parsed, _ = request(f"metadata {role}", "GET", f"/assets/v1/assets/{asset_id}", key)
                if meta_status == 200 and meta_parsed:
                    meta = meta_parsed
                    state = (meta.get("moderationResult") or {}).get("moderationState", state)
            by_name[clip["name"]] = make_entry(role, clip, asset_id, meta, op["displayName"])
            del pending[name]
            OPS_PATH.write_text(json.dumps(pending, indent=2) + "\n", encoding="utf8")
            write_ids(by_name, by_role)
            print(f"  {role}: asset {asset_id}, type {meta.get('assetType')}, moderation {state}")
        if pending:
            time.sleep(3)

    write_ids(by_name, by_role)
    if pending:
        print(f"pending operations left: {', '.join(pending)} (rerun to resume)")
        return 3
    print(f"done: {len(by_name)}/{len(CLIP_ORDER)} clips recorded")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
