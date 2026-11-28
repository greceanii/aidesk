@echo off
rem Phase 23, step 23.1: what this machine is, read only. Writes
rem raw\env-<computer>.txt next to this script. Changes nothing.
setlocal
rem UTF-8 for this console while the script runs (localized names come out
rem garbled in code page 437); the old code page is put back at the end.
for /f "tokens=2 delims=:" %%c in ('chcp') do set "OLDCP=%%c"
set "OLDCP=%OLDCP: =%"
set "OLDCP=%OLDCP:.=%"
chcp 65001 >nul
set "OUT=%~dp0raw"
if not exist "%OUT%" mkdir "%OUT%"
set "FILE=%OUT%\env-%COMPUTERNAME%.txt"
> "%FILE%" echo == collected %DATE% %TIME%
>> "%FILE%" ver
>> "%FILE%" echo == system
systeminfo | findstr /b /c:"OS Name" /c:"OS Version" /c:"System Manufacturer" /c:"System Model" /c:"Processor" /c:"Total Physical Memory" /c:"System Locale" /c:"Input Locale" >> "%FILE%"
>> "%FILE%" echo == processor
powershell -NoProfile -Command "Get-CimInstance Win32_Processor | Format-List Name,NumberOfCores,NumberOfLogicalProcessors" >> "%FILE%" 2>&1
>> "%FILE%" echo == display
powershell -NoProfile -Command "Get-CimInstance Win32_VideoController | Format-List Name,DriverVersion,CurrentHorizontalResolution,CurrentVerticalResolution" >> "%FILE%" 2>&1
>> "%FILE%" echo == display scale
reg query "HKCU\Control Panel\Desktop\WindowMetrics" /v AppliedDPI >> "%FILE%" 2>&1
>> "%FILE%" echo == power plan
powercfg /getactivescheme >> "%FILE%" 2>&1
rem powercfg ends without a newline.
>> "%FILE%" echo.
>> "%FILE%" echo == battery
powershell -NoProfile -Command "Get-CimInstance Win32_Battery | Format-List BatteryStatus,EstimatedChargeRemaining" >> "%FILE%" 2>&1
>> "%FILE%" echo == tools
for %%t in (git node npm claude codex pwsh powershell bash wsl wt) do (
  >> "%FILE%" echo -- %%t
  where %%t >> "%FILE%" 2>&1
)
>> "%FILE%" echo == versions
git --version >> "%FILE%" 2>&1
node --version >> "%FILE%" 2>&1
rem npm installs .cmd shims: without "call" the batch would end inside them.
where claude >nul 2>&1 && (call claude --version >> "%FILE%" 2>&1)
where codex >nul 2>&1 && (call codex --version >> "%FILE%" 2>&1)
powershell -NoProfile -Command "$PSVersionTable.PSVersion.ToString()" >> "%FILE%" 2>&1
>> "%FILE%" echo == Visual C++ runtime x64
reg query "HKLM\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\X64" /v Version >> "%FILE%" 2>&1
>> "%FILE%" echo == Windows Terminal
reg query "HKCU\Console\%%%%Startup" /v DelegationTerminal >> "%FILE%" 2>&1
>> "%FILE%" echo == code page before the script
>> "%FILE%" echo %OLDCP%
>> "%FILE%" echo == the repository
if exist "C:\Sites\aidesk\.git" (git -C C:\Sites\aidesk --no-optional-locks log -1 --format="%%H %%s" >> "%FILE%" 2>&1) else (>> "%FILE%" echo C:\Sites\aidesk is missing)
chcp %OLDCP% >nul
echo Written: %FILE%
endlocal
