@echo off
rem Phase 23, steps 23.12 and 23.13: SHA-256 of the CLIs' global settings,
rem before and after a real launch, to show AIDesk left them as they were.
rem   hash-cli-configs.cmd before
rem   hash-cli-configs.cmd after
rem Read only. Writes raw\cli-hashes-<label>.txt next to this script.
setlocal enabledelayedexpansion
set "LABEL=%~1"
if "%LABEL%"=="" set "LABEL=now"
set "OUT=%~dp0raw"
if not exist "%OUT%" mkdir "%OUT%"
set "FILE=%OUT%\cli-hashes-%LABEL%.txt"
> "%FILE%" echo == %LABEL% %DATE% %TIME%
for %%f in (
  "%USERPROFILE%\.claude.json"
  "%USERPROFILE%\.claude\settings.json"
  "%USERPROFILE%\.claude\settings.local.json"
  "%USERPROFILE%\.codex\config.toml"
  "%USERPROFILE%\.codex\hooks.json"
) do (
  if exist %%f (
    set "HASH="
    for /f "skip=1 delims=" %%h in ('certutil -hashfile %%f SHA256 ^| findstr /v /c:"CertUtil"') do if not defined HASH set "HASH=%%h"
    >> "%FILE%" echo %%~f !HASH! %%~zf bytes %%~tf
  ) else (
    >> "%FILE%" echo %%~f missing
  )
)
type "%FILE%"
echo Written: %FILE%
endlocal
