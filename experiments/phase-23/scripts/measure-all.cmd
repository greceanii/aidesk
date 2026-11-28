@echo off
rem Phase 23: every measurement profile, one process each, in order. Takes
rem about 20 minutes. Before it: the Surface on its charger, the "Balanced"
rem power mode, other apps closed, 5 minutes after logging in. Do not touch
rem the keyboard or mouse while it runs. The reports land next to
rem AIDeskSpike.exe as measure-*.txt and are copied to raw\.
rem   measure-all.cmd           all profiles
rem   measure-all.cmd empty     only the empty window (the first gate, 23.4)
setlocal
cd /d "%~dp0"
if not exist AIDeskSpike.exe (echo AIDeskSpike.exe is not in %~dp0 & exit /b 1)
if not exist raw mkdir raw
call :run empty --measure empty --seconds 60
if /i "%~1"=="empty" goto done
call :run store --measure store
call :run hidden10 --measure hidden --sessions 10 --seconds 60
call :run hidden30 --measure hidden --sessions 30 --seconds 60
call :run hidden10-package --measure hidden --sessions 10 --seconds 60 --conpty package
call :run hidden30-package --measure hidden --sessions 30 --seconds 60 --conpty package
call :run stream --measure stream --seconds 30
call :run switch --measure switch
call :run cycles --measure cycles
call :run burst --measure burst
call :run hooks --measure hooks
:done
move /y measure-*.txt raw\ >nul
echo Done. The reports are in %~dp0raw
endlocal
exit /b 0

:run
set "NAME=%~1"
shift
echo [%TIME%] %NAME% ...
start "" /wait AIDeskSpike.exe %1 %2 %3 %4 %5 %6 %7 %8 %9
if errorlevel 1 echo [%TIME%] %NAME% FAILED, exit code %ERRORLEVEL%: see the "error" line of its report
rem Not "timeout": it refuses to run without a console of its own, and in Git
rem Bash it is coreutils' timeout.
ping -n 6 127.0.0.1 >nul
exit /b 0
