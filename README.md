# macOS Open Suite

Seven macOS utilities for archiving, typing, local AI, file cleanup, downloads, system maintenance, and virtual machines. Each project has its own setup instructions.

## Projects

| Project | Purpose | Documentation |
| --- | --- | --- |
| 7-Zip for macOS | Archive manager with Finder Quick Actions | [7-Zip](7-zip-archive-manager-macos/README.md) |
| AvroMac | Bangla input method with phonetic and fixed layouts | [AvroMac](avromac-bangla-keyboard-macos/README.md) |
| DupSweep | Find duplicate files and similar folders or media | [DupSweep](dupsweep-duplicate-file-finder-macos/README.md) |
| LocalAIOlla | Local Ollama chat and coding workspace | [LocalAIOlla](local-ai-ollama-studio-macos/README.md) |
| MacBooster 8 Mirror | System cleanup and maintenance dashboard | [MacBooster 8 Mirror](macbooster-8-system-utility-macos/README.md) |
| MacIDM | Download manager with queues and scheduling | [MacIDM](macidm-download-manager-macos/README.md) |
| MacVBox | QEMU-based virtual machine manager | [MacVBox](macvbox-virtual-machine-manager-macos/README.md) |

## macOS compatibility

The apps target macOS 14 (Sonoma) and later. Installers that compile Swift
shells use the host architecture and a macOS 14 deployment target. Python
based apps require a compatible Python runtime; MacIDM and MacVBox also
require PyQt6. Ollama and QEMU remain external prerequisites for their
respective apps.

Most projects include test suites. Run them
from the project directory using the commands in its README. The AvroMac
suite is `bash Tests/run_tests.sh`. Tests on a newer macOS release do not
replace testing on a Sonoma machine or VM. Some bundled executables and
runtimes are architecture specific; use the project installers to build or
set up the runtime for your Mac.

## Getting started

Open the project’s README above for prerequisites, installation, and uninstall instructions. For example, to install the Bangla keyboard from the repository root

```bash
(cd avromac-bangla-keyboard-macos && bash build_and_install.sh)
```

Installers may replace an existing app in Applications and may install dependencies. LocalAIOlla requires Ollama, and MacVBox requires QEMU to run guests.

## Notes

- MacIDM installs its Python environment in Application Support. See its README for source setup.
- Review each project's license and asset attribution before redistribution. A license file is included for DupSweep.
- To contribute, keep setup instructions and dependency information in the project's README.
