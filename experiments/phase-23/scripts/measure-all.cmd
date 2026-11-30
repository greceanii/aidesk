@echo off
rem Phase 23: every measurement profile, one process each, in order. Takes
rem about 20 minutes. Before it: the Surface on its charger, the "Balanced"
rem power mode, other apps closed, 5 minutes after logging in. Do not touch
rem the keyboard or mouse while it runs. The reports land next to
rem AIDeskSpike.exe as measure-*.txt and are copied to raw\. The exit code is
rem 1 when any profile failed (the names are printed at the end), else 0.
rem   measure-all.cmd           all profiles; each one that runs sessions on both ConPTY sources
rem   measure-all.cmd empty     only the empty window (the first gate, 23.4)
rem   measure-all.cmd render    the empty window, then the stream in each render mode (23.8)
rem   measure-all.cmd shells    each shell, built-in ConPTY and the package (23.9, about 8 minutes)
rem   measure-all.cmd keys      the key matrix on both ConPTY sources, as win32-input-mode and as VT (23.10, about 2 minutes)
rem   measure-all.cmd cli-modes "<folder>"   Claude Code and Codex in a folder they already trust: the modes they ask for (23.10)
rem   measure-all.cmd signals ["<folder>"]   terminal signals on both ConPTY sources: fixture, shells, and the CLIs' start screen with a folder (23.11)
rem   measure-all.cmd cli [claude^|codex]        Claude Code and Codex in the fixture folder, start screens only, no model request (23.12)
rem   measure-all.cmd cli paid [claude^|codex]   the same plus one short prompt per provider and a resume: only after the user's yes (23.12)
rem   measure-all.cmd hooks     the event transport: two sessions of fixture hooks, 20 at once, the app closed, the pipe's protections (23.13, about 1 minute)
setlocal
cd /d "%~dp0"
if not exist AIDeskSpike.exe (echo AIDeskSpike.exe is not in %~dp0 & exit /b 1)
if not exist raw mkdir raw
if /i "%~1"=="shells" goto shells
if /i "%~1"=="keys" goto keys
if /i "%~1"=="cli-modes" goto climodes
if /i "%~1"=="signals" goto signals
if /i "%~1"=="cli" goto cli
if /i "%~1"=="hooks" goto hooks
call :run empty --measure empty --seconds 60
if /i "%~1"=="empty" goto done
if /i "%~1"=="render" goto render
call :run store --measure store
call :run hidden10 --measure hidden --sessions 10 --seconds 60
call :run hidden30 --measure hidden --sessions 30 --seconds 60
call :run hidden10-package --measure hidden --sessions 10 --seconds 60 --conpty package
call :run hidden30-package --measure hidden --sessions 30 --seconds 60 --conpty package
rem The package is the product's source (phase 24): every profile with sessions
rem runs on it too, so no gate number stands for the built-in one alone.
call :run stream --measure stream --seconds 30
call :run stream-package --measure stream --seconds 30 --conpty package
call :run switch --measure switch
call :run switch-package --measure switch --conpty package
call :run cycles --measure cycles
call :run cycles-package --measure cycles --conpty package
call :run burst --measure burst
call :run burst-package --measure burst --conpty package
call :run shells --measure shells
call :run shells-package --measure shells --conpty package
call :run hooks --measure hooks
call :run hooks-package --measure hooks --conpty package
goto done
:shells
rem cmd, Windows PowerShell, PowerShell 7 if installed, Git Bash: no typing while it runs.
call :run shells --measure shells
call :run shells-package --measure shells --conpty package
goto done
:signals
rem No typing while it runs: Git Bash gets a typed emoji.
if "%~2"=="" (
  call :run signals --measure signals
  call :run signals-package --measure signals --conpty package
) else (
  call :run signals --measure signals --cli-folder %2
  call :run signals-package --measure signals --cli-folder %2 --conpty package
)
goto done
:cli
rem The package ConPTY (the user's choice in 23.10). No typing while it runs.
set "MODE=free"
set "WHO=%~2"
if /i "%~2"=="paid" (set "MODE=paid" & set "WHO=%~3")
set "EXTRA="
if /i "%MODE%"=="paid" set "EXTRA=--paid"
if not "%WHO%"=="" set "EXTRA=%EXTRA% --provider %WHO%"
call :run cli-%MODE% --measure cli --conpty package %EXTRA%
goto done
:hooks
rem No typing while it runs. Connects to its own pipes over \\<this machine>\pipe\ once, to see remote clients refused.
call :run hooks --measure hooks
goto done
:keys
rem No typing while it runs: the keys go to the fixture's console.
call :run keys --measure keys
call :run keys-package --measure keys --conpty package
call :run keys-vt --measure keys --keys vt
call :run keys-vt-package --measure keys --keys vt --conpty package
goto done
:climodes
if "%~2"=="" (echo measure-all.cmd cli-modes needs the folder & exit /b 1)
rem Each CLI starts twice per source and is left with Ctrl+C twice; no prompt is typed.
call :run cli-modes --measure cli-modes --cli-folder %2
call :run cli-modes-package --measure cli-modes --cli-folder %2 --conpty package
goto done
:render
rem The Mac's load first (a ticker of 810 B/s shown), then the heavy one (200 KB/s).
call :run stream-direct --measure stream --seconds 30 --render direct
call :run stream-rows --measure stream --seconds 30 --render rows
call :run fast-direct --measure stream --seconds 30 --render direct --profiles fixture-fast
call :run fast-rows --measure stream --seconds 30 --render rows --profiles fixture-fast
call :run fast-direct-30fps --measure stream --seconds 30 --render direct --fps 30 --profiles fixture-fast
:done
move /y measure-*.txt raw\ >nul
if defined FAILED (
  echo Done, FAILED:%FAILED%. The reports are in %~dp0raw
  endlocal
  exit /b 1
)
echo Done. The reports are in %~dp0raw
endlocal
exit /b 0

:run
set "NAME=%~1"
rem Every argument after the name: %1..%9 alone dropped the tenth (23.8).
set "ARGS="
:collect
shift
if "%~1"=="" goto launch
set "ARGS=%ARGS% %1"
goto collect
:launch
echo [%TIME%] %NAME% ...
start "" /wait AIDeskSpike.exe%ARGS%
if errorlevel 1 (
  echo [%TIME%] %NAME% FAILED, exit code %ERRORLEVEL%: a FAIL line, checks_failed, or the "error" line of its report
  set "FAILED=%FAILED% %NAME%"
)
rem Not "timeout": it refuses to run without a console of its own, and in Git
rem Bash it is coreutils' timeout.
ping -n 6 127.0.0.1 >nul
exit /b 0
