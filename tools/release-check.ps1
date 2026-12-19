param(
    [string]$Owner = "release-check",
    [string]$Lua, [string]$Luac, [string]$Python,
    [string]$Slot = $env:MSUF_LUA_SLOT,
    [string]$LogDirectory,
    [switch]$ParallelContracts = $true,
    [switch]$ProfilesOnly,
    [switch]$Reproducible
)
$wall = [Diagnostics.Stopwatch]::StartNew()
# Compact offline release contracts. The frozen gate is never invoked.
# Parallel mode shares one bounded queue for fast-check and behaviour contracts.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'check-common.ps1')
Initialize-CheckTools $Lua $Luac $Python
if ($Reproducible) {
    $pins = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'check-pins.json') -Raw | ConvertFrom-Json
    if ([string]$PSVersionTable.PSVersion -ne $pins.powershell) { throw "Reproducible mode requires PowerShell $($pins.powershell)" }
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $pythonVersion = (& $Python --version 2>&1 | Out-String).Trim()
        $luaVersion = & $Lua -v 2>&1 | Out-String
        $luacVersion = & $Luac -v 2>&1 | Out-String
    } finally { $ErrorActionPreference = $previous }
    if ($pythonVersion -ne "Python $($pins.python)" -or $luaVersion -notmatch ([regex]::Escape("Lua $($pins.lua) ")) -or
        $luacVersion -notmatch ([regex]::Escape("Lua $($pins.lua) "))) { throw 'Reproducible mode requires tools/check-pins.json tool versions' }
    $mirror = Join-Path $root '_local_workflows/references/wow-ui-source'
    foreach ($pin in $pins.blizzard.PSObject.Properties) {
        $actual = & git -C $mirror rev-parse --verify $pin.Name
        if ($LASTEXITCODE -ne 0 -or $actual -ne $pin.Value) { throw "Blizzard source pin mismatch: $($pin.Name)" }
        Write-Output "source $($pin.Name) $actual"
    }
}
$luaCompiler = $Luac
$FastCheck = Join-Path $PSScriptRoot 'fast-check.ps1'
if (-not $LogDirectory) { $LogDirectory = Join-Path $root 'dist/checks' }
$revision = Get-CheckRevision $root
Write-Output $revision
[void][IO.Directory]::CreateDirectory($LogDirectory)
$log = Join-Path $LogDirectory ("release-check-{0}-{1}.log" -f $Owner, (Get-Date -Format "yyyyMMdd-HHmmss"))
$utf8 = New-Object Text.UTF8Encoding($false)
$nl = [Environment]::NewLine
[IO.File]::WriteAllText($log, "release-check $Owner; $revision$nl", $utf8)
$oldPath = $env:PATH
$env:PATH = (Split-Path -Parent $Python) + [IO.Path]::PathSeparator + $env:PATH
$summary = New-Object 'System.Collections.Generic.List[string]'
$failed = 0
$slotTime = 0.0
$projectionTime = 0.0
$suiteSlotHeld = $false
function Invoke-Check([string]$Name, [string]$Executable, [string[]]$Arguments) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $previous = $ErrorActionPreference
    $previousPowerShell = $env:MSUF_POWERSHELL
    $ErrorActionPreference = "Continue"
    try {
        $env:MSUF_POWERSHELL = $PowerShell
        $output = (& $Executable @Arguments 2>&1 | Out-String)
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous; $env:MSUF_POWERSHELL = $previousPowerShell }
    [IO.File]::AppendAllText($log, "=== $Name ($code, $($timer.Elapsed.TotalSeconds.ToString('F2')) s)$nl$output$nl", $utf8)
    return @{ Ok = ($code -eq 0); Text = $output; Seconds = $timer.Elapsed.TotalSeconds }
}
function Contract([string]$Name, [object[]]$Runs) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $bad = New-Object 'System.Collections.Generic.List[string]'
    foreach ($run in $Runs) {
        $result = Invoke-Check "$Name/$($run.Label)" $run.Exe $run.Args
        if (-not $result.Ok) { $bad.Add($run.Label) }
    }
    $status = if ($bad.Count -eq 0) { "PASS" } else { $script:failed++; "FAIL" }
    $detail = if ($bad.Count) { "; failed: " + ($bad -join ", ") } else { "" }
    $line = "{0} {1}: {2} runs, {3:F1} s{4}" -f $status, $Name, $Runs.Count, $timer.Elapsed.TotalSeconds, $detail
    $script:summary.Add($line)
    Write-Output $line
}
function Invoke-GeneratedChecks([object[]]$Lists, [object[]]$Regressions, [object[]]$Preparation) {
    if (-not $ParallelContracts -or $Slot) {
        Contract 'generated lists' $Lists
        Contract 'generator regressions' $Regressions
        return
    }
    # All of these validations are read-only or use independent temporary
    # checkouts. Finish them before allowing projection regeneration.
    $runs = @($Preparation) + @($Lists) + @($Regressions)
    for ($i = 0; $i -lt $runs.Count; $i++) {
        $runs[$i].Id = $i
        if ($i -ge $Preparation.Count) {
            $runs[$i].Phase = if ($i -lt ($Preparation.Count + $Lists.Count)) { 'generated lists' } else { 'generator regressions' }
        }
    }
    # The scheduling regression starts two child probes of its own. Leave
    # their seats in the same machine-wide worker allowance.
    $capacity = Get-ContractWorkerCount ([Environment]::ProcessorCount)
    $workers = [Math]::Min(6, [Math]::Max(1, $capacity - 2))
    $previousPowerShell = $env:MSUF_POWERSHELL
    try {
        $env:MSUF_POWERSHELL = $PowerShell
        # Queue long schema, archive, and scheduling probes first so one
        # multi-process regression cannot hold up an otherwise empty pool.
        $ordered = @($runs | Sort-Object @{ Expression = {
            if ($_.Test -eq 'tools/tests/release_inventory_smoke.py') { 0 }
            elseif ($_.Id -lt $Preparation.Count) { 1 }
            elseif ($_.Label -in @('global-keep', 'module-manifest')) { 2 }
            else { 3 }
        } }, @{ Expression = { $_.Id } })
        $receipts = @(Invoke-ContractWorkers $ordered "$log.generated.queue" $false $workers | Sort-Object Id)
    } finally { $env:MSUF_POWERSHELL = $previousPowerShell }
    if ($receipts.Count -ne $runs.Count) { throw 'Incomplete generated-check receipts' }
    for ($i = 0; $i -lt $runs.Count; $i++) {
        $item = $receipts[$i]
        if ($item.Id -ne $i -or $item.Label -cne $runs[$i].Label) { throw 'Invalid generated-check receipt' }
        $seconds = ($item.Finished - $item.Started).ToString('F2')
        [IO.File]::AppendAllText($log, "=== $($item.Phase)/$($item.Label) ($($item.Code), $seconds s)$nl$($item.Text)$nl", $utf8)
    }
    foreach ($item in $receipts | Where-Object { $_.Id -lt $Preparation.Count }) {
        $script:prepared[$item.Phase] = $item
    }
    foreach ($phase in @('generated lists', 'generator regressions')) {
        $items = @($receipts | Where-Object Phase -eq $phase)
        $bad = @($items | Where-Object { -not $_.Ok })
        $status = if ($bad.Count) { $script:failed++; 'FAIL' } else { 'PASS' }
        $detail = if ($bad.Count) { '; failed: ' + ($bad.Label -join ', ') } else { '' }
        $first = ($items | Measure-Object Started -Minimum).Minimum
        $last = ($items | Measure-Object Finished -Maximum).Maximum
        $line = '{0} {1}: {2} runs, {3:F1} s{4}' -f $status, $phase, $items.Count, ($last - $first), $detail
        $script:summary.Add($line); Write-Output $line
    }
}
# Source integrity, projection and committed receipt are independent read-only
# checks. They run only after the entire behavior queue has drained.
function Invoke-FinalChecks([object[]]$Checks) {
    if (-not $ParallelContracts -or $Slot) {
        foreach ($phase in @('compiled source integrity', 'final freshness')) {
            $items = @($Checks | Where-Object Phase -eq $phase)
            if ($items.Count) { Contract $phase $items }
        }
        return
    }
    for ($i = 0; $i -lt $Checks.Count; $i++) { $Checks[$i].Id = $i }
    $workers = [Math]::Min($Checks.Count, (Get-ContractWorkerCount ([Environment]::ProcessorCount)))
    $items = @(Invoke-ContractWorkers $Checks "$log.freshness.queue" $false $workers | Sort-Object Id)
    if ($items.Count -ne $Checks.Count) { throw 'Final verification lost a receipt' }
    for ($i = 0; $i -lt $items.Count; $i++) {
        $item = $items[$i]
        if ($item.Id -ne $i -or $item.Label -cne $Checks[$i].Label) { throw 'Final verification returned an incorrect receipt' }
        $seconds = ($item.Finished - $item.Started).ToString('F2')
        [IO.File]::AppendAllText($log, "=== $($item.Phase)/$($item.Label) ($($item.Code), $seconds s)$nl$($item.Text)$nl", $utf8)
    }
    foreach ($phase in @('compiled source integrity', 'final freshness')) {
        $phaseItems = @($items | Where-Object Phase -eq $phase)
        if (-not $phaseItems.Count) { continue }
        $bad = @($phaseItems | Where-Object { -not $_.Ok })
        $status = if ($bad.Count) { $script:failed++; 'FAIL' } else { 'PASS' }
        $first = ($phaseItems | Measure-Object Started -Minimum).Minimum
        $last = ($phaseItems | Measure-Object Finished -Maximum).Maximum
        $line = '{0} {1}: {2} runs, {3:F1} s' -f $status, $phase, $phaseItems.Count, ($last - $first)
        $script:summary.Add($line); Write-Output $line
    }
}
function Get-MenuControlCounts {
    if (-not $script:MenuControlCounts) {
        # Read the validated projection's five counts once, without turning the
        # full 75 MB declaration graph into nested PowerShell objects.
        $code = @'
import json, sys
with open(sys.argv[1], encoding='utf-8-sig') as source:
    clients = json.load(source)['clients']
counts = {}
for name, client in clients.items():
    ids = client['initialControlIds']
    if not isinstance(ids, list) or not ids:
        raise ValueError('Missing initial control IDs for ' + name)
    counts[name] = len(ids)
print(json.dumps(counts))
'@
        $text = & $Python -c $code (Join-Path $root 'tools/menu_schema_coverage.json') 2>&1 | Out-String
        if ($LASTEXITCODE -ne 0) { throw "Cannot read menu control counts: $text" }
        $script:MenuControlCounts = $text | ConvertFrom-Json
    }
    return $script:MenuControlCounts
}
function Order-ContractRuns([object[]]$Runs) {
    # The remaining long, independent contracts follow the setter, preflight
    # and namespace jobs. Avoid leaving a single search/profile replay at the
    # end of the queue after other workers drain. All runs retain their IDs.
    $longTests = @{
        'tools/tests/castbar_interrupt_ready_geometry.lua' = 3
        'tools/tests/search_status_choices_smoke.lua' = 4
        'tools/tests/search_catalog_findability_smoke.lua' = 4
        'tools/tests/profile_aura_roundtrip_smoke.lua' = 4
        'tools/tests/profile_corpus_golden_smoke.lua' = 4
        'tools/tests/profile_import_job_smoke.lua' = 4
        'tools/tests/profile_newer_revision_backup_smoke.lua' = 4
    }
    return $Runs | Sort-Object @{ Expression = {
        if ($_.Phase -eq 'setter parity') { 0 }
        elseif ($_.Phase -eq 'fast-check') { 1 }
        elseif ($_.Phase -in @('namespace', 'scorecard')) { 2 }
        elseif ($_.Test -and $longTests.ContainsKey($_.Test)) { $longTests[$_.Test] }
        else { 5 }
    } }, @{ Expression = { $_.Id } }
}
function LuaRun([string]$Smoke, [string]$Flavor, [string]$Mode = "") {
    $arguments = @("$root/tools/tests/$Smoke", "$root/", $Flavor)
    if ($Mode) { $arguments += $Mode }
    if ($Smoke -eq 'release_menu_smoke.lua') {
        $count = (Get-MenuControlCounts).$Flavor
        if (-not $count) { throw "Missing schema projection for $Flavor" }
        $arguments += [string]$count
    }
    return @{ Label = "$Smoke/$Flavor"; Exe = $Lua; Args = $arguments }
}
$testInventory = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'release-test-inventory.json') -Raw | ConvertFrom-Json
function Get-InventoryRuns([string]$Phase) {
    $runs = @()
    foreach ($entry in @($testInventory.runs | Where-Object { $_.phase -eq $Phase })) {
        $flavors = if ($entry.clients) { @($entry.clients) } else { @('') }
        foreach ($flavor in $flavors) {
            $arguments = @((Join-Path $root $entry.test))
            $tail = if ($null -ne $entry.arguments) { @($entry.arguments) }
                elseif ($flavor) { @('{root}', '{client}') } else { @('{root}') }
            foreach ($value in $tail) {
                $arguments += ([string]$value).Replace('{root}', "$root/").Replace('{client}', $flavor).Replace('{lua}', $Lua).Replace('{luac}', $Luac)
            }
            if ($entry.test -eq 'tools/tests/release_menu_smoke.lua') {
                $count = (Get-MenuControlCounts).$flavor
                if (-not $count) { throw "Missing schema projection for $flavor" }
                $arguments += [string]$count
            }
            $exe = if ($entry.test.EndsWith('.py')) { $Python } else { $Lua }
            $runs += @{ Test = $entry.test; Label = "$($entry.test)/$flavor/$($entry.arguments -join ' ')"; Exe = $exe; Args = $arguments; Client = $flavor }
        }
    }
    return $runs
}
function New-ProfileRuns {
    $runs = @(
        @{ Label = 'sparse-v2'; Exe = $Lua; Args = @('tools/defaults_schema_generate.lua', "$root/", '--check') },
        @{ Label = 'sparse-v3'; Exe = $Lua; Args = @('tools/defaults_schema_generate.lua', "$root/", '--check', '--sparse-v3') }
    )
    return $runs + @(Get-InventoryRuns 'profiles')
}
# A bounded shared queue. Each
# setter replay keeps its single menu world for scalar, reset and compound cases.
function Start-ContractWorker([string]$Name, [object[]]$Runs, [string]$QueuePath = '', [long]$Epoch = 0, $SharedQueue = $null) {
    $arguments = @($root, $Slot, "$Owner-$Name", $Name, @($Runs), $QueuePath, $Epoch, $SharedQueue)
    $workerBody = {
        param($root, $slot, $owner, $name, $runs, $queue, $epoch, $sharedQueue)
        . (Join-Path $root 'tools/check-common.ps1')
        $script:PowerShell = (Get-Process -Id $PID).Path
        $receipts = New-Object 'System.Collections.Generic.List[object]'
        $held = $false
        if (-not $epoch) { $epoch = [Diagnostics.Stopwatch]::GetTimestamp() }
        $frequency = [double][Diagnostics.Stopwatch]::Frequency
        try {
            Enter-CheckSlot $slot $owner "MSUF-Compact-Checks-$name"
            $held = $true
            Push-Location $root
            $position, $claim = 0, $null
            if ($queue) { $claim = New-Object Threading.Mutex($false, ('MSUF-Contract-Queue-' + [IO.Path]::GetFileName($queue))) }
            while ($true) {
                if ($null -ne $sharedQueue) {
                    $index = 0
                    if (-not $sharedQueue.TryDequeue([ref]$index)) { break }
                } elseif ($claim) {
                    try { [void]$claim.WaitOne() } catch [Threading.AbandonedMutexException] { }
                    try {
                        $index = [int][IO.File]::ReadAllText($queue)
                        if ($index -lt 0 -or $index -gt $runs.Count) { throw 'Invalid contract queue cursor' }
                        if ($index -lt $runs.Count) { [IO.File]::WriteAllText($queue, [string]($index + 1)) }
                    } finally { $claim.ReleaseMutex() }
                } else { $index = $position; $position++ }
                if ($index -ge $runs.Count) { break }
                $run = $runs[$index]
                $started = ([Diagnostics.Stopwatch]::GetTimestamp() - $epoch) / $frequency
                $ErrorActionPreference = 'Continue'
                $LASTEXITCODE = 1
                $executable, $arguments = $run.Exe, $run.Args
                $output = & $executable @arguments 2>&1 | Out-String
                $code = $LASTEXITCODE
                $ok = $code -eq 0
                if ($run.Phase -eq 'fast-check') {
                    $ok = $ok -and [regex]::Matches($output, '(?m)^fast-check: 0 failed,').Count -eq 1
                }
                if ($run.Phase -eq 'setter parity') {
                    $completion = '(?m)^PASS schema setters ' + [regex]::Escape($run.Client) + ':'
                    $writes = '(?m)^PASS compound/temporary write contracts ' + [regex]::Escape($run.Client) + ':'
                    $ok = $ok -and [regex]::Matches($output, $completion).Count -eq 1 -and
                        [regex]::Matches($output, $writes).Count -eq 1
                }
                $receipts.Add([pscustomobject]@{ Id = $run.Id; Phase = $run.Phase; Label = $run.Label;
                    Ok = $ok; Code = $code; Text = $output; Started = $started; Finished = ([Diagnostics.Stopwatch]::GetTimestamp() - $epoch) / $frequency })
            }
        } finally {
            if ($claim) { $claim.Dispose() }
            if ($held) { Pop-Location; Exit-CheckSlot $slot $owner }
        }
        [pscustomobject]@{ Name = $name; Receipts = $receipts.ToArray() }
    }
    # Each contract already launches its own Lua, Python or PowerShell process.
    # A local thread job owns only its queue claims and child-process receipts.
    # External slot holders retain a distinct process identity.
    if (-not $Slot -and (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue)) {
        $job = Start-ThreadJob -ScriptBlock $workerBody -ArgumentList $arguments -ThrottleLimit 12
    } else {
        $job = Start-Job -ScriptBlock $workerBody -ArgumentList $arguments
    }
    return @{ Job = $job; Name = $Name; Runs = $Runs }
}
function Receive-ContractReceipts($Worker) {
    $result = @($Worker.Job | Wait-Job | Receive-Job | Where-Object { $_.PSObject.Properties['Receipts'] })
    if ($result.Count -ne 1 -or $result[0].Name -cne $Worker.Name) {
        throw "Incomplete contract worker receipt: $($Worker.Name)"
    }
    $result[0].Receipts
}
function Get-ContractWorkerCount([int]$LogicalProcessors) {
    # Keep scheduler headroom for the host, including on SMT machines. External
    # slots still gate each worker independently when a scheduler is supplied.
    return [Math]::Min(12, [Math]::Max(1, [int][Math]::Floor($LogicalProcessors * 0.75)))
}
function Invoke-ContractWorkers([object[]]$Runs, [string]$Queue, [bool]$WindowsHost,
    [ValidateRange(1,12)][int]$WorkerCount = (Get-ContractWorkerCount ([Environment]::ProcessorCount))) {
    $workers = @()
    $parallel = $Runs
    $timed = @()
    if ($WindowsHost) {
        # Windows Lua measures elapsed wall time. Run these probes before other workers can preempt them.
        $timed, $parallel = $Runs.Where({ $_.Test -eq 'tools/tests/search_static_heap.lua' }, 'Split')
    }
    $epoch = [Diagnostics.Stopwatch]::GetTimestamp()
    try {
        if ($timed.Count) {
            $workers = @(Start-ContractWorker 'search-timing' $timed '' $epoch)
            Receive-ContractReceipts $workers[0]
            $workers[0].Job | Remove-Job -Force
            $workers = @()
        }
        $sharedQueue = $null
        if (-not $Slot -and (Get-Command Start-ThreadJob -ErrorAction SilentlyContinue)) {
            # Thread jobs share one process. Atomic claims avoid two filesystem
            # operations per contract; process workers retain the on-disk queue.
            $sharedQueue = [Collections.Concurrent.ConcurrentQueue[int]]::new()
            for ($i = 0; $i -lt $parallel.Count; $i++) { $sharedQueue.Enqueue($i) }
            $workerQueue = ''
        } else {
            [IO.File]::WriteAllText($Queue, '0')
            $workerQueue = $Queue
        }
        foreach ($number in 1..$WorkerCount) {
            $workers += (Start-ContractWorker "worker-$number" $parallel $workerQueue $epoch $sharedQueue)
        }
        foreach ($worker in $workers) { Receive-ContractReceipts $worker }
    } finally {
        foreach ($worker in $workers) {
            if ($worker.Job.State -notin @('Completed', 'Failed', 'Stopped')) { $worker.Job | Stop-Job }
            $worker.Job | Remove-Job -Force -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $Queue -Force -ErrorAction SilentlyContinue
    }
}
if ($ProfilesOnly) {
    Push-Location $root
    Enter-CheckSlot $Slot $Owner 'MSUF-Compact-Checks-Profiles'
    try { Contract 'profiles' (New-ProfileRuns) }
    finally { Exit-CheckSlot $Slot $Owner; Pop-Location }
    [IO.File]::AppendAllText($log, ($summary -join $nl) + $nl, $utf8)
    Write-Output "profile-worker-log: $log"
    exit $failed
}

$chunkDirectory = $null
$chunkCacheActive = $false
$originalLuaInit = $env:LUA_INIT
$originalChunkDirectory = $env:MSUF_CHECK_CHUNKS
Push-Location $root
try {
    if ($Reproducible) {
        Contract "pinned Blizzard source contracts" @(
            @{ Label = "source-audit"; Exe = $PowerShell; Args = @("-NoProfile", "-File", "tools/audit-classic-ui-source.ps1") }
        )
    }
    $generatedLists = @(
        @{ Label = "module-manifest"; Exe = $Python; Args = @("tools/generate_module_manifest.py", "--check") },
        @{ Label = "test-inventory"; Exe = $Python; Args = @("tools/release_test_inventory.py", "--check") },
        @{ Label = "global-keep"; Exe = $Python; Args = @("tools/gen_global_keep.py", "--check") },
        @{ Label = "search-words"; Exe = $Python; Args = @("tools/search_words/build_search_words.py", "--check") }
    )
    $prepared = @{}
    $preparation = @()
    if ($ParallelContracts -and -not $Slot) {
        # The probe reads the complete current declarations and checks the committed
        # receipt. A stale input falls through to the serialized regeneration below.
        $projectionProbe = @'
import json, sys
from pathlib import Path
sys.path.insert(0, "tools")
import menu_schema_coverage as schema
root = Path.cwd()
evidence = json.loads(schema.read(root / "tools/menu_schema_coverage.json"))
receipt = json.loads(schema.read(root / schema.RECEIPT))
proven, total, issues = schema.audit(evidence, root)
if not issues:
    issues.extend(schema.audit_receipt(receipt, root)[2])
if not issues and receipt != schema.receipt_from_audit(evidence, root):
    issues.append("committed coverage receipt differs from the full projection")
if issues:
    raise SystemExit("\n".join(issues))
counts = {}
for flavor, client in evidence["clients"].items():
    ids = client["initialControlIds"]
    if not isinstance(ids, list) or not ids:
        raise ValueError("Missing initial control IDs for " + flavor)
    counts[flavor] = len(ids)
print(f"menu schema and committed receipt: {proven}/{total} proven; 0 issues")
print("initial-counts " + json.dumps(counts))
'@
        $preparation += @{ Phase = 'schema projection'; Label = 'full current projection and committed receipt'
            Exe = $Python; Args = @('-B', '-c', $projectionProbe) }
        if (-not $originalLuaInit) {
            $chunkDirectory = Join-Path ([IO.Path]::GetFullPath($LogDirectory)) ("chunks-" + [guid]::NewGuid().ToString("N"))
            $preparation += @{ Phase = 'compiled source snapshot'; Label = 'compile exact input bytes'; Exe = $Python
                Args = @('tools/check_chunk_cache.py', 'build', $chunkDirectory, '--lua', $Lua) }
        }
    }
    Invoke-GeneratedChecks $generatedLists @(Get-InventoryRuns 'generated') $preparation
    if ($failed) {
        Write-Output "release-check: $failed failed; generated lists are stale or invalid; log $log"
        exit 1
    }
    # Projection preparation may rebuild every workspace on a clean checkout.
    # Report it separately, while keeping it inside the complete elapsed budget.
    Enter-CheckSlot $Slot $Owner
    $projectionTimer = [Diagnostics.Stopwatch]::StartNew()
    try {
        $probe = $prepared['schema projection']
        if ($probe -and $probe.Ok) {
            $countLine = [regex]::Match($probe.Text, '(?m)^initial-counts (.+)$')
            if (-not $countLine.Success) { throw 'Schema probe omitted the initial control counts' }
            $script:MenuControlCounts = $countLine.Groups[1].Value | ConvertFrom-Json
            $line = "PASS schema projection: complete declarations and committed receipt, {0:F1} s" -f ($probe.Finished - $probe.Started)
            $summary.Add($line); Write-Output $line
        } else {
            Contract 'schema projection' @(
                @{ Label = 'current-or-regenerate'; Exe = $Python; Args = @('tools/menu_schema_coverage.py', '--ensure', '--lua', $Lua) },
                @{ Label = 'committed-receipt'; Exe = $Python; Args = @('tools/menu_schema_coverage.py', '--check-receipt') }
            )
        }
    } finally {
        $projectionTime = $projectionTimer.Elapsed.TotalSeconds
        Exit-CheckSlot $Slot $Owner
    }
    $scorecard = @(
        @{ Label = 'current source and projection'; Exe = $Python; Args = @('tools/scorecard.py') }
    )
    # A stale projection or scorecard still fails the final receipt. Continue
    # independent contracts so concurrent product work cannot hide their results.
    if ($ParallelContracts -and -not $originalLuaInit) {
        $beforeCacheFailureCount = $failed
        $probe = $prepared['compiled source snapshot']
        if ($probe) {
            $status = if ($probe.Ok) { 'PASS' } else { $failed++; 'FAIL' }
            $line = "$status compiled source snapshot: 1 run, {0:F1} s" -f ($probe.Finished - $probe.Started)
            $summary.Add($line); Write-Output $line
        } else {
            $chunkDirectory = Join-Path ([IO.Path]::GetFullPath($LogDirectory)) ("chunks-" + [guid]::NewGuid().ToString("N"))
            Contract 'compiled source snapshot' @(
                @{ Label = 'compile exact input bytes'; Exe = $Python; Args = @('tools/check_chunk_cache.py', 'build', $chunkDirectory, '--lua', $Lua) }
            )
        }
        if ($failed -eq $beforeCacheFailureCount) {
            $chunkCacheActive = $true
            $env:MSUF_CHECK_CHUNKS = $chunkDirectory
            $env:LUA_INIT = '@' + (Join-Path $root 'tools/check_chunk_cache.lua')
        }
    }
    $fastArguments = @('-NoProfile', '-File', $FastCheck, '-Owner', $Owner, '-Lua', $Lua, '-Luac', $Luac,
        '-Python', $Python, '-LogDirectory', $LogDirectory)
    if ($Slot) { $fastArguments += @('-Slot', $Slot) }
    if (-not $ParallelContracts) {
        Contract 'scorecard' $scorecard
        $fast = Invoke-Check "fast-check" $PowerShell $fastArguments
        $fastOk = $fast.Ok -and $fast.Text -match "fast-check: 0 failed,"
        if (-not $fastOk) { $failed++ }
        $slotTime += $fast.Seconds
        $line = "{0} fast-check: {1:F1} s" -f $(if ($fastOk) { "PASS" } else { "FAIL" }), $fast.Seconds
        $summary.Add($line)
        Write-Output $line
    }
    Enter-CheckSlot $Slot $Owner
    $suiteSlotHeld = $true
    $suiteTime = [Diagnostics.Stopwatch]::StartNew()
    try {
        $phaseNames = @('setter parity', 'profiles', 'runtime robustness', 'menu', 'apply path', 'namespace', 'group preview', 'Edit Mode')
        $phases = @{
            'setter parity' = @(Get-InventoryRuns 'setters')
            'profiles' = @(New-ProfileRuns)
            'runtime robustness' = @(Get-InventoryRuns 'runtime')
            'menu' = @(Get-InventoryRuns 'menu')
            'apply path' = @(Get-InventoryRuns 'apply')
            'namespace' = @(Get-InventoryRuns 'namespace') + @(
                @{ Label = 'flip'; Exe = $Python; Args = @('tools/flip_check.py', $root, '--luac', $luaCompiler, '--lua', $Lua, '--inventory', "$log.required-registry.json") })
            'group preview' = @(Get-InventoryRuns 'group preview')
            'Edit Mode' = @(Get-InventoryRuns 'edit')
        }
        if ($ParallelContracts) {
            # Fast-check is one sequential child inside the worker limit.
            # Its worker owns the slot, so the child must not acquire it again.
            $phaseNames = @('scorecard', 'fast-check') + $phaseNames
            $phases['scorecard'] = $scorecard
            $phases['fast-check'] = @(@{ Label = 'full preflight'; Exe = $PowerShell;
                Args = @($fastArguments) + @('-InheritedSlot') })
            $allRuns = @()
            foreach ($phase in $phaseNames) {
                foreach ($run in $phases[$phase]) {
                    $run.Phase, $run.Id = $phase, $allRuns.Count
                    $allRuns += $run
                }
            }
            # External schedulers own capacity. Release the parent's slot before
            # the workers acquire theirs, including with a capacity-one scheduler.
            if ($Slot) { Exit-CheckSlot $Slot $Owner; $suiteSlotHeld = $false }
            $workerCount = Get-ContractWorkerCount ([Environment]::ProcessorCount)
            $workerLine = "Contract workers: $workerCount on $([Environment]::ProcessorCount) logical processors"
            Write-Output $workerLine
            [IO.File]::AppendAllText($log, "$workerLine$nl", $utf8)
            $receipts = @(Invoke-ContractWorkers (Order-ContractRuns $allRuns) "$log.queue" ([Environment]::OSVersion.Platform -eq 'Win32NT') $workerCount)
            $expectedIds = @($allRuns | ForEach-Object { $_.Id } | Sort-Object)
            $actualIds = @($receipts | ForEach-Object { $_.Id } | Sort-Object)
            if ($receipts.Count -ne $allRuns.Count -or (Compare-Object $expectedIds $actualIds)) {
                throw 'Contract worker inventory changed: missing, duplicate or unknown run ID'
            }
            foreach ($phase in $phaseNames) {
                $items = @($receipts | Where-Object { $_.Phase -eq $phase })
                $bad = @($items | Where-Object { -not $_.Ok })
                foreach ($item in $items) {
                    [IO.File]::AppendAllText($log, "=== $phase/$($item.Label) ($($item.Code), $(( $item.Finished - $item.Started ).ToString('F2')) s)$nl$($item.Text)$nl", $utf8)
                }
                $status = if ($bad.Count) { $failed++; 'FAIL' } else { 'PASS' }
                $detail = if ($bad.Count) { '; failed: ' + (($bad | ForEach-Object { $_.Label }) -join ', ') } else { '' }
                $first = ($items | Measure-Object -Property Started -Minimum).Minimum
                $last = ($items | Measure-Object -Property Finished -Maximum).Maximum
                $line = "{0} {1}: {2} runs, {3:F1} s{4}" -f $status, $phase, $items.Count, ($last - $first), $detail
                $summary.Add($line); Write-Output $line
            }
        } else {
            foreach ($phase in $phaseNames) { Contract $phase $phases[$phase] }
        }
    } finally {
        if ($Slot -and $suiteSlotHeld) { Exit-CheckSlot $Slot $Owner; $suiteSlotHeld = $false }
    }
    $finalChecks = @()
    if ($chunkCacheActive) {
        $finalChecks += @{ Phase = 'compiled source integrity'; Label = 'unchanged source SHA-256'; Exe = $Python;
            Args = @('tools/check_chunk_cache.py', 'verify', $chunkDirectory) }
    }
    $finalChecks += @{ Phase = 'final freshness'; Label = 'unchanged product/projection inputs'; Exe = $Python;
        Args = @('tools/menu_schema_coverage.py', '--check') }
    $finalChecks += @{ Phase = 'final freshness'; Label = 'committed coverage receipt'; Exe = $Python;
        Args = @('tools/menu_schema_coverage.py', '--check-receipt') }
    Invoke-FinalChecks $finalChecks
    if ($suiteSlotHeld) { Exit-CheckSlot $Slot $Owner; $suiteSlotHeld = $false }
    $slotTime += $suiteTime.Elapsed.TotalSeconds
} finally {
    try { if ($suiteSlotHeld) { Exit-CheckSlot $Slot $Owner } }
    finally {
        $env:LUA_INIT = $originalLuaInit
        $env:MSUF_CHECK_CHUNKS = $originalChunkDirectory
        if ($chunkDirectory -and (Test-Path -LiteralPath $chunkDirectory)) {
            foreach ($name in @("sources.bin", "index.lua", "chunks.bin", "manifest.json")) {
                $file = Join-Path $chunkDirectory $name
                if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
            }
            [IO.Directory]::Delete($chunkDirectory)
        }
        Pop-Location
        $env:PATH = $oldPath
    }
}
# The budget measures the development machine; a reproducible CI
# runner has other hardware, so it reports the time without gating on it.
# Sized for the 8.0 suite (1,366 runs; a quiet run took 503 s in the slot, 520 s in all), with about 20 percent headroom.
if (-not $Reproducible -and $slotTime -ge 600) { $failed++; Write-Output "FAIL time budget: must be under 600 s inside the Lua slot" }
if (-not $Reproducible -and $wall.Elapsed.TotalSeconds -ge 630) { $failed++; Write-Output "FAIL complete time budget: must be under 630 s including preparation and all checks" }
$final = "release-check: {0} failed; {1:F1} s contract slots; {2:F1} s projection preparation; {3:F1} s elapsed; log {4}" -f $failed, $slotTime, $projectionTime, $wall.Elapsed.TotalSeconds, $log
[IO.File]::AppendAllText($log, ($summary -join $nl) + "$nl$final$nl", $utf8)
Write-Output $final
if ($failed) { exit 1 }
exit 0
