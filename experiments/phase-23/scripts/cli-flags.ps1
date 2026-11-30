# Phase 23, step 23.12, the free part: what the installed Windows Claude Code
# and Codex accept, without a model request.
#   powershell -NoProfile -ExecutionPolicy Bypass -File cli-flags.ps1
# Prints the versions, the flags 23.12 names from --help, and asks
# `codex app-server` (initialize + hooks/list, no model request) for the
# trust keys and hashes of the spike's per-launch hooks. The global CLI files
# are hashed before and after; nothing is written to them by this script.
# The user's name and profile path are replaced in everything printed.

$ErrorActionPreference = 'Continue'
$home_ = $env:USERPROFILE
$user = $env:USERNAME
function Clean([string]$text) {
    if (-not $text) { return $text }
    $text = $text -ireplace [regex]::Escape($home_), '%USERPROFILE%'
    if ($user) { $text = $text -ireplace [regex]::Escape($user), '<user>' }
    return $text
}
function Hashes {
    foreach ($f in "$home_\.claude.json", "$home_\.claude\settings.json", "$home_\.claude\settings.local.json", "$home_\.codex\config.toml", "$home_\.codex\hooks.json") {
        if (Test-Path $f) { "{0} {1}" -f (Clean $f), (Get-FileHash $f -Algorithm SHA256).Hash.Substring(0, 16).ToLower() }
        else { "{0} missing" -f (Clean $f) }
    }
}
function Section([string]$name) { ""; "== $name" }
function HelpLines([string]$exe, [string[]]$arguments, [string]$pattern) {
    $out = & $exe @arguments 2>&1 | Out-String
    ($out -split "`r?`n") | Where-Object { $_ -match $pattern } | ForEach-Object { Clean $_.TrimEnd() }
}

Section 'hashes before'
$before = Hashes
$before

Section 'paths'
foreach ($name in 'claude', 'codex') {
    Get-Command $name -All -ErrorAction SilentlyContinue | ForEach-Object { "{0}: {1} ({2})" -f $name, (Clean $_.Source), $_.CommandType }
}
$claude = (Get-Command claude -ErrorAction SilentlyContinue).Source
$codex = (Get-Command codex -ErrorAction SilentlyContinue).Source
# What the npm shims start: the real executable behind them.
foreach ($shim in $claude, $codex) {
    if ($shim -and $shim -match '\.(cmd|ps1)$') {
        Section "shim $(Split-Path $shim -Leaf)"
        Get-Content $shim | Where-Object { $_ -match '\.(exe|js|cjs|mjs)' } | ForEach-Object { Clean $_.Trim() }
    }
}
$npm = Join-Path (Split-Path $claude) 'node_modules'
foreach ($pattern in '@anthropic-ai\claude-code\*.exe', '@anthropic-ai\claude-code\bin\*', '@openai\codex\bin\*', '@openai\codex\node_modules\@openai\*\vendor\*\codex\*.exe', '@openai\codex-win32-x64\vendor\*\codex\*.exe') {
    Get-ChildItem (Join-Path $npm $pattern) -ErrorAction SilentlyContinue | ForEach-Object { "found: {0} {1} bytes" -f (Clean $_.FullName), $_.Length }
}

Section 'versions'
"claude " + ((& claude --version 2>&1 | Out-String).Trim())
"codex " + ((& codex --version 2>&1 | Out-String).Trim())

Section 'claude --help (the flags 23.12 names)'
HelpLines claude '--help' '--session-id|--resume|--continue|--settings|--setting-sources|--fork-session|--permission-mode|-p, --print'

Section 'codex --help'
HelpLines codex '--help' '^\s+(resume|exec|app-server|sandbox|-c|--config|-C|--cd|-s|--sandbox|-a|--ask-for-approval|--dangerously)'
Section 'codex resume --help'
HelpLines codex 'resume', '--help' '^\s+(\[|-|--)|SESSION'

# The hooks the spike would pass to Codex (the Mac's CodexHookTrust form),
# and what Codex says about their trust.
$events = 'SessionStart', 'UserPromptSubmit', 'PermissionRequest', 'PostToolUse', 'Stop', 'Interrupt', 'SessionEnd'
$hookArgs = @()
foreach ($e in $events) {
    $hookArgs += '-c'
    $hookArgs += "hooks.$e=[{hooks=[{type=`"command`",command=`"\`"%AIDESK_HOOK%\`" codex $e`",timeout=3}]}]"
}
$fixture = Join-Path $env:TEMP 'aidesk-spike\fixture'
New-Item -ItemType Directory -Force $fixture | Out-Null
$requests = @(
    '{"id":1,"method":"initialize","params":{"clientInfo":{"name":"aidesk","version":"1"}}}',
    '{"method":"initialized"}',
    ('{"id":2,"method":"hooks/list","params":{"cwds":[' + (ConvertTo-Json $fixture) + ']}}')
)

# One argument as the C runtime (and Rust, and node) parse a command line.
function Quote([string]$a) {
    if ($a -and $a -notmatch '[\s"]') { return $a }
    $r = '"'; $bs = 0
    foreach ($ch in $a.ToCharArray()) {
        if ($ch -eq '\') { $bs++; continue }
        if ($ch -eq '"') { $r += ('\' * (2 * $bs + 1)) + '"' } else { $r += ('\' * $bs) + $ch }
        $bs = 0
    }
    return $r + ('\' * (2 * $bs)) + '"'
}

# Node runs codex.js itself: no .cmd shim, so no cmd.exe quoting in between.
$codexJs = Join-Path $npm '@openai\codex\bin\codex.js'
$node = Join-Path (Split-Path $codex) 'node.exe'
if (-not (Test-Path $node)) { $node = (Get-Command node -ErrorAction SilentlyContinue).Source }
"node: " + (Clean $node)

Section 'codex app-server --help'
HelpLines $node @($codexJs, 'app-server', '--help') '.'

function Probe([string]$label, [string[]]$extra) {
    Section "codex app-server hooks/list, $label (no model request)"
    $psi = [System.Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $node
    $psi.Arguments = ((@($codexJs, 'app-server') + $extra) | ForEach-Object { Quote $_ }) -join ' '
    $psi.WorkingDirectory = $fixture
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    # Windows PowerShell (.NET Framework) builds StandardInput on
    # Console.InputEncoding inside Start and flushes its preamble at once: a
    # UTF-8 BOM that app-server cannot parse ("expected value at line 1
    # column 1"). So the console's input encoding is BOM-less only for Start,
    # and set back right after it (it is the shared console's code page).
    $oldEncoding = [Console]::InputEncoding
    try {
        [Console]::InputEncoding = [System.Text.UTF8Encoding]::new($false)
        $p = [System.Diagnostics.Process]::Start($psi)
    } finally {
        [Console]::InputEncoding = $oldEncoding
    }
    $errTask = $p.StandardError.ReadToEndAsync()
    $stdin = $p.StandardInput.BaseStream
    foreach ($r in $requests) {
        $bytes = [System.Text.UTF8Encoding]::new($false).GetBytes($r + "`n")
        $stdin.Write($bytes, 0, $bytes.Length)
    }
    $stdin.Flush()
    $answer = $null; $lines = 0
    while ($clock.Elapsed.TotalSeconds -lt 20 -and -not $answer) {
        $lineTask = $p.StandardOutput.ReadLineAsync()
        $left = 20000 - [int]$clock.Elapsed.TotalMilliseconds
        if ($left -le 0 -or -not $lineTask.Wait($left)) { "no more output after {0:0} ms" -f $clock.Elapsed.TotalMilliseconds; break }
        $line = $lineTask.Result
        if ($null -eq $line) { "stdout closed at {0:0} ms" -f $clock.Elapsed.TotalMilliseconds; break }
        $lines++
        "out {0:0} ms: {1}" -f $clock.Elapsed.TotalMilliseconds, (Clean $line.Substring(0, [Math]::Min(300, $line.Length)))
        try { $o = $line | ConvertFrom-Json } catch { continue }
        if ($o.id -eq 2) { $answer = $o }
    }
    if ($answer) { "hooks/list answered in {0:0} ms after {1} lines" -f $clock.Elapsed.TotalMilliseconds, $lines }
    $p.StandardInput.Close()
    if (-not $p.WaitForExit(5000)) { taskkill /T /F /PID $p.Id 2>&1 | Out-Null; "app-server tree killed 5 s after its input closed" } else { "app-server exit $($p.ExitCode)" }
    if ($answer) {
        if ($answer.error) { "error: " + (Clean ($answer.error | ConvertTo-Json -Compress -Depth 6)) }
        foreach ($group in $answer.result.data) {
            foreach ($h in $group.hooks) {
                "{0} | source={1} | event={2} | trusted={3} | hash={4} | command={5}" -f (Clean $h.key), $h.source, $h.eventName, $h.trustStatus, $h.currentHash, (Clean $h.command)
            }
            if ($group.warnings) { "warnings: " + (Clean ($group.warnings | ConvertTo-Json -Compress -Depth 6)) }
            if ($group.errors) { "errors: " + (Clean ($group.errors | ConvertTo-Json -Compress -Depth 6)) }
        }
        $first = @($answer.result.data | ForEach-Object { $_.hooks } | Where-Object { $_ })[0]
        if ($first) { "fields of one hook: " + (($first | Get-Member -MemberType NoteProperty).Name -join ',') }
    } else {
        "no hooks/list answer"
    }
    $stderr = $errTask.Result
    if ($stderr) { "stderr (first 600 chars): " + (Clean $stderr.Substring(0, [Math]::Min(600, $stderr.Length))) }
}

Probe 'without hooks' @()
Probe 'with the spike hooks' $hookArgs

Section 'hashes after'
$after = Hashes
$after
for ($i = 0; $i -lt $before.Count; $i++) { if ($before[$i] -ne $after[$i]) { "CHANGED: " + $after[$i] } }
