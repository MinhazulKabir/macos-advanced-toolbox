# macOS Advanced Toolbox

Four native macOS utilities built with Swift and AppKit for iDevice management, duplicate file cleanup, local Ollama AI workflows, and virtual machines. Each project has its own setup and uninstall instructions.

## Projects

| Project | Purpose | Documentation |
| --- | --- | --- |
| iMacTools | Native 3uTools-style iDevice manager and toolkit | [iMacTools](3utools-macos/README.md) |
| DupSweep | Find duplicate files and similar folders or media | [DupSweep](dupsweep-duplicate-file-finder-macos/README.md) |
| LocalAIOlla | Local Ollama chat and offline coding workspace | [LocalAIOlla](local-ai-ollama-studio-macos/README.md) |
| MacVBox | Native Virtualization.framework virtual machine manager | [MacVBox](macvbox-virtual-machine-manager-macos/README.md) |

## macOS compatibility

All four apps target **macOS 14 (Sonoma) and later** on Apple silicon and Intel (`arm64` + `x86_64`) and require Apple Command Line Tools (`xcode-select --install`). LocalAIOlla also requires [Ollama](https://ollama.com).

## Getting started

Open the project’s README above for prerequisites and installation, or run its `.command` script from the repository root:

```bash
bash 3utools-macos/iMacTools.command
bash dupsweep-duplicate-file-finder-macos/DupSweep.command
bash local-ai-ollama-studio-macos/LocalAIOlla.command
bash macvbox-virtual-machine-manager-macos/MacVBox.command
```

## Uninstall

Each app’s `.command` script removes the app, LaunchServices registration, caches, Application Support data, preferences, saved state, WebKit/HTTP storage, logs, crash reports and temp/lock files in one step. Quit the app first, then run the matching command from the repository root (`-u` and `uninstall` also work):

```bash
bash 3utools-macos/iMacTools.command --uninstall
bash dupsweep-duplicate-file-finder-macos/DupSweep.command --uninstall
bash local-ai-ollama-studio-macos/LocalAIOlla.command --uninstall
bash macvbox-virtual-machine-manager-macos/MacVBox.command --uninstall
```

Personal exported files (`~/iMacTools Exports`, `~/iMacTools Backups`) and virtual machine disks (`~/MacVBox VMs`) are preserved.

## Notes

- Review each project's license and asset attribution before redistribution.
- To contribute, keep setup and uninstall instructions in the project's README.
