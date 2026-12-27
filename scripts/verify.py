"""Verify gate for the steal-and-run quick starter. Stdlib Python 3.10+.

Run from the game folder:
    python scripts/verify.py
    uv run --no-project python scripts/verify.py

Checks, in order: required files, Selene lint, Lune rules checks, Rojo place
build, binary .rbxl header, and Lune place structure checks.
A nonzero exit is a stop. It does not run the Roblox engine.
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
    "README.md", "config.luau", "default.project.json", "rokit.toml", "selene.toml",
    "src/shared/Rules.luau", "src/server/init.server.luau", "src/server/World.luau",
    "src/server/PlayerData.luau", "src/server/Plots.luau", "src/server/Items.luau",
    "src/server/Guardians.luau", "src/server/Economy.luau", "src/client/init.client.luau",
    "tests/rules.spec.luau", "tests/place.spec.luau",
]


def fail(message: str) -> int:
    print(f"FAIL: {message}", file=sys.stderr)
    return 1


def run(command: list[str], label: str) -> int:
    result = subprocess.run(command, cwd=ROOT)
    if result.returncode != 0:
        print(f"FAIL: {label} exited with code {result.returncode}", file=sys.stderr)
        return result.returncode or 1
    return 0


def main() -> int:
    print("Verify gate: steal-and-run template")
    missing = [name for name in REQUIRED_FILES if not (ROOT / name).is_file()]
    if missing:
        return fail("missing required files: " + ", ".join(missing))
    print("  pass  required files exist")

    tools: dict[str, str] = {}
    for name in TOOLS:
        path = shutil.which(name)
        if not path:
            return fail(f"{name} not found on PATH. Run: rokit install")
        tools[name] = path

    code = run([tools["selene"], "config.luau", "src", "tests"], "selene lint")
    if code != 0:
        return code
    print("  pass  selene lint")

    code = run([tools["lune"], "run", "tests/rules.spec.luau"], "rules checks")
    if code != 0:
        return code
    print("  pass  rules checks")

    BUILD.parent.mkdir(exist_ok=True)
    if BUILD.exists():
        BUILD.unlink ()
    code = run([tools["rojo"], "build", "default.project.json", "-o", str(BUILD.relative_to(ROOT))], "place build")
    if code != 0:
        return code
    if BUILD.read_bytes()[:len(BINARY_MAGIC)] != BINARY_MAGIC:
        return fail("built place does not start with the binary .rbxl header")
    print("  pass  place builds as a binary .rbxl")

    code = run([tools["lune"], "run", "tests/place.spec.luau"], "place structure checks")
    if code != 0:
        return code
    print("  pass  place structure checks")
    print("PASS: steal-and-run template verify gate")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
