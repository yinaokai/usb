# USBIP-Client (usbip-client)

Cross-platform system-tray USB/IP client for the ESP32-S3 USB/IP server. Right-click the tray
icon to see the servers found on the LAN (checked = attached; click to attach/detach), with
**Refresh**, a divider and **Exit** at the bottom.

- Discovery: scans the local /24 for port 3240, plus extra hosts listed one per line in
  `servers.txt` (`%APPDATA%\usbip-client\` on Windows, `~/.config/usbip-client/` on Linux).
- Windows: calls `usbip.exe` from the bundled usbip-win2 install (BSD-2 licensed).
- Linux: uses the kernel `vhci_hcd` sysfs interface directly; privileged step runs via `pkexec`.

## usbip-win2 reference

The Windows attach backend uses [usbip-win2](https://github.com/vadimgrn/usbip-win2) (BSD-2-Clause).
This LTSC 2019 candidate pins the upstream attestation-signed v.0.9.7.2 release,
which documents Windows 10 x64 1809 (build 17763) as its minimum. `build.ps1` downloads
that exact release installer and embeds it in the MSI. See `LTSC2019-说明.md` for Chinese instructions.

## Build

    cargo build --release

Linux build deps: `libgtk-3-dev libayatana-appindicator3-dev libxdo-dev`.

## Packaging

Two self-contained build scripts, one per OS — each builds the app and its installer in one go:

- Windows: `powershell -ExecutionPolicy Bypass -File .\build.ps1` → `dist\usbip-client.exe` and
  `dist\usbip-client-<ver>-ltsc2019-x64.msi` (WiX 3 is auto-downloaded to `tools\wix3`). One UAC prompt
  installs the app, the usbip-win2 driver and autostart.
- Linux: `./build.sh` → `dist/usbip-client` and `dist/usbip-client_<ver>_amd64.deb`
  (auto-installs `cargo-deb` if missing; errors out with the exact `apt install` line if the
  GTK/appindicator dev headers aren't present). Packages add XDG autostart and load `vhci-hcd` at
  boot. For an `.rpm` instead: `cargo install cargo-generate-rpm && cargo generate-rpm`.

## Status / not yet verified

Original project reported successful Windows and MSI builds. This modified candidate has not been
compiled or run on Windows. Actual v.0.9.7.2 `port` output, installer component selection,
attach/detach, driver loading and reboot behavior must be verified on a test machine.


### LTSC 2019 integrated build
See `部署说明.md` for the 1.0.3 packaging and pilot instructions. This is an unofficial, untested source build candidate.
