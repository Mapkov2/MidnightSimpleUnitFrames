"""Write the 7.0 menu manifest that tools/tests/menu_7_parity_smoke.lua compares the 8.0 menu with.

  python tools/menu_7_parity_fixture.py --tree <exported 7.0 tree> --ref <tag> --sha <commit> --lua <lua5.1> [--out <file>]

<exported 7.0 tree> is a `git archive` of a shipped 7.0 release in a scratch folder, after that tree's own
`tools/menu_schema_coverage.py --write` ran in it: the manifest is a projection of the declarations 7.0's real page
builds made (tools/menu_schema_coverage.json), one row per control and frame scope. What a client's menu reaches is
7.0's own answer: this tool asks that tree's M.SupportsFrameScope and M.SupportsSearchTarget in its menu world.
Nothing is inferred from 8.0, and nothing is written into the 7.0 tree. Two runs give the same bytes.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "tools" / "fixtures" / "menu-7-parity" / "manifest.tsv"
CLIENTS = ("Mainline", "Forever", "Vanilla", "TBC", "Mists")  # bit order of the client mask
UNITS = ("player", "target", "focus", "pet", "targettarget", "focustarget", "pettarget", "boss", "arena")
GROUPS = ("party", "raid", "mythicraid")
# Drawn, never operated: no control of the player's. A preview handle is listed as "menu2.<page>.unit.preview.handle.*" too.
PRESENTATION = {"text", "font", "card", "preview", "statusPreview", "unitPreviewHandle"}
NAMED_GROUP = re.compile(r"\.(?:scope|indicator|section)\.(party|raid|mythicraid)(?:\.|$)")
PROBE = r"""
local root, flavor, keys = arg[1], arg[2], arg[3]
local World = assert(loadfile(root .. "/tools/tests/menu_core_world.lua"))()
local M = World.Open(root, flavor, { open = false }).M
for scope in ("player target focus pet targettarget focustarget pettarget boss arena party raid mythicraid"):gmatch("%S+") do
    if M.SupportsFrameScope(scope) then print("S\t" .. scope) end
end
for line in io.lines(keys) do
    local page, key = line:match("^([^\t]*)\t(.*)$")
    if not M.SupportsSearchTarget(page, key) then print("X\t" .. line) end
end
"""


def read_json(path):
    return json.loads(path.read_bytes().decode("utf-8-sig"))


def scope_of_key(key):
    head = key.split(".", 1)[0]
    if head.startswith("gf_"):
        return head[3:]
    if head in UNITS:
        return head
    unit = re.match(r"auras3\.(?:customContainers\.)?perUnit\.([a-z]+)\d*\.", key)
    return unit.group(1) if unit and unit.group(1) in UNITS else "all frames"


def scopes(page, control, keys, supported):
    """The frame scopes a control serves, each with the keys it writes there.

    A frame's own page is that frame, whatever table its keys live in (a unit's castbar keys are general.*). A group page
    serves the groups whose keys the control writes, or the one group its id names; keys of no group go with each.
    A shared page (Bars, Fonts, Colors) serves each frame the control writes a key of.
    """
    unit = re.match(r"uf_([a-z]+)$", page)
    if unit or page == "gf_priority":
        return {unit.group(1) if unit else "priority": keys}
    if page.startswith("gf_"):
        named = NAMED_GROUP.search(control)
        shared = [key for key in keys if scope_of_key(key) not in GROUPS]
        served = {}
        for scope in GROUPS:
            own = [key for key in keys if scope_of_key(key) == scope]
            if scope in supported and (named.group(1) == scope if named else own or len(shared) == len(keys)):
                served[scope] = own + shared
        return served
    served = {}
    for key in keys:
        served.setdefault(scope_of_key(key), []).append(key)
    return served or {"all frames": []}


def own_page(page, schema_id):
    return schema_id.startswith(("menu2." + page + ".", "menu2." + page.replace("_", ".") + "."))


def declared(row):
    """Every physical key and every key pattern the control declared in any of its observed states."""
    keys, patterns = [], []
    variants = list((row.get("settingDeclarations") or {}).values())
    if row.get("setting") is not None:
        variants.append(row["setting"])
    for setting in variants:
        if isinstance(setting, str):
            setting = {"keys": [setting]}
        for key in setting.get("keys") or []:
            if key not in keys:
                keys.append(key)
        for pattern in setting.get("patterns") or []:
            if pattern not in patterns:
                patterns.append(pattern)
    return keys, patterns


def control_class(row, keys, patterns):
    if keys or patterns:
        return "action" if row.get("classification") == "action" else "setting"
    if row.get("classification") == "action" and str(row.get("ephemeralReason", "")).startswith("Opens the named settings"):
        return "link"
    return {"action": "action", "navigation": "link"}.get(row.get("classification"), "menu")


def control_id(row):
    """The declared id: without the "schema:<page>:" filing prefix and the build-order collision suffix ("~1f2e3d4c")."""
    return re.sub(r"~[0-9a-f]{8}$", "", re.sub(r"^schema:[^:]*:", "", row["controlId"]))


def probe(tree, lua, flavor, pairs, scratch):
    listing = Path(scratch) / (flavor + ".keys")
    listing.write_bytes("".join(page + "\t" + key + "\n" for page, key in pairs).encode())
    script = Path(scratch) / "probe.lua"
    script.write_bytes(PROBE.encode())
    done = subprocess.run([lua, str(script), ".", flavor, str(listing)], cwd=tree, capture_output=True, text=True)
    if done.returncode:
        raise SystemExit(flavor + ": the 7.0 menu world did not answer: " + done.stderr[-2000:])
    supported, refused = set(), set()
    for line in done.stdout.splitlines():
        tag, _, rest = line.partition("\t")
        if tag == "S":
            supported.add(rest)
        elif tag == "X":
            refused.add(tuple(rest.split("\t", 1)))
    return supported, refused


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tree", required=True)
    parser.add_argument("--ref", required=True)
    parser.add_argument("--sha", required=True)
    parser.add_argument("--lua", required=True)
    parser.add_argument("--out", default=str(OUT))
    args = parser.parse_args()
    tree = Path(args.tree).resolve()
    if (tree / ".git").exists():
        raise SystemExit("--tree must be a scratch export (git archive), not a checkout")
    evidence = read_json(tree / "tools" / "menu_schema_coverage.json")
    receipt = read_json(tree / "tools" / "menu_schema_coverage_receipt.json")
    if evidence.get("sourceSha256") != receipt.get("sourceSha256"):
        raise SystemExit("the projection is not the one this tree's committed receipt names; run its menu_schema_coverage.py --write")
    rows = {}
    counts = {}
    with tempfile.TemporaryDirectory(prefix="menu-7-parity-") as scratch:
        for bit, flavor in enumerate(CLIENTS):
            # Release notes are content, not controls.
            controls = [row for row in evidence["clients"][flavor]["controls"] if row.get("kind") not in PRESENTATION
                        and not row["controlId"].startswith("menu2.changelog.release.")]
            # A widget that declares itself without a search record is filed under the page that was open
            # ("schema:<page>:<id>"): it belongs to the page its id names.
            pages = sorted({row["pageKey"] for row in controls}, key=len, reverse=True)
            for row in controls:
                if row["controlId"].startswith("schema:") and not own_page(row["pageKey"], control_id(row)):
                    named = [page for page in pages if own_page(page, control_id(row))]
                    if named:
                        row["pageKey"] = named[0]
            parsed = [(row,) + declared(row) for row in controls]
            pairs = sorted({(row["pageKey"], key) for row, keys, _ in parsed for key in keys})
            supported, refused = probe(tree, args.lua, flavor, pairs, scratch)
            counts[flavor] = 0
            for row, keys, patterns in parsed:
                page, control = row["pageKey"], control_id(row)
                offered = [key for key in keys if (page, key) not in refused]
                if keys and not offered and not patterns:
                    continue  # every key it writes belongs to a frame this client's menu does not have
                keys = offered
                label = row.get("label")
                for scope, own in scopes(page, control, keys, supported).items():
                    if scope in UNITS + GROUPS and scope not in supported:
                        continue
                    identity = (scope, page, control_class(row, keys, patterns), row["kind"], control,
                                "|".join(sorted(own) + sorted(patterns)), row.get("actionKey") or "",
                                label if isinstance(label, str) else "")
                    if any("\t" in field or "\n" in field for field in identity):
                        raise SystemExit("a tab or newline in a manifest field: " + control)
                    rows[identity] = rows.get(identity, 0) | (1 << bit)
                    counts[flavor] += 1
    lines = [
        "# MSUF 7.0 menu manifest: every control a player reaches in the shipped 7.0 menu, per client and frame scope.",
        "# source\t%s\t%s" % (args.ref, args.sha),
        "# projection\t%s\tsourceSha256 %s\tprojectionSha256 %s" % (
            receipt.get("generatorVersion"), receipt.get("sourceSha256"), receipt.get("projectionSha256")),
        "# generated by tools/menu_7_parity_fixture.py; never edit by hand. Client bits: "
        + ", ".join("%s=%d" % (flavor, 1 << bit) for bit, flavor in enumerate(CLIENTS)),
        "# rows\t" + "\t".join("%s %d" % (flavor, counts[flavor]) for flavor in CLIENTS),
        "# clients\tscope\tpage\tclass\tkind\tcontrol\tkeys\taction\tlabel",
    ]
    for identity in sorted(rows):
        lines.append(str(rows[identity]) + "\t" + "\t".join(identity))
    out = Path(args.out)
    os.makedirs(out.parent, exist_ok=True)
    out.write_bytes(("\n".join(lines) + "\n").encode("utf-8"))
    print("%s: %d rows (%s)" % (out, len(rows), ", ".join("%s %d" % (flavor, counts[flavor]) for flavor in CLIENTS)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
