"""Refresh the standalone Options catalog from the public installer choices (requires cbor2)."""
import argparse
import base64
import json
from pathlib import Path
import re
import textwrap
import zlib

import cbor2

ROOT = Path(__file__).resolve().parents[1]
MEDIA = b"Interface\\AddOns\\MSUF_Suite\\Media\\"
LOCAL = b"Interface\\AddOns\\MidnightSimpleUnitFrames\\Media\\Presets\\"


def standalone_frames(db):
    """Place frames around the authored center when there is no Suite cooldown row."""
    general, bars = db[b"general"], db[b"bars"]
    if general.get(b"anchorName") == b"EssentialCooldownViewer":
        general[b"anchorName"] = b"UIParent"
        general[b"anchorToCooldown"] = False
        center = general[b"cooldownAnchorLayoutY"]
        for unit, side in ((b"player", -1), (b"target", 1)):
            frame = db[unit]
            # Mirror CooldownAnchorRule's 20-unit gap around the central resource bars.
            frame[b"anchorFrameName"] = b"UIParent"
            frame[b"anchorToUnitframe"] = b"FREE"
            frame[b"offsetX"] += side * (20 + (frame[b"width"] + bars[b"classPowerWidth"]) / 2)
            frame[b"offsetY"] += center
        general[b"castbarPlayerAnchorToUtility"] = False
        general[b"castbarPlayerMatchWidth"] = False
        # The detached castbar is centered one half-height below the two icon rows.
        general[b"castbarPlayerDetached"] = True
        general[b"castbarPlayerOffsetY"] = center - 31 / 2 - 1 - 28 - general[b"castbarPlayerBarHeight"] / 2
    if bars.get(b"classPowerAnchorToCooldown"):
        # Without a viewer the resource bar uses the player's top left, inset by 2.
        player = db[b"player"]
        top = -131 if general.get(b"cooldownAnchorLayoutY") else -120
        bars[b"classPowerOffsetX"] = -player[b"offsetX"] + (player[b"width"] - bars[b"classPowerWidth"]) / 2 - 2
        bars[b"classPowerOffsetY"] = top - player[b"offsetY"] - player[b"height"] / 2 + 2
        bars[b"classPowerAnchorToCooldown"] = False
        bars[b"classPowerWidthMode"] = b"custom"
        bars[b"detachedPowerBarWidthMode"] = b"manual"
    raid = db[b"gf_raid"]
    if raid[b"enabled"] and raid[b"maxColumns"] * raid[b"unitsPerColumn"] < 40:
        # The Suite widens a one-group raid grid to a full raid while it fits the screen: use the same grid.
        raid.update({b"anchorToFrame": b"UIParent", b"anchorPoint": b"TOPLEFT", b"point": b"TOPLEFT", b"relativePoint": b"TOPLEFT",
                     b"offsetX": 12, b"offsetY": -218, b"maxColumns": 5, b"unitsPerColumn": 8,
                     b"width": 94, b"height": 42, b"spacing": 2, b"nameFontSize": 11})


def suite_textures(suite):
    """The files behind the SharedMedia names only the Suite registers: Core alone draws a plain bar for the name."""
    source = (suite / "MSUF_Suite/Core/InstallerYulu.lua").read_text(encoding="utf-8-sig")
    rows = re.findall(r'\["([^"]+)"\] = MEDIA \.\. "([^"]+)"', source)
    if not rows:
        raise ValueError("Check the Suite's SharedMedia list")
    return {name.encode(): MEDIA + path.replace("\\\\", "\\").encode() for name, path in rows}


def frames(suite, stem, output):
    textures = suite_textures(suite)
    source = (suite / "MSUF_Suite_Presets" / (stem + "Factory.lua")).read_text(encoding="utf-8-sig")
    field = stem + ("UnitFramesCompact" if stem == "ModernDark" else "FramesCompact")
    body = source.split("Suite." + field + " =", 1)[1].split("\nSuite.", 1)[0]
    compact = "".join(re.findall(r"\[\[([a-zA-Z0-9+/=:]+)\]\]", body))
    if not compact.startswith("MSUF3:"):
        raise ValueError(f"{field} is not a Core profile")
    raw = zlib.decompress(base64.b64decode(compact[6:], validate=True), -15)
    profile = cbor2.loads(raw)
    full = profile.get(b"msuf6", profile)
    if full[b"kind"] != b"all" or b"suite" in full[b"payload"]:
        raise ValueError(f"{field} is not a full frame preset")
    standalone_frames(full[b"payload"])
    for row in full[b"payload"].values():
        if isinstance(row, dict):
            for key, value in row.items():
                value = textures.get(value, value) if isinstance(value, bytes) else value
                if isinstance(value, bytes) and value.startswith(MEDIA):
                    relative = value[len(MEDIA):].decode("ascii").replace("\\", "/")
                    if not re.fullmatch(r"(?:\w+/)*\w+\.tga", relative):
                        raise ValueError(relative)
                    data = (suite / "MSUF_Suite/Media" / relative).read_bytes()
                    output["MidnightSimpleUnitFrames/Media/Presets/" + relative] = data
                    row[key] = LOCAL + value[len(MEDIA):]
    # Match the client-aware snapshot chosen by Core. Discard its redundant legacy copy.
    if b"msuf6" in profile:
        profile = {b"addon": profile[b"addon"], b"fmt": profile[b"fmt"], **full}
    encoded = cbor2.dumps(profile)
    if b"MSUF_Suite" in encoded:
        raise ValueError(f"{field} still needs a Suite asset")
    if encoded == raw:
        return compact
    return "MSUF3:" + base64.b64encode(zlib.compress(encoded, level=9, wbits=-15)).decode("ascii")


def generate(suite):
    source = (suite / "MSUF_Suite/Core/InstallerProfiles.lua").read_text(encoding="utf-8-sig")
    layouts = source.split("Picker.Layouts = {", 1)[1].split("\n}", 1)[0]
    choices = re.findall(r'^\s*\{ "(\w+)", "([^"]+)",', layouts, re.M)
    if not choices or len(choices) != layouts.count("{"):
        raise ValueError("Check the public installer layout list")
    files, rows = {}, []
    lines = ["-- Generated by tools/generate_setup_frame_presets.py. Only Core frame profiles and their artwork.",
             "local _, MSUF = ...", ""]
    for key, name in choices:
        stem = key[0].upper() + key[1:]
        variants = [stem, stem + "Forever"] if key == "preMidnight" else [stem]
        prefix = f"local {stem} = "
        if len(variants) == 2:
            prefix += "not MSUF.Client.IsForever and "
        for variant in variants:
            data = frames(suite, variant, files)
            lines.append(prefix + "table.concat({")
            lines += [f"    [[{part}]]," for part in textwrap.wrap(data, 132)]
            prefix = "}) or "
        lines += ["})", ""]
        rows.append(f'        {{ key = "{key}", name = {json.dumps(name)}, compact = {stem} }},')
    lines += ["function MSUF.MSUF2.StandaloneFramePresets()", "    return {", *rows, "    }", "end", ""]
    files["MidnightSimpleUnitFrames_Options/State/MSUF_SetupFramePresets.lua"] = "\n".join(lines).encode()
    return files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--suite", type=Path, default=ROOT.parent / "MSUF-Suite")
    parser.add_argument("--write", action="store_true", help="Update local files instead of checking them")
    args = parser.parse_args()
    outputs = generate(args.suite)
    stale = []
    for path, data in outputs.items():
        dest = ROOT / path
        existing = dest.read_bytes() if dest.exists() else None
        if existing and path.endswith(".lua"):
            existing = existing.replace(b"\r\n", b"\n")
        if existing != data:
            stale.append(path)
            if args.write:
                dest.parent.mkdir(parents=True, exist_ok=True)
                dest.write_bytes(data)
    if stale and not args.write:
        raise SystemExit("Stale standalone presets: " + ", ".join(stale))
    print(f"Standalone presets checked {len(outputs)} files, updated {len(stale)}")


if __name__ == "__main__":
    main()
