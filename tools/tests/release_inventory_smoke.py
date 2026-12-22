"""Inventory regression: real discovery, fresh checkout, missing and stale rows."""
import importlib.util
import json
import os
import shutil
import sys
from pathlib import Path
import subprocess
import tempfile
from unittest.mock import patch

def run_powershell(arguments, **options):
    powershell = os.environ.get('MSUF_POWERSHELL') or shutil.which('pwsh') or shutil.which('powershell')
    assert powershell, 'PowerShell required: set MSUF_POWERSHELL to the active host path'
    return subprocess.run([powershell, *arguments], **options)


# No Linux host is needed: PATH lookup must not replace the inherited host,
# whether its executable is named powershell or pwsh (including spaces).
for name in ('powershell', 'pwsh'):
    executable = str(Path(tempfile.gettempdir()) / 'shell with spaces' / name)
    # Replacing the process environment can drop empty Git helper values on Windows.
    with patch.object(os, 'environ', dict(os.environ, MSUF_POWERSHELL=executable)), \
            patch.object(shutil, 'which', side_effect=AssertionError('inherited shell path was ignored')), \
            patch.object(subprocess, 'run') as launch:
        run_powershell(['-NoProfile', '-File', 'probe.ps1'], check=True)
        launch.assert_called_once_with([executable, '-NoProfile', '-File', 'probe.ps1'], check=True)
print('PowerShell child launch: inherited powershell/pwsh paths with spaces; no PATH fallback')


ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('inventory', ROOT / 'tools/release_test_inventory.py')
inventory = importlib.util.module_from_spec(spec)
spec.loader.exec_module(inventory)

with tempfile.TemporaryDirectory(prefix='release-inventory-') as directory:
    root = Path(directory)
    subprocess.run(['git', 'init', '-q', str(root)], check=True)
    for name in ('tools/release_test_inventory.py', 'tools/tests/example_smoke.py', 'tools/tests/helper.lua'):
        path = root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('# fixture\n', encoding='utf-8')
    subprocess.run(['git', '-c', 'core.excludesFile=', '-C', str(root), 'add', '.'], check=True)
    data = {'version': 1, 'runs': [{'test': 'tools/tests/example_smoke.py', 'phase': 'generated'}],
            'excluded': {'tools/release_test_inventory.py': 'Executed explicitly by release-check generated lists.',
                         'tools/tests/helper.lua': 'Shared fixture without an executable test entry point.'}}
    assert not inventory.check(root, data)[0], 'valid fresh checkout inventory failed'
    del data['excluded']['tools/release_test_inventory.py']
    assert any('release_test_inventory.py' in p for p in inventory.check(root, data)[0]), 'checker escaped discovery'
    data['excluded']['tools/release_test_inventory.py'] = 'Executed explicitly by release-check generated lists.'
    pending = root / 'tools/tests/pending_smoke.ps1'
    pending.write_text('exit 0\n', encoding='utf-8')
    assert any('pending_smoke.ps1' in p for p in inventory.check(root, data)[0]), 'pending PowerShell test escaped discovery'
    pending.unlink()
    data['runs'][0]['phase'] = 'typo'
    assert any('unknown execution phase' in p for p in inventory.check(root, data)[0])
    data['runs'][0]['phase'] = 'generated'
    (root / 'tools/tests/helper.lua').unlink()
    assert 'tools/tests/helper.lua' not in inventory.discover(root), 'pending deletion counted as an executable candidate'
    assert any('stale excluded helper' in p for p in inventory.check(root, data)[0])

data = json.loads((ROOT / 'tools/release-test-inventory.json').read_text())
checker = 'tools/release_test_inventory.py'
assert checker in data['excluded'], 'release inventory checker lacks an explicit classification'
assert any(row['test'] == 'tools/tests/release_inventory_smoke.py' for row in data['runs'])
clients = {'Mainline', 'Vanilla', 'TBC', 'Mists', 'Forever'}
for oracle in ('profile_corpus_golden_smoke.lua', 'profile_defaults_oracle_smoke.lua'):
    rows = [row for row in data['runs'] if row['test'] == 'tools/tests/' + oracle]
    assert len(rows) == 1 and rows[0]['phase'] == 'profiles' and set(rows[0]['clients']) == clients, oracle + ' missing five-client release oracle'

print('release inventory: fresh checkout and unregistered/stale/invalid mutations passed')

# Execute the real queue/worker functions against isolated leaf commands. A
# successful exit without the fast-check completion receipt must still fail.
with tempfile.TemporaryDirectory(prefix='release-scheduling-') as directory:
    root = Path(directory)
    (root / 'tools').mkdir()
    (root / 'tools/check-common.ps1').write_bytes((ROOT / 'tools/check-common.ps1').read_bytes())
    (root / 'leaf.ps1').write_text(r"""param($Phase, $Bad, $Events, [int]$RunID)
$lock = New-Object Threading.Mutex($false, ('MSUF-Scheduling-Probe-' + [IO.Path]::GetFileName($Events)))
function Note($action) {
    [void]$lock.WaitOne()
    try { [IO.File]::AppendAllText($Events, "$action $PID`n") } finally { $lock.ReleaseMutex() }
}
Note 'start'
try {
    # Hold the first two general leaves until both have started. Prove actual
    # queue overlap without depending on PowerShell startup time on this host.
    if ($RunID -lt 2) {
        [IO.File]::WriteAllText("$Events.ready.$RunID", "")
        $peer = "$Events.ready.$(1 - $RunID)"
        $wait = [Diagnostics.Stopwatch]::StartNew()
        while (-not [IO.File]::Exists($peer)) {
            if ($wait.Elapsed.TotalSeconds -gt 20) { throw 'Second queue worker did not start' }
            Start-Sleep -Milliseconds 20
        }
    }
    if ($Bad -eq 'exit3') { exit 3 }
    if ($Phase -eq 'setter parity') {
        Write-Output 'PASS schema setters Mainline: complete'
        Write-Output 'PASS compound/temporary write contracts Mainline: complete'
    } elseif ($Bad -eq 'no') { Write-Output 'fast-check: 0 failed, 1 s, probe' }
} finally { Note 'finish'; $lock.Dispose() }
exit 0
""", encoding='utf-8')
    (root / 'child-probe.py').write_text('import os; print(os.environ.get("MSUF_POWERSHELL", "missing"))\n', encoding='utf-8')
    probe = r"""param($Repository, $Fixture, $Python)
$ErrorActionPreference = 'Stop'
$tokens = $null; $errors = $null
$ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $Repository 'tools/release-check.ps1'), [ref]$tokens, [ref]$errors)
if ($errors) { throw $errors[0] }
foreach ($name in @('Order-ContractRuns', 'Start-ContractWorker', 'Receive-ContractReceipts', 'Invoke-ContractWorkers', 'Invoke-Check')) {
    $node = $ast.Find({ param($item) $item -is [Management.Automation.Language.FunctionDefinitionAst] -and $item.Name -eq $name }, $true)
    if (-not $node) { throw "Missing worker function $name" }
    Invoke-Expression $node.Extent.Text
}
$root = $Fixture; $Slot = ''; $Owner = 'scheduling-probe'
$PowerShell = (Get-Process -Id $PID).Path
$actualPowerShell = $PowerShell
$log = Join-Path $Fixture 'child-probe.log'
$utf8 = New-Object Text.UTF8Encoding($false); $nl = [Environment]::NewLine
$oldPowerShell = $env:MSUF_POWERSHELL
$env:MSUF_POWERSHELL = 'stale-parent-shell'
try {
    foreach ($name in @('powershell', 'pwsh')) {
        $PowerShell = Join-Path $Fixture ("shell with spaces/" + $name)
        $result = Invoke-Check $name $Python @((Join-Path $Fixture 'child-probe.py'))
        if (-not $result.Ok -or $result.Text.Trim() -ne $PowerShell) { throw "Child did not inherit active $name path: $($result.Text)" }
        if ($env:MSUF_POWERSHELL -ne 'stale-parent-shell') { throw 'Parent shell environment was not restored' }
    }
} finally { $PowerShell = $actualPowerShell; $env:MSUF_POWERSHELL = $oldPowerShell }
$queue = Join-Path $Fixture 'probe.queue'; $events = Join-Path $Fixture 'events.log'
[IO.File]::WriteAllText($queue, '0')
$runs = @()
foreach ($id in 0..9) {
    $phase = if ($id -lt 5) { 'setter parity' } elseif ($id -eq 6) { 'namespace' } else { 'fast-check' }
    if ($id -ge 8) { $phase = 'menu' }
    $bad = if ($id -eq 9) { 'exit3' } elseif ($id -eq 7) { 'yes' } else { 'no' }
    $test = if ($id -ge 8) { 'tools/tests/search_static_heap.lua' } else { 'tools/tests/other.lua' }
    $runs += @{ Id = $id; Test = $test; Phase = $phase; Client = 'Mainline'; Label = "probe-$id"; Exe = $PowerShell;
        Args = @('-NoProfile', '-File', (Join-Path $Fixture 'leaf.ps1'), $phase, $bad, $events, $id) }
}
$runs = @(Order-ContractRuns $runs)
if (($runs[0..5].Id -join ',') -ne '0,1,2,3,4,5') { throw 'Fast-check did not share the first six slots' }
# Keep the probe's mutexes separate from an active gate on the same machine.
$startWorker = ${function:Start-ContractWorker}
function Start-ContractWorker($Name, $Runs, $Queue, $Epoch, $SharedQueue) {
    & $startWorker ((Split-Path -Leaf $Fixture) + '-' + $Name) $Runs $Queue $Epoch $SharedQueue
}
$receipts = @(Invoke-ContractWorkers $runs $queue $true 2)
if (Test-Path -LiteralPath $queue) { throw 'Controller retained its queue' }
$receipts | ConvertTo-Json -Depth 5 -Compress | Write-Output
"""
    (root / 'probe.ps1').write_text(probe, encoding='utf-8')
    result = run_powershell(['-NoProfile', '-File', str(root / 'probe.ps1'), str(ROOT), str(root), sys.executable],
                            capture_output=True, text=True, timeout=60)
    assert result.returncode == 0, result.stdout + result.stderr
    rows = json.loads(next(line for line in result.stdout.splitlines() if line.startswith('[{')))
    assert sorted(row['Id'] for row in rows) == list(range(10)), rows
    assert all(row['Ok'] == (row['Id'] not in (7, 9)) for row in rows), rows
    indexed = {row['Id']: row for row in rows}
    assert indexed[9]['Code'] == 3 and indexed[8]['Finished'] <= indexed[9]['Started'], rows
    assert indexed[9]['Finished'] <= min(indexed[i]['Started'] for i in range(8)), rows
    live, peak = set(), 0
    for line in (root / 'events.log').read_text().splitlines():
        action, pid = line.split()
        if action == 'start':
            assert pid not in live
            live.add(pid)
            peak = max(peak, len(live))
        else:
            live.remove(pid)
    assert not live and peak == 2, (live, peak)
print('release scheduling: isolated Windows wall-time probes, exact bounded queue, false fast-check completion rejected')

# A batched syntax check must compile the exact shipped union, keep independent
# Lua chunk limits and report every bad file even when the first batch aborts.
import contextlib
import io
from types import SimpleNamespace
sys.path.insert(0, str(ROOT / 'tools'))
import check_ready as ready
import quality_ratchet
compiler = quality_ratchet.find_luac()
with tempfile.TemporaryDirectory(prefix='syntax batches with spaces ') as directory:
    root = Path(directory)
    files = ['chunk %02d.lua' % index for index in range(70)]
    for name in files:
        (root / name).write_text("error('syntax checks must never execute chunks')\n", encoding='utf-8')
    for name in files[:2]:
        (root / name).write_text('local ' + ','.join('v%d' % i for i in range(190)) + '\n', encoding='utf-8')
    original_run, calls = subprocess.run, []
    def record(command, **options):
        calls.append(command)
        return original_run(command, **options)
    with patch.object(ready.subprocess, 'run', record):
        assert ready.compile_files(root, compiler, files) == 0
    assert len(calls) == 3 and all(command[:2] == [compiler, '-p'] for command in calls)
    assert [path for command in calls for path in command[2:]] == [str(root / name) for name in files]
    (root / files[1]).write_text('not valid Lua syntax !', encoding='utf-8')
    (root / files[-2]).write_text('local ' + ','.join('v%d' % i for i in range(201)) + '\n', encoding='utf-8')
    (root / files[-1]).unlink()
    diagnostics = io.StringIO()
    with contextlib.redirect_stdout(diagnostics):
        assert ready.compile_files(root, compiler, files) == 3
    assert all(name in diagnostics.getvalue() for name in (files[1], files[-2], files[-1]))
    def batch_fault(command, **options):
        return SimpleNamespace(returncode=int(len(command) > 3), stderr='injected batch-only compiler failure')
    with patch.object(ready.subprocess, 'run', batch_fault), contextlib.redirect_stdout(io.StringIO()):
        assert ready.compile_files(root, compiler, files[:2]) == 1, 'batch-only tool failure became a pass'
print('syntax batches: exact70-file inventory, independent local limits, all3 faults and batch-only tool failure checked')
