# Fetches libghostty-vt as vendor.json pins it: the project's own Windows
# x86_64 release, checked against the recorded SHA-256 before it is unpacked.
# Result: third_party/ghostty-vt/{bin,include,lib,LICENSE}. Never a third
# party's binary (phase 23, step 23.8).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$vendor = (Get-Content (Join-Path $root 'vendor.json') -Raw | ConvertFrom-Json).'ghostty-vt'
$target = Join-Path $root 'third_party/ghostty-vt'
$dll = Join-Path $target 'bin/ghostty-vt.dll'
$stamp = Join-Path $target '.sha256'

if ((Test-Path $dll) -and (Test-Path $stamp) -and ((Get-Content $stamp -Raw).Trim() -eq $vendor.sha256)) {
    Write-Host "libghostty-vt $($vendor.version) is already here"
    return
}

$download = Join-Path ([IO.Path]::GetTempPath()) "ghostty-vt-$($vendor.version)-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $download | Out-Null
try {
    $zip = Join-Path $download 'vt.zip'
    Write-Host "Downloading $($vendor.url)"
    Invoke-WebRequest -Uri $vendor.url -OutFile $zip -UseBasicParsing
    $hash = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
    if ($hash -ne $vendor.sha256) {
        throw "libghostty-vt: SHA-256 $hash, vendor.json expects $($vendor.sha256)"
    }
    Write-Host "SHA-256 matches vendor.json: $hash"
    $unpacked = Join-Path $download 'x'
    Expand-Archive -Path $zip -DestinationPath $unpacked
    $top = Get-ChildItem $unpacked -Directory | Select-Object -First 1
    if (Test-Path $target) { Remove-Item -Recurse -Force $target }
    New-Item -ItemType Directory -Path $target | Out-Null
    Get-ChildItem $top.FullName | Move-Item -Destination $target
    if (-not (Test-Path $dll)) { throw "libghostty-vt: bin/ghostty-vt.dll is not in the archive" }
    Set-Content -Path $stamp -Value $vendor.sha256 -NoNewline
    Write-Host "libghostty-vt $($vendor.version) ($($vendor.tag), $($vendor.commit)) in $target"
}
finally {
    Remove-Item -Recurse -Force $download -ErrorAction SilentlyContinue
}
