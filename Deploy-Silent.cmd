@echo off
setlocal
set "MSI=%~dp0usbip-client-1.0.3-ltsc2019-x64.msi"
if not exist "%MSI%" (echo MSI not found & exit /b 2)
msiexec.exe /i "%MSI%" /qn /norestart INSTALL_AUTOSTART=1 INSTALL_DESKTOP=1 INSTALL_STARTMENU=1 /L*v "%TEMP%\usbip-client-install.log"
set "rc=%errorlevel%"
echo MSI exit code: %rc%
exit /b %rc%
