# iMacTools v3.0.0 — Complete Native 3uTools Suite for macOS

**100% Pure Apple Swift (`AppKit` + `ImageIO` + `Foundation` + `Darwin` + `UniformTypeIdentifiers`) — Zero External Dependencies.**

Full 9-module 3uTools desktop suite built natively for macOS 14 Sonoma and newer with a compact **960×640** 13-inch MacBook layout, automatic USB hot-plug detection, and WCAG AAA Dark/Light themes.

## Complete 9-Module 3uTools Feature Suite

1. **iDevice Overview**: Auto USB hot-plug detection (`usbmuxd` + `IORegistry` + `SPUSBHostDataType` + `devicectl`), iPhone 7–16e & iPad model catalog, Sales Region (`LL/A`, `ZP/A`, `CH/A`, etc.), Unit Origin (`M`/`F`/`N`/`P`), Serial, UDID, ECID, IMEI, Wi-Fi MAC, CPU, Storage & Battery telemetry.
2. **Verify & Battery**: 3uTools-style 0–100 hardware & battery verification report with one-click **HTML** and **TXT** export.
3. **Apps Manager**: List & search installed User/System apps, install `.ipa`/`.app`, launch apps, and uninstall apps.
4. **Media & Photos**: Filter Photos, Videos, Music, Ringtones, and Books; one-click **Import from iPhone (Image Capture)**, **HEIC → JPG Converter**, and **Ringtone Maker (`.m4r`)**.
5. **Files & Data**: Built-in file browser for exports & device data with Import, New Folder, Reveal in Finder, and Trash.
6. **Smart Flash & IPSW**: Inspect any `.ipsw` firmware (`BuildManifest.plist` iOS version, Build, supported models, and **SHA-256** checksum), Recovery (`0x1281`) / DFU (`0x1227`) monitor, and native Finder Restore launcher.
7. **Backup & Restore**: Create local device snapshots in `~/iMacTools Backups/` and scan full macOS Finder backups in `~/Library/Application Support/MobileSync/Backup/`.
8. **Toolbox (12 Utilities)**: Ringtone Maker (`.m4r`), HEIC → JPG/PNG Converter (`ImageIO`), Photo Compressor (`ImageIO`), AAC Audio Converter (`.m4a`), Virtual Location `.gpx` Generator, Image Capture Photo Import, Finder Sync/Restore, QuickTime USB Screen Mirroring, Reboot iDevice, Crash Logs Viewer, Temp Cache Cleaner, and HTML Verification Export.
9. **Realtime Log**: Live keyword-filtered macOS `usbmuxd` & Apple MobileDevice console log streamer with `.txt` export.

## Project Structure

```text
3utools-macos/
├── iMacTools.app/
│   └── Contents/
│       ├── Info.plist
│       ├── MacOS/
│       │   └── iMacTools
│       └── Resources/
│           ├── iMacTools.icns
│           ├── banners/
│           │   ├── hero_dark.png
│           │   └── hero_light.png
│           ├── icons/
│           │   ├── app_icon.png
│           │   ├── app_icon_512.png
│           │   └── app_icon_1024.png
│           └── Sources/
│               ├── Models.swift
│               ├── ModernUI.swift
│               ├── Storage.swift
│               ├── DeviceBridge.swift
│               ├── MainWindow.swift
│               ├── MainWindowActions.swift
│               └── main.swift
├── iMacTools.command
└── README.md
```

## Install & Launch

```bash
cd 3utools-macos
bash iMacTools.command
```

## Uninstall (Zero Leftover Traces)

Quit iMacTools first, then run from this folder (`-u` and `uninstall` also work):

```bash
cd 3utools-macos
bash iMacTools.command --uninstall
```

This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/iMacTools.app` (and `~/Applications/iMacTools.app` if present), and clears Application Support data, caches, preferences, saved state, HTTP/WebKit storage, logs, crash reports, lock files and temporary `devicectl` files. Exported files in `~/iMacTools Exports` and backups in `~/iMacTools Backups` are preserved.
