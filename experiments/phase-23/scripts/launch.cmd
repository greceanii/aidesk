@echo off
rem Phase 23.14: the launch environment. The app reports how it was started and
rem what it inherited (PATH against the registry, the folders, where claude and
rem codex are found), then starts both CLIs' start screens in the fixture folder
rem with that environment, no model request. About 2 minutes each. Do not touch
rem the keyboard or mouse while it runs. The reports go to raw\.
rem   launch.cmd explorer         Explorer starts the app, as a double click does (explorer.exe AIDeskSpike.exe)
rem   launch.cmd terminal         this console starts the app, as measure-all.cmd does
rem   launch.cmd prepare ^<tag^>    only leaves the arguments in launch-check.txt; then start AIDeskSpike.exe
rem                               by hand (double click, Win+R, the Start menu) and run "launch.cmd collect"
rem Explorer and the Run dialog pass no arguments: the app takes them once from
rem launch-check.txt next to it and deletes the file.
setlocal
cd /d "%~dp0"
if not exist AIDeskSpike.exe (echo AIDeskSpike.exe is not in %~dp0 & exit /b 1)
if not exist raw mkdir raw
if /i "%~1"=="terminal" goto terminal
if /i "%~1"=="explorer" goto explorer
if /i "%~1"=="prepare" goto prepare
if /i "%~1"=="collect" goto collect
echo launch.cmd explorer ^| terminal ^| prepare ^<tag^> ^| collect
exit /b 1

:terminal
echo [%TIME%] launch terminal ...
start "" /wait AIDeskSpike.exe --measure launch --tag terminal --conpty package
goto collect

:explorer
echo [%TIME%] launch explorer ...
>launch-check.txt echo --measure launch --tag explorer --conpty package
explorer.exe "%~dp0AIDeskSpike.exe"
rem explorer.exe returns at once: wait until the app has started and ended (5 minutes at most).
ping -n 11 127.0.0.1 >nul
set /a WAITED=0
:wait
tasklist /fi "imagename eq AIDeskSpike.exe" 2>nul | find /i "AIDeskSpike.exe" >nul || goto collect
set /a WAITED+=5
if %WAITED% geq 300 (echo [%TIME%] still running after 5 minutes & goto collect)
ping -n 6 127.0.0.1 >nul
goto wait

:prepare
if "%~2"=="" (echo launch.cmd prepare needs a tag: letters only, such as startmenu & exit /b 1)
>launch-check.txt echo --measure launch --tag %~2 --conpty package
echo Now start AIDeskSpike.exe from here the "%~2" way, without arguments. When its window has closed, run: launch.cmd collect
exit /b 0

:collect
if exist launch-check.txt (echo [%TIME%] launch-check.txt is still here: the app did not take it & del launch-check.txt)
if exist measure-launch-*.txt (move /y measure-launch-*.txt raw\ >nul & echo Done. The reports are in %~dp0raw) else (echo [%TIME%] no measure-launch report)
endlocal
exit /b 0
