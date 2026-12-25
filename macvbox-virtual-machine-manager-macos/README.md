# MacVBox — Native macOS Virtual Machine Manager

**MacVBox v2.0.0** is a 100% self-contained, zero-dependency native macOS virtual machine manager built purely with Apple's **Swift + AppKit + ImageIO + Virtualization.framework** (Universal `arm64` + `x86_64`, macOS 14.0 Sonoma and newer). Run real virtual machines directly on macOS with **zero Homebrew, zero QEMU, and zero external installations required**.

## Key Features
- **100% Zero External Dependencies**: Powered directly by Apple's built-in `Virtualization.framework` (`VZVirtualMachine`, `VZVirtualMachineView`, `VZEFIBootLoader`, `VZVirtioGraphicsDeviceConfiguration`, `VZVirtioSoundDeviceConfiguration`, `VZNATNetworkDeviceAttachment`, `VZVirtioFileSystemDeviceConfiguration`). No Homebrew, no QEMU, no Python, no Electron.
- **Instant Sparse Disks, APFS Snapshots & Clones**: Creates sparse `.img` virtual disks, resizes disks, and takes instant APFS Copy-on-Write snapshots and clones natively using macOS APIs.
- **16 Ready-to-Use OS Presets**: Ubuntu, Debian, Fedora, Kali, Arch, Windows 11/10, FreeBSD, OpenBSD, macOS, and Other.
- **Live Native VM Display Window**: Boots directly from `.iso` images into a full hardware-accelerated macOS `VZVirtualMachineView` display window with Retina graphics, USB keyboard/mouse, CoreAudio, NAT networking, and VirtioFS shared folders.
- **13-inch MacBook Optimized High-Contrast UI**: `1180×760` seamless-titlebar window (`940×620` min), Retina Dark & Light Hero backdrops rendered via `ImageIO`, WCAG AAA contrast, 2-column Bento specs, and single-instance enforcement.

## Project Structure

```text
macvbox-virtual-machine-manager-macos/
├── MacVBox.app/
│   └── Contents/
│       ├── Info.plist
│       ├── MacOS/
│       │   └── MacVBox
│       └── Resources/
│           ├── MacVBox.icns
│           ├── MacVBox.entitlements
│           ├── banners/
│           ├── icons/
│           └── Sources/
│               ├── Models.swift
│               ├── ModernUI.swift
│               ├── Storage.swift
│               ├── AppleVZBackend.swift
│               ├── QEMUBackend.swift
│               ├── VMManager.swift
│               ├── Dialogs.swift
│               ├── MainWindow.swift
│               ├── MainWindowActions.swift
│               └── main.swift
├── MacVBox.command
└── README.md
```

## Install & Launch

> **No external tools required** — only macOS 14.0+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
cd macvbox-virtual-machine-manager-macos
chmod +x MacVBox.command
./MacVBox.command
```

## Uninstall

Quit MacVBox first, then run from this folder (`-u` and `uninstall` also work):

```bash
cd macvbox-virtual-machine-manager-macos
bash MacVBox.command --uninstall
```

This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/MacVBox.app` and `~/Applications/MacVBox.app`, and clears Application Support data, caches, preferences, saved state, HTTP/WebKit storage, logs, crash reports, `/tmp/macvbox_install_qemu.command`, temp build dirs and lock files. Your VM disk images in `~/MacVBox VMs` remain untouched.
