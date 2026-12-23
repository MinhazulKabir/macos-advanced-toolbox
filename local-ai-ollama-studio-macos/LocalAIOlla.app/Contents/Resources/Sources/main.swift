import AppKit
import Darwin
import Foundation

// MARK: - Single-Instance Lock (O_EXLOCK | O_NONBLOCK + DistributedNotificationCenter)

final class SingleInstanceLock {
    private var fd: Int32 = -1
    private let lockPath: String

    init(bundleID: String) {
        self.lockPath = "/tmp/\(bundleID).lock"
    }

    func tryAcquire() -> Bool {
        let flags = O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK
        let descriptor = open(lockPath, flags, S_IRUSR | S_IWUSR)
        if descriptor < 0 {
            return false
        }
        fd = descriptor
        let pidStr = "\(ProcessInfo.processInfo.processIdentifier)\n"
        _ = ftruncate(fd, 0)
        _ = pidStr.withCString { ptr in
            write(fd, ptr, strlen(ptr))
        }
        return true
    }

    func notifyExistingInstance() {
        DistributedNotificationCenter.default().postNotificationName(
            OllaConstants.ipcActivateNotification,
            object: OllaConstants.bundleID,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    deinit {
        if fd >= 0 {
            close(fd)
        }
    }
}

// MARK: - AppDelegate

final class OllaAppDelegate: NSObject, NSApplicationDelegate {
    private var mainWindowController: OllaMainWindowController?
    private let storage = OllaStorage()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settings = storage.getSettings()
        OllaTheme.isDark = settings.darkMode
        NSApp.appearance = NSAppearance(named: settings.darkMode ? .darkAqua : .aqua)

        buildMainMenu()

        let controller = OllaMainWindowController(storage: storage)
        self.mainWindowController = controller
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleExternalActivate(_:)),
            name: OllaConstants.ipcActivateNotification,
            object: OllaConstants.bundleID
        )
    }

    @objc private func handleExternalActivate(_ note: Notification) {
        DispatchQueue.main.async {
            self.mainWindowController?.window?.deminiaturize(nil)
            self.mainWindowController?.window?.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    private func buildMainMenu() {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu(title: OllaConstants.appName)
        appMenu.addItem(withTitle: "About \(OllaConstants.appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        let prefsItem = NSMenuItem(title: "Settings...", action: #selector(menuOpenSettings), keyEquivalent: ",")
        prefsItem.target = self
        appMenu.addItem(prefsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Hide \(OllaConstants.appName)", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit \(OllaConstants.appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        // File Menu
        let fileItem = NSMenuItem()
        mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: "File")
        let newAgent = NSMenuItem(title: "New Agent Task", action: #selector(menuNewAgent), keyEquivalent: "n")
        newAgent.target = self
        fileMenu.addItem(newAgent)

        let newChat = NSMenuItem(title: "New Offline Chat", action: #selector(menuNewChat), keyEquivalent: "N")
        newChat.keyEquivalentModifierMask = [.command, .shift]
        newChat.target = self
        fileMenu.addItem(newChat)

        fileMenu.addItem(NSMenuItem.separator())

        let openFolder = NSMenuItem(title: "Open Project Folder...", action: #selector(menuOpenFolder), keyEquivalent: "o")
        openFolder.target = self
        fileMenu.addItem(openFolder)

        let saveFile = NSMenuItem(title: "Save Active Code File", action: #selector(menuSaveFile), keyEquivalent: "s")
        saveFile.target = self
        fileMenu.addItem(saveFile)

        let exportMD = NSMenuItem(title: "Export Chat as Markdown...", action: #selector(menuExportMarkdown), keyEquivalent: "e")
        exportMD.target = self
        fileMenu.addItem(exportMD)

        fileItem.submenu = fileMenu

        // Edit Menu
        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        // View Menu
        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "View")
        let toggleIDE = NSMenuItem(title: "Toggle IDE Workbench", action: #selector(menuToggleIDE), keyEquivalent: "b")
        toggleIDE.target = self
        viewMenu.addItem(toggleIDE)

        let toggleTheme = NSMenuItem(title: "Toggle Dark / Light Mode", action: #selector(menuToggleTheme), keyEquivalent: "D")
        toggleTheme.keyEquivalentModifierMask = [.command, .shift]
        toggleTheme.target = self
        viewMenu.addItem(toggleTheme)

        let refresh = NSMenuItem(title: "Refresh Project & Ollama", action: #selector(menuRefreshAll), keyEquivalent: "r")
        refresh.target = self
        viewMenu.addItem(refresh)
        viewItem.submenu = viewMenu

        // Window Menu
        let winItem = NSMenuItem()
        mainMenu.addItem(winItem)
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        winItem.submenu = winMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func menuOpenSettings() { mainWindowController?.openSettingsSheet() }
    @objc private func menuNewAgent() { mainWindowController?.createNewSession(mode: "agent") }
    @objc private func menuNewChat() { mainWindowController?.createNewSession(mode: "chat") }
    @objc private func menuOpenFolder() { mainWindowController?.pickProjectFolder() }
    @objc private func menuSaveFile() { mainWindowController?.saveActiveEditorTab() }
    @objc private func menuExportMarkdown() { mainWindowController?.exportCurrentChatMarkdown() }
    @objc private func menuToggleIDE() { mainWindowController?.toggleWorkbenchVisibility() }
    @objc private func menuToggleTheme() { mainWindowController?.toggleTheme() }
    @objc private func menuRefreshAll() { mainWindowController?.refreshAllState() }
}

// MARK: - Self-Test Mode

func runSelfTest() -> Int32 {
    let tmpDir = NSTemporaryDirectory() + "localaiolla_selftest_\(UUID().uuidString)"
    try? FileManager.default.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(atPath: tmpDir) }

    let w = OllaAgentTools.execute(tool: "write_file", arguments: ["path": "hello.py", "content": "print('hello')\n"], workspace: tmpDir)
    guard w.ok else { fputs("FAIL: write_file\n", stderr); return 1 }

    let e = OllaAgentTools.execute(tool: "edit_file", arguments: ["path": "hello.py", "old_text": "hello", "new_text": "localaiolla"], workspace: tmpDir)
    guard e.ok else { fputs("FAIL: edit_file\n", stderr); return 1 }

    let r = OllaAgentTools.execute(tool: "read_file", arguments: ["path": "hello.py"], workspace: tmpDir)
    guard r.ok && r.output.contains("localaiolla") else { fputs("FAIL: read_file\n", stderr); return 1 }

    let stack = OllaAgentTools.detectStack(workspace: tmpDir)
    guard stack == "Python" else { fputs("FAIL: detectStack got \(stack)\n", stderr); return 1 }

    let blocked = OllaAgentTools.execute(tool: "run_command", arguments: ["command": "rm -rf /"], workspace: tmpDir)
    guard !blocked.ok else { fputs("FAIL: catastrophic command guard\n", stderr); return 1 }

    let escape = OllaAgentTools.execute(tool: "read_file", arguments: ["path": "../../etc/passwd"], workspace: tmpDir)
    guard !escape.ok else { fputs("FAIL: path sandbox\n", stderr); return 1 }

    print("LocalAIOlla v\(OllaConstants.appVersion) self-test PASSED.")
    return 0
}

// MARK: - Entry Point

if CommandLine.arguments.contains("--self-test") {
    exit(runSelfTest())
}

let instanceLock = SingleInstanceLock(bundleID: OllaConstants.bundleID)
if !instanceLock.tryAcquire() {
    instanceLock.notifyExistingInstance()
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = OllaAppDelegate()
app.delegate = delegate
app.run()
