# Phase 23, step 23.6: after the app closes or dies, no host, shell or CLI
# process may remain. Starts AIDeskSpike.exe --measure tree (sessions with
# process trees, see MeasureRunner.Tree), takes the app's process tree, then
# closes the window (-Mode close, as the user would) or kills the app
# (-Mode kill, as a crash would), waits and lists every process of that tree
# that is still alive. Windows PowerShell 5.1; nothing is installed or changed.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tree-check.ps1 -Mode close
#   powershell -NoProfile -ExecutionPolicy Bypass -File tree-check.ps1 -Mode kill -ConPty package
#   ... -Profiles cmd,nested,codex-sandbox
param(
    [ValidateSet('close', 'kill')] [string] $Mode = 'close',
    [ValidateSet('builtin', 'package')] [string] $ConPty = 'builtin',
    [string] $Profiles = 'cmd,powershell,nested,fixture-wait,fixture-stream',
    [int] $Settle = 8
)
$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot 'AIDeskSpike.exe'
$raw = Join-Path $PSScriptRoot 'raw'
if (-not (Test-Path $raw)) { New-Item -ItemType Directory $raw | Out-Null }

function Get-Tree([int] $root) {
    $all = @(Get-CimInstance Win32_Process | Select-Object ProcessId, ParentProcessId, Name, CreationDate, CommandLine)
    $found = @()
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($root)
    while ($queue.Count -gt 0) {
        $parent = $queue.Dequeue()
        foreach ($p in $all) {
            # A child is created after its parent; this skips a reused parent PID.
            if ($p.ParentProcessId -eq $parent -and $p.ProcessId -ne $root -and -not ($found | Where-Object { $_.ProcessId -eq $p.ProcessId })) {
                $found += $p
                $queue.Enqueue([int]$p.ProcessId)
            }
        }
    }
    $found
}

function Test-Alive($p) {
    $now = Get-CimInstance Win32_Process -Filter "ProcessId = $($p.ProcessId)" -ErrorAction SilentlyContinue
    # The same PID and the same creation time: the same process, not a reused PID.
    $null -ne $now -and $now.CreationDate -eq $p.CreationDate
}

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$lines = @("mode = $Mode", "conpty = $ConPty", "profiles = $Profiles", "time = $(Get-Date -Format o)")
$app = Start-Process $exe -ArgumentList "--measure tree --seconds 120 --conpty $ConPty --profiles $Profiles" -PassThru
Start-Sleep -Seconds $Settle
$tree = @(Get-Tree $app.Id)
$lines += "app_pid = $($app.Id)"
$lines += "tree_before = $($tree.Count)"
foreach ($p in $tree) { $lines += "  before: $($p.Name) pid=$($p.ProcessId) parent=$($p.ParentProcessId)" }

$clock = [Diagnostics.Stopwatch]::StartNew()
if ($Mode -eq 'close') {
    $null = $app.CloseMainWindow()
    $exited = $app.WaitForExit(15000)
}
else {
    Stop-Process -Id $app.Id -Force
    $exited = $app.WaitForExit(15000)
}
$lines += "app_exited = $exited after $([int]$clock.Elapsed.TotalMilliseconds) ms"
Start-Sleep -Seconds 3
$left = @($tree | Where-Object { Test-Alive $_ })
$lines += "left_after_3s = $($left.Count)"
foreach ($p in $left) { $lines += "  LEFT: $($p.Name) pid=$($p.ProcessId) parent=$($p.ParentProcessId) cmd=$($p.CommandLine)" }
$lines += "verdict = $(if ($exited -and $left.Count -eq 0) { 'clean' } else { 'NOT CLEAN' })"

$out = Join-Path $raw "tree-check-$Mode-$ConPty-$stamp.txt"
$lines | Set-Content -Encoding UTF8 $out
$lines | ForEach-Object { Write-Output $_ }
Write-Output "report: $out"
