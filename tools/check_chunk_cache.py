"""Create and verify a release-local Lua 5.1 bytecode cache."""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import subprocess


def sources(root):
    for addon in sorted(root.glob("MidnightSimpleUnitFrames*")):
        if addon.is_dir():
            yield from sorted(addon.rglob("*.lua"))
    yield from sorted((root / "tools/tests").glob("*.lua"))
    yield from sorted((root / "tools").glob("*.lua"))
    yield from sorted((root / ".github/scripts").glob("*.lua"))


def build(root, directory, lua):
    directory.mkdir()
    manifest = {}
    snapshot = directory / "sources.bin"
    with snapshot.open("wb") as stream:
        for path in sources(root):
            content = path.read_bytes()
            manifest[path.as_posix()] = hashlib.sha256(content).hexdigest()
            stream.write((path.as_posix() + "\n" + str(len(content)) + "\n").encode())
            stream.write(content)
    (directory / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")
    subprocess.run([lua, str(root / "tools/check_chunk_cache.lua"), "--compile",
                    str(snapshot), str(directory / "chunks.bin"), str(directory / "index.lua")], check=True)
    snapshot.unlink()
    print(f"Compiled fresh input snapshot of {len(manifest)} Lua files")


def verify(root, directory):
    manifest = json.loads((directory / "manifest.json").read_text(encoding="utf-8"))
    actual = {path.as_posix(): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources(root)}
    changed = sorted(name for name in actual.keys() | manifest.keys() if actual.get(name) != manifest.get(name))
    if changed:
        raise SystemExit("Lua release inputs changed while testing:\n" + "\n".join(changed))
    print(f"Verified the SHA-256 of all {len(manifest)} release cache inputs")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("build", "verify"))
    parser.add_argument("directory", type=Path)
    parser.add_argument("--lua")
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    if args.action == "build":
        if not args.lua:
            parser.error("--lua is required to build the cache")
        build(root, args.directory.resolve(), args.lua)
    else:
        verify(root, args.directory.resolve())
