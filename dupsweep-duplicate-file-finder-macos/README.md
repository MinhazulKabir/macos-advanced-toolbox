# DupSweep — Native Duplicate File Finder for macOS

![macOS](https://img.shields.io/badge/macOS-14.0%2B%20(Sonoma%20to%20Golden%20Gate)-007AFF?style=flat-square&logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-Native%20AppKit%20%2B%20ImageIO%20%2B%20CryptoKit-F05138?style=flat-square&logo=swift&logoColor=white)
![Dependencies](https://img.shields.io/badge/Dependencies-Zero-2ED17F?style=flat-square)
![Architecture](https://img.shields.io/badge/Arch-Universal%20(arm64%20%2B%20x86__64)-5856D6?style=flat-square)
![Version](https://img.shields.io/badge/Version-2.1.0-1E96EB?style=flat-square)

**DupSweep** is a lightweight, zero-dependency native macOS duplicate file finder built purely with Apple's **Swift, AppKit, ImageIO, and CryptoKit** frameworks. No Python, no Electron, no WebKit server — instant launch and native macOS performance.

## Features

- **Exact Duplicate Scanner**: 3-stage concurrent scanner (size bucketing → partial hash → full `CryptoKit.SHA256`) with real-time progress and live preview.
- **Similar Photos**: Native `ImageIO` 64-bit perceptual `dHash` image fingerprinting with adjustable similarity threshold.
- **Similar Audio**: Metadata/filename token & size matching for duplicate music and recordings.
- **Similar Folders**: Content-hash Jaccard similarity detection across folders.
- **Compare & Merge Folders**: Side-by-side folder diff with Safe Dry-Run and Merge execution.
- **Smart Auto-Select & Protection**: Keep Newest, Oldest, Shortest Path, or Alphabetically First — with protected system/project folder safeguards.
- **Safe Cleanup & Restore**: Move to macOS Trash, Move to Folder, Replace with Hard Link, or Permanent Delete, plus full History & one-click Restore.
- **Reports & Native CLI**: Export CSV/JSON reports or run headless scans from Terminal.

## Install

Double-click `DupSweep.command` or run in Terminal:

```bash
chmod +x DupSweep.command && ./DupSweep.command
```

## Uninstall

Complete zero-trace removal (stops running processes, unregisters from LaunchServices, deletes `/Applications/DupSweep.app` and `~/Applications/DupSweep.app` if present, removes `/usr/local/bin/dupsweep`, and clears Application Support data, caches, preferences, saved state, HTTP/WebKit storage, logs, crash reports, temp build dirs and `/tmp/dupsweep.lock`):

```bash
bash DupSweep.command --uninstall
```

You can also use `-u` or `uninstall` instead of `--uninstall`.

## CLI Usage

```bash
/Applications/DupSweep.app/Contents/MacOS/DupSweep --cli scan ~/Downloads
/Applications/DupSweep.app/Contents/MacOS/DupSweep --cli compare ~/FolderA ~/FolderB
```

## Project Structure

```text
dupsweep-duplicate-file-finder-macos/
├── DupSweep.app/
│   └── Contents/
│       ├── Info.plist
│       ├── MacOS/
│       │   └── DupSweep
│       └── Resources/
│           ├── AppIcon.icns
│           ├── icons/
│           │   ├── app_icon_128.png
│           │   └── app_icon_512.png
│           └── Sources/
│               ├── Models.swift
│               ├── Storage.swift
│               ├── ScanEngine.swift
│               ├── ActionsEngine.swift
│               ├── ChartsAndModals.swift
│               ├── NektonyViews.swift
│               ├── MainWindow.swift
│               ├── MainWindowViews.swift
│               └── main.swift
├── DupSweep.command
└── README.md
```
