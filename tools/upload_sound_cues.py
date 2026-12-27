#!/usr/bin/env python3
"""Upload the six short sound cues and the music bed to Roblox as Audio assets.

Run from the game folder with ROBLOX_API_KEY set:
    bash tools/build_sound_cues.sh
    python3 tools/upload_sound_cues.py

The creator is the owner of Steal and Run (universe 10795558420, user 99454012).
The script updates docs/sounds.json with approved ids. If moderation is still
Reviewing when the wait ends, the id stays empty (silent fallback), the entry is
marked Pending with pendingAssetId, and a rerun polls it again. Pending upload
operations are kept in build/sounds/pending_ops.json so a rerun does not create
duplicates. It never prints the API key.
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
BUILD_DIR = ROOT / "build" / "sounds"
TABLE_PATH = ROOT / "docs" / "sounds.json"
OPS_PATH = BUILD_DIR / "pending_ops.json"
API = "https://apis.roblox.com"
CREATOR = {"userId": "99454012"}
DISPLAY_NAMES = {
    "pack_take": "Steal and Run Pack Take",
    "guardian_wake": "Steal and Run Guardian Wake",
    "caught": "Steal and Run Caught",
    "deposit": "Steal and Run Deposit",
    "rebirth": "Steal and Run Rebirth",
    "upgrade": "Steal and Run Upgrade",
    "music": "Steal and Run Music Bed",
}
DESCRIPTIONS = {
    "music": "Steal and Run quiet looping music bed of slow sine chords. Own ffmpeg synthesis, 40 seconds.",
}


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
    boundary = "----SoundCuesBoundary4b6d2e"
    parts = []

    def add(name: str, value, content_type: str | None = None, file_name: str | None = None):
        head = f"--{boundary}\r\nContent-Disposition: form-data; name=\"{name}\""
        if file_name:
            head += f"; filename=\"{file_name}\""
        if content_type:
            head += f"\r\nContent-Type: {content_type}"
        parts.append(head.encode("utf8") + b"\r\n\r\n" + (value if isinstance(value, bytes) else value.encode("utf8")) + b"\r\n")

    add("request", json.dumps({
        "assetType": "Audio",
        "displayName": display_name,
        "description": description,
        "creationContext": {"creator": CREATOR},
    }))
    add("fileContent", data, "audio/wav", filename)
    parts.append(f"--{boundary}--\r\n".encode("utf8"))
    return b"".join(parts), f"multipart/form-data; boundary={boundary}"


def read_json(path: Path, default):
    if path.is_file():
        try:
            return json.loads(path.read_text(encoding="utf8"))
        except ValueError:
            pass
    return default


def write_json(path: Path, data) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")


def poll_metadata(moment: str, asset_id: str, key: str, wait_seconds: float = 25) -> tuple[str, dict | None]:
    """Return (moderationState, metadata) for an asset id."""
    state = None
    meta = None
    started = time.time()
    while True:
        status, parsed, _ = request(f"metadata {moment}", "GET", f"/assets/v1/assets/{asset_id}", key)
        if status == 200 and parsed:
            meta = parsed
            state = (meta.get("moderationResult") or {}).get("moderationState") or state
        if state in ("Approved", "Rejected") or time.time() - started >= wait_seconds:
            return state or "Reviewing", meta
        time.sleep(2)


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--force", action="store_true")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--wait", type=float, default=90.0, help="seconds to wait for moderation after operations finish")
    args = parser.parse_args()

    table = read_json(TABLE_PATH, {"sounds": []})
    by_moment = {entry["moment"]: entry for entry in table.get("sounds", [])}
    pending = read_json(OPS_PATH, {})

    uploadable = [entry for entry in table.get("sounds", []) if entry.get("file")]
    if args.dry_run:
        for entry in uploadable:
            print(f"{entry['moment']}: id={entry.get('id') or '(empty)'} state={entry.get('moderationState')} file={entry['file']}")
        return 0

    key = os.environ.get("ROBLOX_API_KEY")
    if not key:
        print("ROBLOX_API_KEY is not set")
        return 1

    # 1. Create operations for cue entries that have no id and no pending operation.
    for entry in uploadable:
        moment = entry["moment"]
        if entry.get("id") and not args.force:
            print(f"{moment}: already has id {entry['id']}, skipping")
            continue
        if pending.get(moment) and not args.force:
            print(f"{moment}: resuming pending operation {pending[moment].get('operationId')}")
            continue
        if entry.get("pendingAssetId") and not args.force:
            print(f"{moment}: polling pending asset {entry['pendingAssetId']}")
            continue
        path = ROOT / entry["file"]
        if not path.is_file():
            print(f"missing {entry['file']}; run bash tools/build_sound_cues.sh first")
            return 1
        data = path.read_bytes()
        display_name = DISPLAY_NAMES.get(moment, f"Steal and Run {moment}")
        description = DESCRIPTIONS.get(
            moment,
            f"Steal and Run short synthesized cue for {moment}. Own ffmpeg tones and noise, under 1 second.",
        )
        body, content_type = multipart(display_name, description, f"{moment}.wav", data)
        status, parsed, text = request(f"create {moment}", "POST", "/assets/v1/assets", key, body, {"Content-Type": content_type})
        if status in (401, 403) or status >= 400 or not parsed or not parsed.get("path"):
            print(f"create failed for {moment}: {text[:1000]}")
            return 3
        pending[moment] = {
            "operationId": parsed.get("operationId"),
            "path": parsed["path"],
            "displayName": display_name,
        }
        write_json(OPS_PATH, pending)
        print(f"{moment}: created operation {parsed.get('operationId')}")

    # 2. Poll pending upload operations until done.
    started = time.time()
    polled_assets = []
    while pending and time.time() - started < 180:
        for moment, op in list(pending.items()):
            status, parsed, _ = request(f"poll {moment}", "GET", f"/assets/v1/{op['path']}", key)
            if status != 200 or not parsed or not parsed.get("done"):
                continue
            if parsed.get("error"):
                print(f"{moment}: operation error: {redact(json.dumps(parsed['error']), key)}")
                del pending[moment]
                write_json(OPS_PATH, pending)
                continue
            asset = parsed.get("response") or {}
            asset_id = str(asset.get("assetId"))
            polled_assets.append((moment, asset_id))
            del pending[moment]
            write_json(OPS_PATH, pending)
        if pending:
            time.sleep(3)
    if pending:
        print(f"pending operations left: {', '.join(pending)} (rerun to resume)")

    # 3. Poll metadata for new asset ids and earlier pendingAssetIds.
    for moment, asset_id in polled_assets:
        entry = by_moment.get(moment)
        if entry is not None:
            entry["pendingAssetId"] = asset_id
    for entry in uploadable:
        if entry.get("id") and not args.force:
            continue
        asset_id = entry.get("pendingAssetId")
        if not asset_id:
            continue
        moment = entry["moment"]
        state, meta = poll_metadata(moment, asset_id, key, wait_seconds=min(25, max(2, args.wait)))
        if state == "Approved":
            entry["id"] = f"rbxassetid://{asset_id}"
            entry["moderationState"] = "Approved"
            entry.pop("pendingAssetId", None)
            if meta and meta.get("displayName"):
                entry["displayName"] = meta["displayName"]
            print(f"  {moment}: asset {asset_id}, moderation Approved")
        elif state == "Rejected":
            entry["id"] = ""
            entry["moderationState"] = "Rejected"
            entry.pop("pendingAssetId", None)
            print(f"  {moment}: asset {asset_id}, moderation Rejected")
        else:
            entry["id"] = ""
            entry["moderationState"] = "Pending"
            print(f"  {moment}: asset {asset_id}, moderation {state}; id left empty")
        write_json(TABLE_PATH, table)

    write_json(TABLE_PATH, table)
    waiting = [entry["moment"] for entry in uploadable if not entry.get("id")]
    approved = [entry["moment"] for entry in uploadable if entry.get("id")]
    print(f"approved cues: {', '.join(approved) if approved else '(none)'}")
    print(f"waiting cues: {', '.join(waiting) if waiting else '(none)'}")
    if pending:
        return 3
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
