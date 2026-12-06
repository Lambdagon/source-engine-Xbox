@echo off
where pwsh >nul 2>nul
if errorlevel 1 goto windows_powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build-xbox.ps1" %*
exit /b %errorlevel%
:windows_powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build-xbox.ps1" %*
exit /b %errorlevel%
