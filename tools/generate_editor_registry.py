"""Project an audited native keymap into the Menu2 editor and its offline contracts."""
import argparse
from collections import defaultdict
import csv
import json
from pathlib import Path
import re
import runpy
from urllib.parse import unquote

from editor_catalog import CASTBAR_PARTS, castbar_part, render_catalog
from menu_schema_coverage import INDEXES, index_data

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = Path("MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_EditorRegistryData.lua")
CATALOG_OUTPUT = OUTPUT.with_name("MSUF_Menu2_EditorCatalog.lua")
PREVIEW_OUTPUT = OUTPUT.with_name("MSUF_Menu2_EditorPreviewData.lua")
UNITS = ("all frames", "player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena")
GROUPS = ("party", "raid", "mythicraid")
TEXTURE = "menu2.opt.bars.global.textures.foreground"
# Section/exception component -> part and preferred native handle. The selection API
# also accepts other handles in the same part, including dynamically selected spell/status icons.
UNIT_PREVIEW = (
    ("text", "", "Name and texts", "name"),
    ("power", "", "Power", "detachedPower"),
    ("classPower", "", "Class resource", "classPower"),
    ("classPower", "detachedPower", "Player power bar", "detachedPower"),
    ("portrait", "", "Portrait", "portrait"),
    ("texture_layer", "", "Texture layer", "texLayer"),
    ("castbar", "", "Castbar", "castbar"),
    ("castbar", "castbarIcon", CASTBAR_PARTS["icon"], "castbarIcon"),
    ("castbar", "castbarText", CASTBAR_PARTS["text"], "castbarText"),
    ("castbar", "castbarTarget", CASTBAR_PARTS["target"], "castbarTarget"),
    ("castbar", "castbarTime", CASTBAR_PARTS["time"], "castbarTime"),
    ("status", "", "Status icons", ""),
    ("pvp_trinket", "", "Status icons", "arenaTrinket"),
    ("boss_target", "", "Borders and highlights", "bossTarget"),
    ("dispel_overlay", "", "Dispel", ""),
    ("dispel_symbol", "", "Dispel", "dispelSymbol"),
    ("auras3", "auraBuffs", "Buffs", "auraBuffs"),
    ("auras3", "auraDebuffs", "Debuffs", "auraDebuffs"),
    ("auras3", "auraCustom1", "Custom container 1", "auraCustom1"),
    ("auras3", "auraCustom2", "Custom container 2", "auraCustom2"),
    ("auras3", "auraCustom3", "Custom container 3", "auraCustom3"),
    ("auras3", "auraCustom4", "Dots on target", "auraCustom4"),
)
GROUP_PREVIEW = (
    ("text", "", "Name", "nameText"),
    ("text", "hpText", "Health", "hpText"),
    ("text", "hpTextLeft", "Health", ""),
    ("text", "hpTextCenter", "Health", ""),
    ("text", "hpTextRight", "Health", ""),
    ("text", "powerText", "Power", "powerText"),
    ("text", "powerTextLeft", "Power", ""),
    ("text", "powerTextCenter", "Power", ""),
    ("text", "powerTextRight", "Power", ""),
    ("power", "", "Power", "powerBar"),
    ("portrait", "", "Portrait", "portrait"),
    ("buffs", "", "Auras", "buff"),
    ("debuffs", "", "Auras", "debuff"),
    ("externals", "", "Auras", "external"),
    ("textcolor", "", "Auras", ""),
    ("sicons", "", "Status icons", ""),
    ("si", "", "Spell indicators", "si"),
    ("dispel", "", "Dispel", ""),
    ("dispelSymbol", "", "Dispel", "dispelSymbol"),
)


def lua(value):
    if isinstance(value, str):
        return '"' + "".join(chr(b) if 32 <= b < 127 and b not in (34, 92) else f"\\{b:03}" for b in value.encode()) + '"'
    if isinstance(value, (tuple, list)):
        return "{" + ",".join(map(lua, value)) + "}"
    return str(value)


def flags(key, group):
    field = key.rsplit(".", 1)[-1].lower().rstrip("$")
    if group == "layer":
        return 'geometry="layer",previewOnly=true,'
    if group != "size":
        return ""
    axis = re.search(r"(?:offset|position|anchor|pos)([xy])$", field)
    if axis:
        return f'geometry="{axis[1]}",previewOnly=true,'
    if not any(word in field for word in ("text", "font", "timer", "stackcount", "spacing")):
        size = re.search(r"(width|height|size)$", field)
        if size:
            return f'geometry="{size[1]}",previewOnly=true,'
    return ""


def legacy_sections():
    identities = defaultdict(set)
    for name in INDEXES:
        _, rows = index_data(ROOT, name, current=False)
        for page, _, _, _, _, _, _, identity, section, *_ in rows:
            kind, _, control = (identity.split("\x1f", 2) + ["", ""])[:3]
            if kind == "id" and control:
                aliases = identities[unquote(control)]
                aliases.add(identity)
                if section:
                    aliases.add(f"{page}:{section}")
    return identities


def group_rows(keymap):
    data = defaultdict(lambda: defaultdict(lambda: defaultdict(lambda: defaultdict(list))))
    seen = set()
    sections = legacy_sections()
    csv.field_size_limit(128 * 1024 * 1024)
    with keymap.open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream, delimiter="\t"):
            key, editor, tab, part, group, control = (
                row[name] for name in ("saved_key", "editor", "editor_tab", "part", "group", "primary_control")
            )
            assert key not in seen and all((key, editor, tab, part, group)), key
            seen.add(key)
            if part == "Castbar" and editor == "Unit frames" and tab != "all frames":
                part = castbar_part(control) or part
            source_only = not control
            companion = editor == "Unit frames" and tab in UNITS[1:] and key == f"{tab}.barTexture"
            if companion:
                assert control == TEXTURE
                # ScopedFields declares these potential targets. The native foreground
                # setter accepts only shared or group scopes, and units draw general.barTexture.
                tab = "all frames"
            bindings = json.loads(row["bindings_json"])
            controls = {entry["controlId"] for entry in bindings}
            legacy = controls | {entry["pageKey"] for entry in bindings}
            for identity in controls:
                legacy.update(sections[identity])
            data[editor][tab][part][group].append((key, control, sorted(legacy), row["clients"], source_only, companion))
    return data


def order_tabs(editor, tabs):
    preferred = UNITS if editor == "Unit frames" else GROUPS if editor == "Party/Raid" else ()
    return [tab for tab in preferred if tab in tabs] + sorted(set(tabs) - set(preferred))


def part_rows(part, groups, bit):
    yield f'    {{{lua(part)},{lua(part)},"", {bit}}},'
    basics = set()
    order = sorted(groups, key=lambda group: (group != "shown", group != "look", group))
    for group in order:
        yield f"    {{{lua(group)},"
        for key, control, legacy, clients, source_only, companion in sorted(groups[group]):
            mode = flags(key, group)
            if source_only or companion:
                mode += "noControl=true,"
            if companion:
                mode += 'companionOf="general.barTexture",'
            if control and not mode and not key.startswith("^") and control not in basics and len(basics) < 8:
                mode += "basics=true,"
                basics.add(control)
            suffix = f"control={lua(control)},legacy={lua(legacy)},clients={lua(clients)},"
            yield f"      {{{lua(key)},{bit},{lua(group)},{mode}{suffix}}},"
        yield "    },"


def render(data):
    yield "-- Generated by tools/generate_editor_registry.py from the audited native keymap."
    yield "local _, MSUF = ..."
    yield "MSUF.MSUF2.EditorRegistry = {"
    for editor, tabs in sorted(data.items()):
        scopes = order_tabs(editor, tabs)
        yield f"  [{lua(editor)}] = {{ scopes = {lua(scopes)}, rows = {{"
        for index, tab in enumerate(scopes):
            yield f"  [{lua(tab)}] = function() return {{"
            parts = tabs[tab]
            for part in sorted(parts, key=lambda name: (name not in ("Whole frame", "Whole group"), name)):
                yield from part_rows(part, parts[part], 2**index)
            yield "  } end,"
        yield "  } },"
    yield "}"


def render_routes(data):
    yield "-- Generated by tools/generate_editor_registry.py from the audited native keymap."
    yield "local _, MSUF = ..."
    yield "MSUF.MSUF2.EditorPreviewRoutes = {"
    for kind, editor, tabs, rules in (("unit", "Unit frames", UNITS, UNIT_PREVIEW),
                                     ("group", "Party/Raid", GROUPS, GROUP_PREVIEW)):
        yield f"  {kind} = {{"
        for tab in tabs:
            routes = []
            for section, component, part, handle in rules:
                if section == "classPower" and tab != "player" or section == "boss_target" and tab != "boss":
                    continue
                if section == "pvp_trinket" and tab != "arena":
                    continue
                if component == "auraCustom4" and tab == "player":
                    part = "Defensive Buffs"
                if part not in data[editor][tab] and section == "auras3":
                    part = "Auras"
                if part in data[editor][tab]:
                    routes.append((section, component, part, handle))
            yield f"  [{lua(tab)}] = {{"
            yield from (f"    {lua(route)}," for route in routes)
            yield "  },"
        yield "  },"
    yield "}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--keymap", type=Path, required=True)
    parser.add_argument("--reference", type=Path, help="Checkout of the native menu used to audit the keymap")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    snapshot = args.keymap.resolve().parent
    workflow = snapshot if (snapshot / "registry/check_keymap.py").is_file() else snapshot.parent
    if args.keymap.resolve() != snapshot / "keymap.tsv":
        parser.error("supply the audited keymap.tsv next to its receipt")
    runpy.run_path(str(workflow / "registry/check_keymap.py"))["check"](snapshot)
    data = group_rows(args.keymap)
    indexes = [(name == INDEXES[0], index_data(ROOT, name, current=False)[1]) for name in INDEXES]
    # Verify the native views before replacing any of the three generated files.
    catalog = list(render_catalog(args.keymap, indexes, flags, order_tabs, lua, args.reference))
    for path, lines in ((OUTPUT, render(data)), (PREVIEW_OUTPUT, render_routes(data)), (CATALOG_OUTPUT, catalog)):
        dst = ROOT / path
        text = "\n".join(lines) + "\n"
        if args.check:
            assert dst.read_text(encoding="utf-8") == text, f"stale {path}"
        else:
            dst.write_text(text, encoding="utf-8", newline="\r\n")
        print(f"PASS {path}")


if __name__ == "__main__":
    main()
