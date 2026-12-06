@echo off
where pwsh >nul 2>nul
if errorlevel 1 (
  echo Install PowerShell 7 first. See README.md.
  exit /b 1
)
pwsh -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\build-xbox.ps1" %*
exit /b %errorlevel%