"""Actual-core evidence must remain checked when IDs also exist headlessly."""
import copy
import importlib.util
from pathlib import Path

root = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('coverage', root / 'tools/menu_schema_coverage.py')
coverage = importlib.util.module_from_spec(spec)
spec.loader.exec_module(coverage)
coverage.source_hash = lambda root: 'source'
index = {'sourceSha256': 'index', 'blobSha256': 'blob', 'rowCount': 0, 'identities': []}
coverage.index_data = lambda root, name: (index, [])
control = {'controlId': 'width', 'schemaId': 'width', 'pageKey': 'uf_player', 'scope': 'player',
           'applyDomain': 'layout', 'kind': 'slider', 'schemaKind': 'slider', 'classification': 'setting',
           'setting': 'player.width', 'settingDeclarations': {'default': 'player.width'}}
client = {'allDeclarationsCaptured': True, 'controls': [control], 'initialControlIds': ['width'],
          'initialControls': [copy.deepcopy(control)], 'editorControlIds': ['width']}
evidence = {'version': 2, 'sourceSha256': 'source',
            'clients': {flavor: copy.deepcopy(client) for flavor in ('Mainline', 'Vanilla', 'TBC', 'Mists', 'Forever')},
            'indexes': {name: index for name in coverage.INDEXES}}
assert coverage.audit(evidence, root)[2] == [], 'valid shared-ID declaration failed'
no_editor = copy.deepcopy(evidence)
no_editor['clients']['Forever']['editorControlIds'] = []
assert coverage.audit(no_editor, root)[2], 'missing native editor evidence passed'
evidence['clients']['Mainline']['initialControls'][0]['observationIssues'] = {'missing schema in a live build': True}
issues = coverage.audit(evidence, root)[2]
assert any('missing schema in a live build' in issue for issue in issues), 'headless row hid an actual-core defect'
print('schema coverage: actual-core shared-ID defect rejected; valid declaration accepted')

# Disk page boundaries must reproduce the in-memory accumulator exactly.
import json
import tempfile
import sys
with tempfile.TemporaryDirectory(prefix='schema-fold-') as directory:
    path = Path(directory) / 'rows.ndjson'
    first = {'controlId': 'width', 'label': 'original', 'scope': 'first', '_schemaAssigned': True,
             'ephemeralReason': 'old', 'schemaSettingPath': 'old',
             'resolvedPaths': {'player.width': True}, 'observationIssues': {'first': True},
             'settingDeclarations': {'one': 'player.width'}}
    second = {'controlId': 'width', 'label': 'later', 'scope': 'second', '_schemaAssigned': True,
              'resolvedPaths': {'target.width': True}, 'observationIssues': {'second': True},
              'settingDeclarations': {'two': 'target.width'}}
    path.write_text(json.dumps(first) + '\n' + json.dumps(second) + '\n', encoding='utf-8')
    row = coverage.load_stream(path)['width']
    assert row['label'] == 'original' and row['scope'] == 'second'
    assert not any(key in row for key in ('ephemeralReason', 'schemaSettingPath', '_schemaAssigned')), 'stream failed to clear absent fields'
    for key in ('resolvedPaths', 'observationIssues', 'settingDeclarations'):
        assert row[key] == dict(first[key], **second[key]), key + ': stream lost union evidence'
    # Shared presentation IDs retain all observed variants and their chosen
    # representative across disk flushes, even when its label first appears late.
    drag = {'controlId': 'schema:gf_layout:dragrow.label', 'kind': 'font',
            'schemaKind': 'font', '_schemaAssigned': True}
    tank = {'kind': 'font', 'label': 'Tank', 'scope': 'party'}
    dps = {'kind': 'font', 'label': 'DPS', 'scope': 'raid'}
    variants = {json.dumps(v, sort_keys=True, separators=(',', ':')): v for v in (tank, dps)}
    latest = dict(drag, **dps, presentationVariants=variants)
    for first_variant in (tank, dps):
        path.write_text(json.dumps(dict(drag, **first_variant)) + '\n' + json.dumps(latest), encoding='utf-8')
        visual = coverage.load_stream(path)[drag['controlId']]
        assert (visual['kind'], visual['label'], visual['scope']) == ('font', 'DPS', 'raid')
        assert visual['presentationVariants'] == variants, 'stream lost a shared visual declaration'
    sys.path.insert(0, str(root / 'tools'))
    import scorecard
    original = scorecard.ratchet.strip_source
    scan = scorecard.ratchet.SCAN
    calls = []
    class CountingScan:
        def finditer(self, text):
            calls.append(text)
            return scan.finditer(text)
    scorecard.ratchet.SCAN = CountingScan()
    try:
        with scorecard.run_cache():
            path.write_text('local value = 1\n', encoding='utf-8')
            a = scorecard.keep.read(path)
            scorecard.ratchet.strip_source(a)
            scorecard.ratchet.strip_source(scorecard.keep.read(path))
            scorecard.ledger.strip_and_mask(a)
            assert len(calls) == 1, 'unchanged source was rescanned'
            path.write_text('local value = 2\n', encoding='utf-8')
            b = scorecard.keep.read(path)
            scorecard.ratchet.strip_source(b)
            assert a != b and len(calls) == 2, 'cache reused changed source'
        assert scorecard.ratchet.strip_source is original, 'cache patches leaked outside run'
        path.write_bytes(b'\xff')
        with scorecard.run_cache():
            for read in (scorecard.keep.read, scorecard.schema_coverage.read):
                try:
                    read(path)
                except UnicodeDecodeError:
                    pass
                else:
                    raise AssertionError('strict source reader accepted malformed UTF-8')
            assert scorecard.ledger.read_text(path) == '\ufffd', 'ledger replacement semantics changed'
    finally:
        scorecard.ratchet.SCAN = scan
    for text in ("-- comment\nlocal x = 'function'", '--[[long\ncomment]]\nreturn [=[text\nbody]=]',
                 '--[[unterminated\nlocal y = 2', 'local text = "escaped\\\"value"'):
        expected_source = scorecard.ratchet.strip_source(text)
        expected_exports = scorecard.ledger.strip_and_mask(text)
        with scorecard.run_cache():
            assert scorecard.ratchet.strip_source(text) == expected_source
            assert scorecard.ledger.strip_and_mask(text) == expected_exports
print('schema coverage: page fold is exact; source cache reuses facts and invalidates by content')

import re
for text in ('a.lua foo-bar.lua path/file.test.lua', '?foo.bar.lua ?foo.lua', '.hidden.lua --dash.lua',
             'x.lua_suffix require("helper") .lua .a.lua'):
    expected = re.findall(r'\b[A-Za-z0-9_][A-Za-z0-9_.-]*\.lua\b', text)
    assert coverage.lua_references(text) == expected, 'helper dependency scanner changed token boundaries'

# Reviewed preview counts cannot survive omitted files, source drift or nonzero residue.
proof_path = root / "tools/preview_render_census.json"
proof = json.loads(proof_path.read_text(encoding="utf-8-sig"))
assert scorecard.preview_render_census(root)["remaining_code"] == 0
with tempfile.TemporaryDirectory(prefix="preview-census-") as directory:
    fixture = Path(directory)
    (fixture / "tools").mkdir()
    for row in proof["files"]:
        path = fixture / coverage.MENU / row["file"]
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes((root / coverage.MENU / row["file"]).read_bytes())
        for support in row.get("support_sources", []):
            path = fixture / coverage.MENU / support["file"]
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes((root / coverage.MENU / support["file"]).read_bytes())
    census = fixture / "tools/preview_render_census.json"
    def WriteProof(value):
        census.write_text(json.dumps(value), encoding="utf-8")
    WriteProof(proof)
    assert scorecard.preview_render_census(fixture)["before_code"] == proof["before_code"]
    def Reject():
        try:
            scorecard.preview_render_census(fixture)
        except ValueError:
            return
        raise AssertionError("preview scorecard accepted stale/incomplete evidence")
    changed = fixture / coverage.MENU / proof["files"][0]["file"]
    original_bytes = changed.read_bytes()
    changed.write_bytes(original_bytes + b"\nlocal unrelated = true\n")
    Reject()
    changed.write_bytes(original_bytes)
    for mutate in (lambda value: value["files"].pop(),
                   lambda value: value["files"][0].update(remaining_code=1),
                   lambda value: value.update(before_physical=0)):
        invalid = copy.deepcopy(proof)
        mutate(invalid)
        WriteProof(invalid)
        Reject()
print("preview census: current review accepted; source drift, omitted scope, residue and invalid totals rejected")

# Each generation phase must join every child, fail closed and retain per-client
# capture isolation. Barriers also reject accidental serial scheduling.
from threading import Barrier, Lock
from unittest.mock import patch
from types import SimpleNamespace
import subprocess
spec.loader.exec_module(coverage)
with tempfile.TemporaryDirectory(prefix="schema-parallel-") as directory:
    fixture = Path(directory)
    (fixture / 'tools').mkdir()
    (fixture / 'tools/classic-client-matrix.tsv').write_text(
        'Suffix\tIsClassic\nMainline\tfalse\nVanilla\ttrue\nTBC\ttrue\nMists\ttrue\n')
    classic_clients, mainline_clients = {'Vanilla', 'TBC', 'Mists'}, {'Mainline', 'Forever'}
    for failure in (None, 'index', 'merge', 'initial', 'drift', 'lost', 'refresh', 'refresh-index', 'refresh-lost'):
        refresh = bool(failure and failure.startswith('refresh'))
        client_barrier = Barrier(3 if refresh else 5)
        mainline_barrier, initial_barrier, lock = Barrier(2), Barrier(5), Lock()
        calls, index_reads, hashes, finished, built = [], {}, [], set(), set()
        def hash_source(root, include_indexes=True):
            hashes.append(include_indexes)
            return 'changed' if failure == 'drift' and len(hashes) > 1 else 'source'
        def read_index(root, name, current=True):
            index_reads[name] = index_reads.get(name, 0) + 1
            lost = failure in ('lost', 'refresh-lost') and index_reads[name] > 1
            return dict(index, identities=[] if lost else ['retained']), []
        def run(command, **kwargs):
            env = kwargs['env']
            with lock:
                calls.append((list(command), dict(env)))
            if command[1].endswith('search_static_index_project.lua'):
                assert kwargs['check']
                flavor = command[command.index('--flavor') + 1]
                classic = flavor in classic_clients
                assert env['MSUF_SEARCH_SOURCE_SHA256'] == ('C' if classic else 'M') * 64
                assert env['LUA_INIT'] == '@tools/menu_schema_harness.lua'
                if command[-1] == '--rows-only':
                    (mainline_barrier if refresh and not classic else client_barrier).wait(timeout=10)
                    if failure in ('index', 'refresh-index') and flavor == 'Vanilla':
                        raise subprocess.CalledProcessError(1, command)
                    capture = Path(env['MSUF_SCHEMA_CAPTURE_DIR']) / (flavor + '.ndjson')
                    capture.write_text(json.dumps(control) + '\n')
                    (capture.parent / (flavor + '-editor.ids')).write_text('width\n')
                    (capture.parent / (flavor + '-migration.tsv')).write_text('')
                    kwargs['stdout'].write(flavor.encode())
                    with lock:
                        built.add(flavor)
                else:
                    assert (command[-1] == '--check') == (not refresh)
                    directory = Path(command[command.index('--merge-rows') + 1])
                    clients = classic_clients if classic else mainline_clients
                    assert clients <= built, 'index merge started before its clients finished'
                    for client in clients:
                        assert (directory / (client + '.rows')).read_bytes() == client.encode()
                    if failure == 'merge' and classic:
                        raise subprocess.CalledProcessError(1, command)
                    finished.add(classic)
            else:
                assert finished == {True, False}, 'initial phase started before both family checks finished'
                assert 'LUA_INIT' not in env
                initial_barrier.wait(timeout=10)
                flavor = command[-1]
                if failure == 'initial' and flavor == 'TBC':
                    return SimpleNamespace(returncode=1, stderr='injected initial failure')
                (Path(env['MSUF_SCHEMA_INITIAL_CAPTURE_DIR']) / (flavor + '-initial.ndjson')).write_text(json.dumps(control) + '\n')
            return SimpleNamespace(returncode=0, stderr='')
        def menu_digest(root, classic):
            if refresh and not classic:
                assert finished == {True}, 'Mainline digest preceded the generated Classic index'
            return ('C' if classic else 'M') * 64
        with patch.object(coverage, 'source_hash', hash_source), patch.object(coverage, 'index_data', read_index), \
                patch.object(coverage, 'menu_hash', menu_digest), \
                patch.object(coverage.subprocess, 'run', run):
            try:
                projected = coverage.build_projection(fixture, 'lua-fixture', refresh_indexes=refresh)
            except (ValueError, subprocess.CalledProcessError) as error:
                assert failure, str(error)
                expected = {'index': 'non-zero exit', 'merge': 'non-zero exit', 'initial': 'initial schema projection failed',
                            'drift': 'sources changed', 'lost': 'search rows lost',
                            'refresh-index': 'non-zero exit', 'refresh-lost': 'search rows lost'}[failure]
                assert expected in str(error), str(error)
            else:
                assert failure in (None, 'refresh'), 'generation accepted ' + str(failure)
                assert set(projected['clients']) == {'Mainline', 'Vanilla', 'TBC', 'Mists', 'Forever'}
                assert set(projected['indexes']) == set(coverage.INDEXES)
                for client in projected['clients'].values():
                    assert client['controls'] == [control] and client['initialControls'] == [control]
            expected_calls = {'index': 5, 'merge': 6, 'lost': 6, 'refresh-index': 3, 'refresh-lost': 4}
            assert len(calls) == expected_calls.get(failure, 12), 'missing or extra child invocation'
print('schema generation: bounded parallel phases retain every client and reject child failures, source drift and lost rows')

# Ordinary check/ensure invocations cannot opt into index writes accidentally.
for modes in (['--ensure'], ['--check'], ['--write', '--ensure'], ['--write', '--check'], ['--write', '--check-receipt']):
    refused = subprocess.run([sys.executable, str(root / 'tools/menu_schema_coverage.py'), *modes, '--refresh-indexes'], capture_output=True, text=True)
    assert refused.returncode != 0 and '--refresh-indexes requires --write alone' in refused.stderr
print('schema generation: explicit index refresh preserves Classic-to-Mainline digest order; read-only checks reject refresh')

# Refresh builds both files in isolation. Rejection at either family, at the
# full audit, or while replacing the second file must preserve both originals.
for fault in ("classic", "mainline", "audit", "replace", "receipt", "locked", None):
    with tempfile.TemporaryDirectory() as directory:
        fixture = Path(directory)
        for name in (".github", "tools", "MidnightSimpleUnitFrames", "MidnightSimpleUnitFrames_Locales"):
            (fixture / name).mkdir()
        targets = [fixture / coverage.MENU / name for name in coverage.INDEXES]
        targets[0].parent.mkdir(parents=True)
        originals = [b"old classic\r\n", b"old mainline\n"]
        candidates = [b"new classic\r\n", b"new mainline\n"]
        for target, old in zip(targets, originals):
            target.write_bytes(old)

        projection, receipt = fixture / coverage.PROJECTION, fixture / coverage.RECEIPT
        receipt.write_bytes(b"old receipt\r\n")

        def build(stage, lua, refresh_indexes):
            assert stage != fixture and refresh_indexes
            for i, name in enumerate(coverage.INDEXES):
                (stage / coverage.MENU / name).write_bytes(candidates[i])
                assert [path.read_bytes() for path in targets] == originals
                if fault == ("classic", "mainline")[i]:
                    raise ValueError("search rows lost")
            return {"version": 2}

        replace = Path.replace
        def replace_file(source, dest):
            if source.suffix == ".candidate" and (fault == "replace" and dest == targets[1] or fault == "receipt" and dest == receipt):
                raise OSError("injected replacement failure")
            return replace(source, dest)

        with patch.object(coverage, "source_hash", return_value="source"), patch.object(coverage, "build_projection", build), \
                patch.object(coverage, "audit", return_value=(0, 0, ["bad crosswalk"] if fault == "audit" else [])), \
                patch.object(coverage, "receipt_from_audit", return_value={"receipt": True}), patch.object(Path, "replace", replace_file):
            try:
                if fault == "locked":
                    with coverage.publication_lock(fixture):
                        coverage.generate(fixture, "lua", refresh_indexes=True)
                else:
                    coverage.generate(fixture, "lua", refresh_indexes=True)
            except (ValueError, OSError):
                assert fault is not None
            else:
                assert fault is None
        assert [path.read_bytes() for path in targets] == (originals if fault else candidates)
        if fault:
            assert not projection.exists() and receipt.read_bytes() == b"old receipt\r\n"
        else:
            assert json.loads(projection.read_bytes()) == {"version": 2}
            assert json.loads(receipt.read_bytes()) == {"receipt": True}
print("schema refresh preserves both indexes, projection and receipt on rejection, failed replacement or a concurrent writer")
