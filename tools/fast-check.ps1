param(
    [string]$Owner = 'fast-check', [string]$Lua, [string]$Luac, [string]$Python,
    [string]$Slot = $env:MSUF_LUA_SLOT, [string]$LogDirectory,
    [switch]$InheritedSlot,
    [int]$Workers = 6,
    [switch]$Serial
)
# Portable safety net; release-check is the CI entry point and owns the full inventory.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'check-common.ps1')
Initialize-CheckTools $Lua $Luac $Python
if (-not $LogDirectory) { $LogDirectory = Join-Path $root 'dist/checks' }
[void][IO.Directory]::CreateDirectory($LogDirectory)
$log = Join-Path $LogDirectory ("fast-check-{0}.log" -f ($Owner -replace '[^a-zA-Z0-9_-]', '_'))
$utf8 = New-Object Text.UTF8Encoding($false)
$revision = Get-CheckRevision $root
[IO.File]::WriteAllText($log, "fast-check $Owner; $revision`n", $utf8)
Write-Output $revision
$passed = 0
$fail = 0
function Record-StepResult([string]$Name, [int]$Code, [string]$Output) {
    if ($Code -ne 0) { $script:fail++; Write-Output "FAIL $Name" }
    else { $script:passed++ }
    [IO.File]::AppendAllText($log, "=== $Name ($Code)`n$Output`n", $utf8)
}
# Internal release worker mode: its worker already owns the same slot. All
# standalone invocations still acquire/release their own slot normally.
if (-not $InheritedSlot) { Enter-CheckSlot $Slot $Owner }
$start = Get-Date
Push-Location $root
try {
    $steps = New-Object 'System.Collections.Generic.List[object]'
    $steps.Add([pscustomobject]@{ Name = 'syntax and load order'; Exe = $Python; Args = @('tools/check_ready.py', '--root', $root, '--luac', $Luac) })
    $inventory = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'release-test-inventory.json') -Raw | ConvertFrom-Json
    foreach ($entry in @($inventory.runs | Where-Object { $_.phase -eq 'fast' })) {
        $flavors = if ($entry.clients) { @($entry.clients) } else { @('') }
        foreach ($flavor in $flavors) {
            $testArgs = @((Join-Path $root $entry.test), "$root/")
            if ($flavor) { $testArgs += $flavor }
            $steps.Add([pscustomobject]@{ Name = "$($entry.test):$flavor"; Exe = $Lua; Args = $testArgs })
        }
    }
    $steps.Add([pscustomobject]@{ Name = 'ratchet'; Exe = $Python; Args = @('tools/quality_ratchet.py', '--check', '--luac', $Luac) })

    # Stay serial inside release-check (-InheritedSlot) or external schedulers (-Slot).
    $workerCount = if ($Serial -or $InheritedSlot -or $Slot -or $Workers -le 1) { 1 } else {
        [Math]::Min($Workers, [Math]::Max(1, [Math]::Min($steps.Count, [Environment]::ProcessorCount)))
    }
    if ($workerCount -le 1) {
        foreach ($step in $steps) {
            $previous = $ErrorActionPreference
            $ErrorActionPreference = 'Continue'
            try { $output = & $step.Exe @($step.Args) 2>&1 | Out-String; $code = $LASTEXITCODE }
            finally { $ErrorActionPreference = $previous }
            Record-StepResult $step.Name $code $output
        }
    } else {
        $pool = [RunspaceFactory]::CreateRunspacePool(1, $workerCount)
        $pool.Open()
        $handles = New-Object 'System.Collections.Generic.List[object]'
        try {
            $scriptBody = {
                param($WorkDir, $Exe, $ArgList)
                Set-Location -LiteralPath $WorkDir
                $ErrorActionPreference = 'Continue'
                $LASTEXITCODE = 1
                $out = & $Exe @ArgList 2>&1 | Out-String
                [pscustomobject]@{ Code = [int]$LASTEXITCODE; Output = $out }
            }
            foreach ($step in $steps) {
                $ps = [PowerShell]::Create()
                $ps.RunspacePool = $pool
                [void]$ps.AddScript($scriptBody).AddArgument($root).AddArgument($step.Exe).AddArgument([string[]]$step.Args)
                $handles.Add([pscustomobject]@{ Step = $step; PowerShell = $ps; Async = $ps.BeginInvoke() })
            }
            foreach ($h in $handles) {
                $res = $h.PowerShell.EndInvoke($h.Async)
                $row = if ($res -and $res.Count -gt 0) { $res[$res.Count - 1] } else { [pscustomobject]@{ Code = 1; Output = 'Missing fast-check worker result' } }
                Record-StepResult $h.Step.Name $row.Code $row.Output
            }
        } finally {
            foreach ($h in $handles) { $h.PowerShell.Dispose() }
            $pool.Close()
            $pool.Dispose()
        }
    }
} finally { Pop-Location; if (-not $InheritedSlot) { Exit-CheckSlot $Slot $Owner } }
"PASS $passed fast checks"
"fast-check: $fail failed, {0:N0} s, details in $log" -f ((Get-Date) - $start).TotalSeconds
exit $fail
