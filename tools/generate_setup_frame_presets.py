"""Refresh the standalone Options catalog from the public installer choices (requires cbor2)."""
import argparse
import base64
import json
import os
import shutil
from pathlib import Path
import re
import textwrap
import zlib

import cbor2

from generate_setup_module_preview import lua_run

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


def free_arena(db):
    """Stand arena frames on the screen, like the boss frames, where they were authored beside the target frame."""
    arena, target = db[b"arena"], db[b"target"]
    if arena.get(b"anchorToUnitframe") == b"target":
        arena[b"anchorFrameName"], arena[b"anchorToUnitframe"] = b"UIParent", b"FREE"
        for key in (b"offsetX", b"offsetY"):
            arena[key] += target[key]


def suite_textures(suite):
    """The files behind the SharedMedia names only the Suite registers: Core alone draws a plain bar for the name."""
    source = (suite / "MSUF_Suite/Core/InstallerYulu.lua").read_text(encoding="utf-8-sig")
    rows = re.findall(r'\["([^"]+)"\] = MEDIA \.\. "([^"]+)"', source)
    if not rows:
        raise ValueError("Check the Suite's SharedMedia list")
    return {name.encode(): MEDIA + path.replace("\\\\", "\\").encode() for name, path in rows}


def fit_unit_details(suite, stem, db):
    """Run the same unit detail fitter with the standalone frame dimensions."""
    layout = "preMidnight" if stem == "PreMidnightForever" else stem[0].lower() + stem[1:]
    # Pass only the fields read by the offline fitter. Keep the original order
    # of exported keys and insert new keys deterministically across Lua VMs.
    fields = {k: db[k] for k in (b"player", b"pet", b"boss", b"target")}
    keys = (b"bossCastbarHeight", b"castbarTargetBarHeight", b"castbarTargetIconSize", b"castbarTargetIconOffsetY",
            b"bossCastSpellNamePosition", b"castbarTargetSpellNamePosition", b"castbarPlayerOffsetY", b"castbarPlayerBarHeight")
    fields[b"general"] = {k: db[b"general"][k] for k in keys if k in db[b"general"]}
    units = db[b"auras3"][b"perUnit"]
    fields[b"auras3"] = {b"perUnit": units}
    payload = base64.b64encode(cbor2.dumps(fields)).decode("ascii")
    script = """
local codec = dofile("tools/tests/encoding_util_emulator.lua").New()
local suite = {}
assert(loadfile(arg[1] .. "/MSUF_Suite/Core/InstallerProfiles.lua"))("MSUF_Suite", suite)
local frames = codec.DeserializeCBOR(codec.DecodeBase64([[DATA]]))
suite.InstallerProfiles.FitUnitDetails(frames, arg[2])
print(codec.EncodeBase64(codec.SerializeCBOR({units=frames.auras3.perUnit, general=frames.general})))
"""
    lua = os.environ.get("MSUF_LUA51") or shutil.which("lua")
    if not lua:
        raise SystemExit("Set MSUF_LUA51 to Lua 5.1 to rebuild standalone presets")
    result = lua_run(lua, script.replace("DATA", payload), str(suite.resolve()), layout)
    fitted = cbor2.loads(base64.b64decode(result))
    for key, value in sorted(fitted[b"general"].items()):
        if value != db[b"general"].get(key):
            db[b"general"][key] = value
    for unit, lane in sorted(fitted[b"units"].items()):
        original = units.setdefault(unit, {})
        for key in (b"layout", b"layoutShared"):
            if key in lane and lane[key] != original.get(key):
                original.setdefault(key, {}).update(sorted(lane[key].items()))
        for key in (b"overrideLayout", b"overrideSharedLayout"):
            if key in lane:
                original[key] = lane[key]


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
    free_arena(full[b"payload"])
    fit_unit_details(suite, stem, full[b"payload"])
    if stem in ("PreMidnight", "PreMidnightForever"):
        # A standalone HUD has no surrounding Suite panels or authored desktop size.
        # Fit eight groups of five on the smaller Modern Raid UI grid.
        db = full[b"payload"]
        for key in (b"gf_raid", b"gf_mythicraid"):
            raid = db[key]
            raid.update({b"anchorToFrame": b"UIParent", b"anchorPoint": b"TOPLEFT", b"point": b"TOPLEFT",
                         b"relativePoint": b"TOPLEFT", b"offsetX": 12, b"offsetY": -218, b"spacing": 2,
                         b"width": 94, b"height": 46, b"growth": b"DOWN", b"groupGrowth": b"RIGHT",
                         b"maxColumns": 8, b"unitsPerColumn": 5, b"preserveRaidGroups": True})
        # These offsets were just calculated in UIParent units. An old display reference would
        # rescale only the unit frames, moving the resources away from the stationary castbar.
        db[b"boss"][b"offsetX"] = -24
        for key in (b"player", b"target", b"boss", b"arena", b"gf_raid", b"gf_mythicraid"):
            db[key].pop(b"screenPositionMode", None)
            db[key].pop(b"screenPositionHeight", None)
        # The exporter's menu size, edit-mode state and Blizzard layout are not part of the frame preset.
        for key in (b"nameplates", b"menu2ColorPicker", b"swingTimers", b"gameplay"):
            db.pop(key, None)
        general = db[b"general"]
        for key in (b"blizzardEditModeSnapshot", b"editModePopupPos", b"msuf2WindowW", b"msuf2WindowH",
                    b"_fontScopeKey", b"castbarPlayerMatchWidth"):
            general.pop(key, None)
        if general[b"UIScale"][b"Enabled"] or general[b"globalUiScalePreset"] != b"auto":
            raise ValueError(f"{field} enables global UI scaling")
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


def factory_source(compact, forever):
    """The recommended preset is also the cold-start source, before Options can load."""
    name = "MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT" if forever else "MSUF_FACTORY_DEFAULT_PROFILE_COMPACT"
    lines = ["-- Modern Raid UI. Generated by tools/generate_setup_frame_presets.py.", "local _, MSUF = ..."]
    indent = "    " if forever else ""
    if forever:
        lines.append("if MSUF.Client.IsForever then")
    lines.append(f"{indent}MSUF.{name} = table.concat({{")
    lines += [f"{indent}    [[{part}]]," for part in textwrap.wrap(compact, 132)]
    lines.append(indent + "})")
    if forever:
        lines.append("end")
    return ("\n".join(lines) + "\n").encode()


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
        data = frames(suite, stem, files)
        if key == "preMidnight":
            defaults = "MidnightSimpleUnitFrames/State/Defaults/MSUF_Defaults_"
            files[defaults + "FactoryData.lua"] = factory_source(data, False)
            files[defaults + "ForeverFactory.lua"] = factory_source(frames(suite, stem + "Forever", files), True)
            lines += [f"local {stem} = MSUF.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT", ""]
        else:
            # The compact profile is already a single base64 string. Emit it
            # directly so opening Options never builds a table of fragments.
            lines += [f"local {stem} = [[{data}]]", ""]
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
                if path.endswith(".lua") and dest.exists() and b"\r\n" in dest.read_bytes():
                    data = data.replace(b"\n", b"\r\n")
                dest.write_bytes(data)
    if stale and not args.write:
        raise SystemExit("Stale standalone presets: " + ", ".join(stale))
    print(f"Standalone presets checked {len(outputs)} files, updated {len(stale)}")


if __name__ == "__main__":
    main()
