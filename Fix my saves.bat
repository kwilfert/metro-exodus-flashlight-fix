@echo off
title Metro Exodus power fix
if not exist "%~dp0metro_power_fix.ps1" (
  echo Please extract the whole ZIP first, then run this file again.
  pause
  exit /b 1
)
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0metro_power_fix.ps1" %1
set result=%errorlevel%
echo.
pause
exit /b %result%
