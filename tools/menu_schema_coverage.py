"""Generate live Menu2 schema coverage (run inside the shared Lua slot).

  python tools/menu_schema_coverage.py --write --lua <lua51>
  python tools/menu_schema_coverage.py --check

Generation builds the clients concurrently with a tool-only capture hook. Search
and coverage use the same actual page builds and finite workspace states.
Capture includes widgetless controls and declarations omitted from search. It
does not execute setters or prove in-game rendering.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
import csv
import hashlib
from functools import lru_cache
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import unquote
sys.path.insert(0, str(Path(__file__).resolve().parent))
from search_static_format import decode_context_rows

ROOT = Path(__file__).resolve().parents[1]
GENERATOR_VERSION = "menu-schema-coverage/4"
PROJECTION = "tools/menu_schema_coverage.json"
RECEIPT = "tools/menu_schema_coverage_receipt.json"
MENU = "MidnightSimpleUnitFrames_Options/Shell/Menu2/"
INDEXES = ("Search/MSUF_Menu2_Search_StaticIndex_Data_Classic.lua",
           "Search/MSUF_Menu2_Search_StaticIndex_Data.lua")
INDEX_PROJECT = ".github/scripts/search_static_index_project.lua"
SETTING_KINDS = {"toggle", "checkbox", "slider", "dropdown", "segment", "color", "textinput", "editbox", "input"}


def read(path):
    return path.read_bytes().decode("utf-8-sig").replace("\r\n", "\n").replace("\r", "\n")


def menu_hash(root, classic):
    digest = hashlib.sha256()
    excluded = set(INDEXES if classic else INDEXES[1:])
    menu = root / MENU
    for path in sorted(menu.rglob("*"), key=lambda item: item.relative_to(menu).as_posix()):
        if path.suffix.lower() in {".lua", ".xml"}:
            rel = path.relative_to(menu).as_posix()
            if rel not in excluded:
                digest.update(rel.encode() + b"\0" + read(path).encode() + b"\0")
    return digest.hexdigest().upper()


def lua_references(text):
    # Find the literal suffix first instead of retrying an unbounded identifier
    # expression at every byte of large generated spell catalogs.
    names = []
    alphabet = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-"
    for match in re.finditer(r"\.lua\b", text):
        start = match.start()
        while start and text[start - 1] in alphabet:
            start -= 1
        first = re.compile(r"\b[A-Za-z0-9_]").search(text, start, match.start())
        if first:
            names.append(text[first.start():match.end()])
    return names


def source_hash(root, include_indexes=True):
    paths = set()
    for directory in ("MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options", ".github"):
        paths.update(p for p in (root / directory).rglob("*") if p.suffix.lower() in {".lua", ".xml", ".toc"})
    paths.update(root / name for name in (
        "tools/menu_schema_coverage.py", "tools/menu_schema_project.lua", "tools/menu_schema_harness.lua",
        "tools/menu_schema_capture.lua", "tools/search_catalog_harness.lua", "tools/search_static_format.py",
        "tools/fixtures/menu-7-parity/manifest.tsv", "tools/fixtures/menu-7-parity/exceptions.tsv",
        "tools/classic-client-matrix.tsv", "tools/load-graph.lock"))
    # Follow the generation harness' actual Lua helper references. Deleting an
    # unrelated frozen smoke cannot stale a declaration projection.
    helpers = {}
    for path in (root / 'tools').rglob('*.lua'):
        helpers.setdefault(path.name, []).append(path)
    pending = list(paths)
    contents = {}
    while pending:
        path = pending.pop()
        if path in contents:
            continue
        text = read(path)
        contents[path] = text
        names = lua_references(text)
        names += [name + '.lua' for name in re.findall(r'require\(["\']([\w_]+)["\']\)', text)]
        for name in names:
            for helper in helpers.get(name, ()):
                if helper not in paths:
                    paths.add(helper)
                    pending.append(helper)
    digest = hashlib.sha256()
    for path in sorted(paths, key=lambda item: item.relative_to(root).as_posix()):
        if not include_indexes and path.as_posix().endswith(tuple(INDEXES)):
            continue
        digest.update(path.relative_to(root).as_posix().encode() + b"\0" + contents[path].encode() + b"\0")
    return digest.hexdigest().upper()


def index_data(root, name, current=True):
    text = read(root / MENU / name)
    blob = re.search(r"StaticIndexBlob = \[==\[\n(.*?)\]==\]", text, re.S)
    count = re.search(r"StaticIndexRecordCount = (\d+)", text)
    stamp = re.search(r'StaticIndexSourceSha256 = "([A-F0-9]{64})"', text)
    if not blob or not count or not stamp:
        raise ValueError("malformed search inventory: " + name)
    rows = [line.split("\t") for line in blob[1].splitlines()]
    if len(rows) != int(count[1]) or any(len(row) != 12 for row in rows):
        raise ValueError("incomplete search inventory: " + name)
    if current and stamp[1] != menu_hash(root, name == INDEXES[0]):
        raise ValueError("stale search inventory: " + name)
    masks = re.search(r'StaticIndexClientMasks = "([a-z{|}~]+)"', text)
    if current and (not masks or len(masks[1]) != len(rows)):
        raise ValueError("incomplete search client membership: " + name)
    rows = decode_context_rows(text, rows)
    return {"clientMasksSha256": hashlib.sha256((masks[1] if masks else "").encode()).hexdigest(), "sourceSha256": stamp[1], "blobSha256": hashlib.sha256(blob[1].encode()).hexdigest(),
            "rowCount": len(rows), "identities": sorted(row[7] for row in rows)}, rows


@lru_cache(maxsize=32768)
def physical_path(value):
    normalized = value.replace("%.", ".").replace("%_", "_").lstrip("^")
    return not re.match(r"(?:barScope|fontScope|menu|uf_[a-z]+)\.|profiles\.specAutoSwitch|auras3\.(?:player|target|focus|pet|boss|arena)(?:\.|[0-9])", normalized)


def valid_setting(value):
    if isinstance(value, str):
        return bool(value.strip()) and not any(char in value for char in "{}") and physical_path(value)
    if not isinstance(value, dict):
        return False
    keys, patterns = value.get("keys") or [], value.get("patterns") or []
    if not isinstance(keys, list) or not isinstance(patterns, list) or not (keys or patterns):
        return False
    return (all(isinstance(key, str) and key.strip() and "{" not in key and physical_path(key) for key in keys)
            and all(isinstance(pattern, str) and pattern.startswith("^") and pattern.endswith("$") and physical_path(pattern) for pattern in patterns))


def profile_control(row):
    return bool(row.get("setting")) or row.get("classification") == "setting" and not row.get("ephemeralReason")


def declared(row):
    schema_id = row.get("schemaId")
    identity = row.get("controlId", "")
    return (schema_id and (schema_id == identity or identity == "schema:" + row.get("pageKey", "") + ":" + schema_id)
            and row.get("scope") and row.get("applyDomain")
            and ({"editbox": "textinput", "input": "textinput", "checkbox": "toggle"}.get(row.get("kind"), row.get("kind"))
                 == row.get("schemaKind")))


def audit(evidence, root):
    physical_path.cache_clear()
    issues, total, proven = [], 0, 0
    if evidence.get("version") != 2 or evidence.get("sourceSha256") != source_hash(root):
        issues.append("missing/stale live schema projection")
    clients = evidence.get("clients", {})
    required = {row["Suffix"] for row in csv.DictReader(read(root / "tools/classic-client-matrix.tsv").splitlines(), delimiter="\t")}
    required.add("Forever")
    if set(clients) != required:
        issues.append("client projection inventory differs")
    for flavor, client in clients.items():
        rows = client.get("controls", [])
        initial = client.get('initialControlIds', [])
        if not initial or len(set(initial)) != len(initial) or not set(initial) <= {row['controlId'] for row in rows}:
            issues.append('incomplete initial declaration inventory: ' + flavor)
        initial_rows = client.get('initialControls', [])
        if len(initial_rows) != len(initial) or {row['controlId'] for row in initial_rows} != set(initial):
            issues.append('missing actual-core declaration evidence: ' + flavor)
        if not rows or len({row["controlId"] for row in rows}) != len(rows) or client.get("allDeclarationsCaptured") is not True:
            issues.append("incomplete declaration inventory: " + flavor)
        for index, row in enumerate(rows + initial_rows):
            counted = index < len(rows)
            for problem in row.get("observationIssues", {}):
                issues.append(flavor + ":" + row["controlId"] + ":" + problem)
            if profile_control(row):
                total += counted
                variants = row.get("settingDeclarations", {})
                if declared(row) and valid_setting(row.get("setting")) and variants and all(valid_setting(v) for v in variants.values()):
                    proven += counted
                else:
                    issues.append("unproven profile control: " + flavor + ":" + row["controlId"])
            elif (row.get("kind") in SETTING_KINDS or row.get("classification") == "action"
                  or row.get("controlId", "").startswith("schema:") and row.get("kind") == "button"):
                if not declared(row) or not row.get("ephemeralReason"):
                    issues.append("unexplained non-profile control: " + flavor + ":" + row["controlId"])
    indexes = evidence.get("indexes", {})
    for name in INDEXES:
        current, search_rows = index_data(root, name)
        if indexes.get(name) != current:
            issues.append("search crosswalk differs: " + name)
        family = {row["Suffix"] for row in csv.DictReader(read(root / "tools/classic-client-matrix.tsv").splitlines(), delimiter="\t")
                  if (row["IsClassic"] == "true") == (name == INDEXES[0])}
        if name == INDEXES[1]:
            family.add("Forever")
        built = {row["controlId"] for flavor, client in clients.items() if flavor in family for row in client.get("controls", [])}
        for flavor in family:
            editor_ids = clients.get(flavor, {}).get("editorControlIds", [])
            if not editor_ids or len(set(editor_ids)) != len(editor_ids):
                issues.append("incomplete native editor declaration inventory: " + flavor)
            built.update(editor_ids)
        for row in search_rows:
            if row[2] not in SETTING_KINDS:
                continue
            parts = row[7].split("\x1f")
            if len(parts) != 3 or parts[0] != "id" or unquote(parts[2]) not in built:
                issues.append("indexed setting absent from live declarations: " + name + ":" + row[7])
    return proven, total, issues


def portable_projection(evidence, root):
    """Debug setter locations may name this checkout; never bind its directory."""
    prefix = str(root.resolve())
    variants = {prefix, prefix.replace("\\", "/"), prefix.replace("/", "\\")}
    pattern = re.compile("|".join(re.escape(value + separator) for value in variants for separator in ("/", "\\")), re.I)
    def portable(value):
        if isinstance(value, str):
            return pattern.sub(lambda match: "{repo}/", value)
        if isinstance(value, list):
            return [portable(item) for item in value]
        if isinstance(value, dict):
            return {key: portable(item) for key, item in value.items()}
        return value
    return portable(evidence)


def projection_hash(evidence, root):
    data = portable_projection(evidence, root)
    return hashlib.sha256(json.dumps(data, sort_keys=True, separators=(",", ":")).encode()).hexdigest()


def make_receipt(evidence, root):
    """Only an independently audited complete projection may issue a receipt."""
    proven, total, issues = audit(evidence, root)
    if issues:
        raise ValueError("cannot receipt invalid schema projection: " + "; ".join(issues[:8]))
    return receipt_from_audit(evidence, root)


def receipt_from_audit(evidence, root):
    """Summarize the same in-memory declaration graph that just passed audit."""
    clients = {}
    for flavor, client in evidence["clients"].items():
        count = sum(profile_control(row) for row in client["controls"])
        clients[flavor] = {"proven": count, "profileControls": count,
                           "declarations": len(client["controls"]), "initialDeclarations": len(client["initialControlIds"])}
    return {"version": 1, "projectionVersion": 2, "generatorVersion": GENERATOR_VERSION,
            "sourceSha256": evidence["sourceSha256"], "issueCount": 0,
            "projectionSha256": projection_hash(evidence, root),
            "clients": clients, "totals": {key: sum(row[key] for row in clients.values()) for key in next(iter(clients.values()))}}


def audit_receipt(receipt, root):
    """Read-only fresh-checkout check; full declarations remain a release check."""
    issues = []
    if not isinstance(receipt, dict):
        return 0, 0, ["invalid schema coverage receipt"]
    if (receipt.get("version") != 1 or receipt.get("projectionVersion") != 2
            or receipt.get("generatorVersion") != GENERATOR_VERSION or receipt.get("issueCount") != 0
            or receipt.get("sourceSha256") != source_hash(root)
            or not re.fullmatch("[a-f0-9]{64}", str(receipt.get("projectionSha256", "")))):
        issues.append("missing/stale schema coverage receipt; regenerate the full projection and receipt")
    clients = receipt.get("clients", {})
    required = {row["Suffix"] for row in csv.DictReader(read(root / "tools/classic-client-matrix.tsv").splitlines(), delimiter="\t")}
    required.add("Forever")
    if not isinstance(clients, dict) or set(clients) != required:
        issues.append("receipt client inventory differs")
    sums = {key: 0 for key in ("proven", "profileControls", "declarations", "initialDeclarations")}
    for flavor, row in clients.items() if isinstance(clients, dict) else ():
        if (not isinstance(row, dict) or set(row) != set(sums)
                or any(type(row.get(key)) is not int or row[key] <= 0 for key in sums)):
            issues.append("invalid receipt counts: " + flavor)
            continue
        if row["proven"] != row["profileControls"] or row["profileControls"] > row["declarations"] or row["initialDeclarations"] > row["declarations"]:
            issues.append("unproven/inconsistent receipt counts: " + flavor)
        for key in sums:
            sums[key] += row[key]
    if receipt.get("totals") != sums or not sums["profileControls"]:
        issues.append("receipt totals differ")
    return sums["proven"], sums["profileControls"], issues


def load_stream(path):
    """Fold page observations in order, preserving the former exact row union."""
    rows = {}
    with path.open(encoding="utf-8") as handle:
        for line in handle:
            row = json.loads(line)
            previous = rows.setdefault(row["controlId"], {})
            if row.pop("_schemaAssigned", False):
                for key in ("schemaId", "schemaKind", "scope", "applyDomain", "schemaSettingPath", "ephemeralReason"):
                    previous.pop(key, None)
            for key, value in row.items():
                if key in {"observationIssues", "resolvedPaths", "settingDeclarations", "presentationVariants"}:
                    previous.setdefault(key, {}).update(value)
                elif key in {"label", "kind"} and "presentationVariants" in row:
                    # A later page can establish a new representative for a shared visual ID.
                    # Keep its label, kind and scope from the same observed declaration.
                    previous[key] = value
                elif key in {"controlId", "pageKey", "kind", "label", "classification", "settingKey", "controlPath", "actionKey"}:
                    previous.setdefault(key, value)
                else:
                    previous[key] = value
    return rows


def lost_search_identities(previous, current, migrated=()):
    current = set(current)
    lost = []
    for identity in sorted(set(previous) - current):
        # The Health loss dropdown contains both former fill choices on each page.
        replacement = re.sub(
            r"^(id\x1fuf_[a-z]+\x1fmenu2%2Euf_[a-z]+%2Eunit%2Ebasics)%2E(?:smooth_fill|chunked_fill)$",
            r"\1%2Ehealth_loss_style",
            identity,
        )
        replacement = re.sub(
            r"^(id\x1fgf_layout\x1fmenu2%2Egf_layout%2Egroup%2Efield)%2E(?:smoothfill|chunkedfill)$",
            r"\1%2Ehealthlossstyle",
            replacement,
        )
        if replacement not in current and identity not in migrated:
            lost.append(identity)
    return lost


def build_projection(root, lua, refresh_indexes=False):
    before = source_hash(root, include_indexes=False)
    matrix = list(csv.DictReader(read(root / "tools/classic-client-matrix.tsv").splitlines(), delimiter="\t"))
    families = {classic: [row["Suffix"] for row in matrix if (row["IsClassic"] == "true") == classic]
                for classic in (True, False)}
    families[False].append("Forever")
    baseline = {name: index_data(root, name, current=not refresh_indexes)[0] for name in INDEXES}
    evidence = {"version": 2, "clients": {}, "indexes": {}}
    with tempfile.TemporaryDirectory(prefix="menu-schema-") as directory:
        def index_environment(classic):
            env = dict(os.environ, LUA_INIT="@tools/menu_schema_harness.lua", MSUF_SCHEMA_CAPTURE_DIR=directory,
                       MSUF_SEARCH_SOURCE_SHA256=menu_hash(root, classic))
            env.pop("MSUF_SCHEMA_CATALOG_SOURCE", None)
            return env

        def build_index_rows(flavor, env):
            command = [lua, INDEX_PROJECT, "--flavor", flavor, "--rows-only"]
            print(" ".join(command), flush=True)
            with (Path(directory) / (flavor + ".rows")).open("wb") as rows:
                subprocess.run(command, cwd=root, env=env, stdout=rows, check=True)

        def finish_index(classic, name, env):
            command = [lua, INDEX_PROJECT, "--flavor", families[classic][0], "--merge-rows", directory]
            if not refresh_indexes:
                command.append("--check")
            print(" ".join(command), flush=True)
            subprocess.run(command, cwd=root, env=env, check=True)
            current, _ = index_data(root, name)
            # Only the frozen 7.0 controls whose feature, removal or replacement the current
            # 8.0 menu walk proved may retire. An offered control must still have a search row.
            migration = {}
            for flavor in families[classic]:
                for line in (Path(directory) / (flavor + "-migration.tsv")).read_text(encoding="utf-8").splitlines():
                    page, control, result = line.split("\t")
                    identity = "id\x1f" + page + "\x1f" + control.replace("%", "%25").replace(".", "%2E")
                    migration.setdefault(identity, set()).add(result)
            retired = {identity for identity, states in migration.items()
                       if states <= {"layout", "approved", "pending", "replaced", "replacement", "hidden"}}
            lost = lost_search_identities(baseline[name]["identities"], current["identities"], retired)
            print("%s: %d -> %d rows; %d lost" % (name, baseline[name]["rowCount"], current["rowCount"], len(lost)), flush=True)
            if lost:
                raise ValueError("search rows lost: " + repr(lost))
            return name, current

        # Each child has disjoint row and capture files. In read-only mode all
        # clients can build together. During refresh, Mainline must see the new
        # Classic index in its input graph and in its source digest.
        groups = ((True,), (False,)) if refresh_indexes else ((True, False),)
        index_names = dict(zip((True, False), INDEXES))
        with ThreadPoolExecutor(max_workers=5) as workers:
            for group in groups:
                environments = {classic: index_environment(classic) for classic in group}
                futures = [workers.submit(build_index_rows, flavor, environments[classic])
                           for classic in group for flavor in families[classic]]
                for future in futures:
                    future.result()
                for classic in group:
                    name, current = finish_index(classic, index_names[classic], environments[classic])
                    evidence["indexes"][name] = current

        def initial_projection(flavor):
            initial_env = dict(os.environ)
            initial_env.pop('LUA_INIT', None)
            initial_env['MSUF_SCHEMA_INITIAL_CAPTURE_DIR'] = directory
            initial = subprocess.run([lua, 'tools/menu_schema_project.lua', '--release-menu', '.', flavor],
                                     cwd=root, env=initial_env, capture_output=True, text=True)
            if initial.returncode:
                raise ValueError(flavor + ': initial schema projection failed: ' + initial.stderr)
            return flavor

        # Index children have all joined before these five independent worlds.
        flavors = [row["Suffix"] for row in matrix] + ["Forever"]
        with ThreadPoolExecutor(max_workers=5) as workers:
            completed = list(workers.map(initial_projection, flavors))
        for flavor in completed:
            controls = list(load_stream(Path(directory) / (flavor + ".ndjson")).values())
            initial_controls = load_stream(Path(directory) / (flavor + "-initial.ndjson"))
            known = {row['controlId'] for row in controls}
            controls.extend(row for key, row in initial_controls.items() if key not in known)
            controls.sort(key=lambda row: row["controlId"])
            editor_ids = (Path(directory) / (flavor + "-editor.ids")).read_text(encoding="utf-8").splitlines()
            evidence["clients"][flavor] = {"allDeclarationsCaptured": True, "controls": controls, "editorControlIds": editor_ids}
            # Keep the all-workspace inventory and the default-page inventory
            # distinct. release_menu builds the latter in the real core world.
            evidence["clients"][flavor]["initialControlIds"] = sorted(initial_controls)
            evidence["clients"][flavor]["initialControls"] = [initial_controls[key] for key in sorted(initial_controls)]
            print(flavor + ": " + str(len(controls)) + " live declarations", flush=True)
    if before != source_hash(root, include_indexes=False):
        raise ValueError("sources changed during page builds; regenerate the projection")
    evidence["sourceSha256"] = source_hash(root)
    return evidence


def write_json(path, value, **options):
    path.write_bytes((json.dumps(value, indent=2, **options) + "\n").replace("\n", "\r\n").encode())


@contextmanager
def publication_lock(root):
    # The OS releases this advisory lock if the writer dies. Keep its file
    # outside the checkout so deleting it cannot split two active writers.
    checkout = os.path.normcase(str(root.resolve())).encode()
    lock = Path(tempfile.gettempdir()) / ("msuf-schema-" + hashlib.sha256(checkout).hexdigest() + ".lock")
    with lock.open("a+b") as handle:
        if os.name == "nt":
            import msvcrt
            handle.seek(0)
            msvcrt.locking(handle.fileno(), msvcrt.LK_NBLCK, 1)
        else:
            import fcntl
            fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def publish_refresh(root, stage):
    # The indexes, projection and receipt have passed the same audit. Replace
    # from the destination volume and restore every prior file if a write fails.
    paths = [Path(MENU) / name for name in INDEXES] + [Path(PROJECTION), Path(RECEIPT)]
    with tempfile.TemporaryDirectory(prefix=".index-refresh-", dir=root) as directory:
        changes = []
        for i, relative in enumerate(paths):
            target = root / relative
            prior = Path(directory) / f"{i}.prior" if target.exists() else None
            candidate = Path(directory) / f"{i}.candidate"
            if prior is not None:
                shutil.copyfile(target, prior)
            shutil.copyfile(stage / relative, candidate)
            changes.append((target, prior, candidate))
        installed = []
        try:
            for target, prior, candidate in changes:
                candidate.replace(target)
                installed.append((prior, target))
        except BaseException:
            for prior, target in reversed(installed):
                if prior is None:
                    target.unlink()
                else:
                    prior.replace(target)
            raise


def generate(root, lua, refresh_indexes=False):
    if not refresh_indexes:
        return build_projection(root, lua)
    # Mainline's projection reads the newly generated Classic data. Give both
    # families and the final full audit the same isolated copy of the checkout.
    lua = shutil.which(lua) or lua
    if os.path.isfile(lua):
        lua = os.path.abspath(lua)
    original = source_hash(root)
    with tempfile.TemporaryDirectory(prefix="menu-index-refresh-") as directory:
        stage = Path(directory)
        for name in (".github", "tools", "MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Options",
                     "MidnightSimpleUnitFrames_Locales"):
            shutil.copytree(root / name, stage / name,
                            ignore=shutil.ignore_patterns("__pycache__", "menu_schema_coverage.json"))
        if source_hash(stage) != original:
            raise ValueError("sources changed while staging the search refresh")
        # Store the same path-independent locations that the receipt hashes.
        # The temporary directory no longer exists when the checkout verifies it.
        evidence = portable_projection(build_projection(stage, lua, refresh_indexes=True), stage)
        _, _, issues = audit(evidence, stage)
        if issues:
            raise ValueError("cannot publish invalid search projection: " + "; ".join(issues[:8]))
        receipt = receipt_from_audit(evidence, stage)
        write_json(stage / PROJECTION, evidence, ensure_ascii=False)
        write_json(stage / RECEIPT, receipt, sort_keys=True)
        with publication_lock(root):
            if source_hash(root) != original:
                raise ValueError("sources changed before publishing the search refresh")
            publish_refresh(root, stage)
    return evidence


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--lua", default="lua")
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--refresh-indexes", action="store_true", help="with --write only: regenerate both shipped indexes and capture schema in the same page builds")
    parser.add_argument("--check", action="store_true")
    parser.add_argument("--ensure", action="store_true", help="verify current projection, regenerate when missing or stale")
    parser.add_argument("--write-receipt", action="store_true", help="commit-sized evidence from a current, fully audited projection")
    parser.add_argument("--check-receipt", action="store_true", help="verify compact evidence read-only, without the projection")
    args = parser.parse_args()
    if args.refresh_indexes and (not args.write or args.check or args.ensure or args.check_receipt or args.write_receipt):
        parser.error("--refresh-indexes requires --write alone; checks never rewrite shipped indexes")
    if args.check_receipt:
        path = ROOT / RECEIPT
        receipt = json.loads(read(path)) if path.exists() else {}
        proven, total, issues = audit_receipt(receipt, ROOT)
        for issue in issues:
            print(issue)
        print("schema receipt: %d/%d proven; %d issues" % (proven, total, len(issues)))
        return bool(issues)
    path = ROOT / PROJECTION
    evidence = json.loads(read(path)) if path.exists() and not args.write else {}
    regenerate = args.write
    checked = None
    if args.ensure:
        try:
            checked = audit(evidence, ROOT)
            regenerate = bool(checked[2])
        except (ValueError, KeyError, OSError):
            regenerate = True
    if regenerate:
        evidence = generate(ROOT, args.lua, refresh_indexes=args.refresh_indexes)
        checked = None
    proven, total, issues = checked if checked is not None else audit(evidence, ROOT)
    if regenerate:
        if not args.refresh_indexes:
            with publication_lock(ROOT):
                write_json(path, evidence, ensure_ascii=False)
        counts = {flavor: len(client["initialControlIds"]) for flavor, client in evidence["clients"].items()}
        print("initial declaration counts: " + json.dumps(counts, sort_keys=True))
    if not issues and args.ensure:
        committed = ROOT / RECEIPT
        receipt = json.loads(read(committed)) if committed.exists() else {}
        if receipt != receipt_from_audit(evidence, ROOT):
            issues.append("committed coverage receipt differs from the full projection")
    if not issues and not args.refresh_indexes and (args.write or args.write_receipt):
        receipt = receipt_from_audit(evidence, ROOT)
        with publication_lock(ROOT):
            write_json(ROOT / RECEIPT, receipt, sort_keys=True)
    for issue in issues:
        print(issue)
    print("menu schema: %d/%d proven; %d issues" % (proven, total, len(issues)))
    print('projection sourceSha256: ' + str(evidence.get('sourceSha256', 'missing')))
    return 1 if issues else 0


if __name__ == "__main__":
    raise SystemExit(main())
