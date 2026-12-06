@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
set "rc=%errorlevel%"
echo Build exit code: %rc%
pause
exit /b %rc%
