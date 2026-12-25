# LocalAIOlla v3.2.0 — Pure Native macOS Offline AI IDE

**LocalAIOlla** is a lightweight, zero-dependency, 100% native macOS desktop IDE (`Swift` + `AppKit` + `ImageIO` + `Foundation`) powered by local **Ollama** models. Build, inspect, edit, and run complete software projects completely offline — no Python runtime, no Electron, no WebKit, and no external libraries.

## Highlights

- **Pure Native Universal Binary**: Compiled directly with Apple `swiftc` (`arm64 + x86_64`, macOS 14.0 Sonoma and newer) — ultra-fast startup and ~2–5 MB total footprint.
- **Full-Access Offline Software Agent**: 10 sandboxed project tools (`get_project_summary`, `list_files`, `read_file`, `write_file`, `edit_file`, `create_directory`, `move_or_rename`, `delete_path`, `search_files`, `run_command`) with workspace path containment, catastrophic shell command protection, optional per-tool manual approval, and native + fallback `tool_call` support.
- **Built-in IDE Workbench**: Interactive recursive **Project File Tree**, multi-tab **Code Editor** (`⌘S` save, dirty indicator), and integrated **Project Terminal**.
- **Complete Ollama Studio**: Live connection monitor + 1-click **Start Ollama**, local model dropdown, streaming **Pull Model** with progress bar & quick-pull chips, model deletion, reasoning `<think>` support, image/file attachments, pinned/searchable session history, Dark/Light mode (`⌘⇧D`), and **Export `.md`**.

## Project Structure

```text
local-ai-ollama-studio-macos/
├── LocalAIOlla.app/
│   └── Contents/
│       ├── Info.plist
│       ├── MacOS/
│       │   └── LocalAIOlla
│       └── Resources/
│           ├── AppIcon.icns
│           ├── favicon.png
│           ├── workspace_demo/
│           │   └── welcome.txt
│           └── Sources/
│               ├── Models.swift
                ├── ModernUI.swift
│               ├── Storage.swift
│               ├── OllamaClient.swift
│               ├── AgentTools.swift
│               ├── MainWindow.swift
│               ├── MainWindowActions.swift
│               └── main.swift
├── LocalAIOlla.command
└── README.md
```

## Install & Launch (macOS 14.0+)

Requires Xcode Command Line Tools (`xcode-select --install`) and [Ollama](https://ollama.com).

```bash
cd local-ai-ollama-studio-macos
chmod +x LocalAIOlla.command
./LocalAIOlla.command
```

## Complete Uninstall (Zero Leftovers)

Quit LocalAIOlla first, then run from this folder (`-u` and `uninstall` also work):

```bash
cd local-ai-ollama-studio-macos
bash LocalAIOlla.command --uninstall
```

This stops running processes, unregisters the app from LaunchServices, deletes `/Applications/LocalAIOlla.app` (and `~/Applications/LocalAIOlla.app` if present), and clears Application Support data, caches, preferences, saved state, HTTP/WebKit storage, logs, crash reports and temp/lock files.
