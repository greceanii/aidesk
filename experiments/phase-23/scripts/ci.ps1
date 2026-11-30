# The windows-spike workflow's one build step (also runs on a Windows machine
# with the .NET SDK of global.json). It fetches libghostty-vt, runs the core
# tests, publishes the spike and puts everything for the Surface into
# out/artifact/:
#   aot/    the Native AOT build: AIDeskSpike.exe, aidesk-hook.exe,
#           aidesk-fixture.exe, the cmd scripts, README.md
#   jit/    the same window without AOT (only with -Variants aot+jit)
#   ready-xamltoolkit/, ready-easy/
#           step 23.7, when they build, each with its own aidesk-fixture.exe;
#           outside aot/ so that the app's size on disk is the app's
#   logs/   test output, the 23.7 build logs, build-info.txt
param(
    [ValidateSet('aot', 'aot+jit')]
    [string]$Variants = 'aot'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root
$out = Join-Path $root 'out'
$artifact = Join-Path $out 'artifact'
$logs = Join-Path $artifact 'logs'
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
New-Item -ItemType Directory -Path $logs | Out-Null
$info = [System.Collections.Generic.List[string]]::new()
$clock = [Diagnostics.Stopwatch]::StartNew()

function Native([string]$name, [scriptblock]$command) {
    Write-Host "::group::$name"
    $started = $clock.Elapsed
    & $command
    $code = $LASTEXITCODE
    Write-Host "::endgroup::"
    $info.Add("$name = exit $code, $([int]($clock.Elapsed - $started).TotalSeconds) s")
    if ($code -ne 0) { throw "$name failed with exit code $code" }
}

function FolderSize([string]$folder) {
    $files = Get-ChildItem $folder -Recurse -File
    "{0:N1} MB in {1} files" -f (($files | Measure-Object Length -Sum).Sum / 1MB), $files.Count
}

$info.Add("commit = $(git rev-parse HEAD)")
$info.Add("runner = $([Environment]::OSVersion.VersionString), $env:RUNNER_OS $env:ImageOS $env:ImageVersion")
$info.Add("dotnet = $(dotnet --version)")
$info.Add("variants = $Variants")

& (Join-Path $PSScriptRoot 'fetch-ghostty-vt.ps1')
$info.Add("ghostty-vt = $((Get-Content (Join-Path $root 'vendor.json') -Raw | ConvertFrom-Json).'ghostty-vt'.sha256)")

Native 'core tests' {
    dotnet run --project tests/Core.Tests -c Release 2>&1 | Tee-Object -FilePath (Join-Path $logs 'tests.txt')
}

$aot = Join-Path $artifact 'aot'
$common = @('-c', 'Release', '-r', 'win-x64', '-p:Platform=x64', '--nologo')
Native 'publish hook (AOT)' { dotnet publish src/Hook @common -o $aot 2>&1 | Tee-Object -FilePath (Join-Path $logs 'publish-hook.txt') }
Native 'publish fixture (AOT)' { dotnet publish src/Fixture @common -o $aot 2>&1 | Tee-Object -FilePath (Join-Path $logs 'publish-fixture.txt') }
Native 'publish app (AOT)' { dotnet publish src/App @common -o $aot 2>&1 | Tee-Object -FilePath (Join-Path $logs 'publish-app-aot.txt') }
$info.Add("aot size = $(FolderSize $aot)")
$info.Add("aot AIDeskSpike.exe = $((Get-Item (Join-Path $aot 'AIDeskSpike.exe')).Length) bytes")
$info.Add("aot trim/AOT warnings (app) = $((Select-String -Path (Join-Path $logs 'publish-app-aot.txt') -Pattern 'warning IL[0-9]+' | Measure-Object).Count)")

if ($Variants -eq 'aot+jit') {
    $jit = Join-Path $artifact 'jit'
    Native 'publish app (no AOT)' { dotnet publish src/App @common -p:SpikeAot=false -o $jit 2>&1 | Tee-Object -FilePath (Join-Path $logs 'publish-app-jit.txt') }
    Copy-Item (Join-Path $aot 'aidesk-hook.exe'), (Join-Path $aot 'aidesk-fixture.exe') $jit
    $info.Add("jit size = $(FolderSize $jit)")
}

# Step 23.7: the ready-made controls. A failed build is a result, not a failed run.
foreach ($probe in @(@{ Name = 'xamltoolkit'; Project = 'src/Ready.XamlToolkit' }, @{ Name = 'easy'; Project = 'src/Ready.Easy' })) {
    $log = Join-Path $logs "ready-$($probe.Name)-build.txt"
    $folder = Join-Path $artifact "ready-$($probe.Name)"
    $started = $clock.Elapsed
    dotnet publish $probe.Project @common -o $folder 2>&1 | Out-File -FilePath $log -Encoding utf8
    $code = $LASTEXITCODE
    $warnings = (Select-String -Path $log -Pattern 'warning IL[0-9]+' | Measure-Object).Count
    $errors = (Select-String -Path $log -Pattern ' error ' | Measure-Object).Count
    $line = "ready-$($probe.Name) = exit $code, $warnings IL warnings, $errors error lines, $([int]($clock.Elapsed - $started).TotalSeconds) s"
    if ($code -eq 0) {
        $line += ", $(FolderSize $folder)"
        Copy-Item (Join-Path $aot 'aidesk-fixture.exe') $folder
    }
    elseif (Test-Path $folder) { Remove-Item -Recurse -Force $folder }
    $info.Add($line)
    Write-Host $line
}

Copy-Item (Join-Path $root 'README.md') $aot
Copy-Item (Join-Path $PSScriptRoot '*.cmd'), (Join-Path $PSScriptRoot 'tree-check.ps1') $aot
if (Test-Path (Join-Path $artifact 'jit')) { Copy-Item (Join-Path $PSScriptRoot '*.cmd') (Join-Path $artifact 'jit') }

$info.Add("total = $([int]$clock.Elapsed.TotalSeconds) s")
$info | Set-Content -Path (Join-Path $logs 'build-info.txt')
$info | ForEach-Object { Write-Host $_ }
