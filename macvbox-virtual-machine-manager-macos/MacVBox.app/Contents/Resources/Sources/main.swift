import AppKit
import Darwin
import Foundation

// MARK: - Single-Instance Lock Guard

final class MVBSingleInstanceGuard {
    private var lockFD: Int32 = -1
    private let lockPath = "/tmp/com.macvbox.vmmanager.lock"

    func acquire() -> Bool {
        let fd = Darwin.open(lockPath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, 0o600)
        if fd < 0 {
            return false
        }
        self.lockFD = fd
        return true
    }

    deinit {
        if lockFD >= 0 {
            Darwin.close(lockFD)
        }
    }
}

// MARK: - CLI Self-Test

private func runSelfTest() -> Int32 {
    let totalPresets = MVBConstants.osPresets.values.reduce(0) { $0 + $1.count }
    guard totalPresets >= 16 else {
        fputs("FAIL: Expected >=16 OS presets, found \(totalPresets)\n", stderr)
        return 1
    }
    let caps = MVBQEMUBackend.detectHostCapabilities(settings: AppSettings.defaults())
    let armVM = VMConfig(name: "TestARM", architecture: "aarch64", ramMB: 2048, cpus: 2)
    let x86VM = VMConfig(name: "TestX86", architecture: "x86_64", ramMB: 4096, cpus: 4)
    let armCmd = MVBQEMUBackend.buildQEMUCommand(vm: armVM, caps: caps)
    let x86Cmd = MVBQEMUBackend.buildQEMUCommand(vm: x86VM, caps: caps)
    guard armCmd.contains("virt,highmem=on"), x86Cmd.contains("q35") else {
        fputs("FAIL: QEMU command builder verification failed\n", stderr)
        return 1
    }
    print("PASS: MacVBox \(MVBConstants.appVersion) native Swift self-test OK (\(totalPresets) OS presets, host=\(caps.hostArch), HVF=\(caps.hvfSupported))")
    return 0
}

// MARK: - Application Delegate

final class MVBAppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: MVBMainWindowController?
    private let manager = MVBVMManager()
    private var ipcObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let icon = MVBImageIO.loadAppIcon(maxPixelSize: 512) {
            NSApp.applicationIconImage = icon
        }

        let ctrl = MVBMainWindowController(manager: manager)
        self.mainController = ctrl
        buildMenuBar(target: ctrl)

        ctrl.showWindow(nil)
        ctrl.window?.makeKeyAndOrderFront(nil)
        NSApp.activate()

        ipcObserver = DistributedNotificationCenter.default().addObserver(
            forName: MVBConstants.ipcActivateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let win = self?.mainController?.window else { return }
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let win = mainController?.window {
            if win.isMiniaturized { win.deminiaturize(nil) }
            win.makeKeyAndOrderFront(nil)
        }
        NSApp.activate()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = ipcObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
        manager.shutdownAllHandles()
    }

    private func buildMenuBar(target: MVBMainWindowController) {
        let mainMenu = NSMenu()

        // App Menu
        let appItem = NSMenuItem()
        let appMenu = NSMenu(title: MVBConstants.appName)
        let aboutItem = NSMenuItem(title: "About \(MVBConstants.appName)", action: #selector(MVBMainWindowController.showAboutAction), keyEquivalent: "")
        aboutItem.target = target
        let prefsItem = NSMenuItem(title: "Host Preferences...", action: #selector(MVBMainWindowController.openHostPrefsAction), keyEquivalent: ",")
        prefsItem.target = target
        appMenu.addItem(aboutItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(prefsItem)
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "Quit \(MVBConstants.appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        // File Menu
        let fileItem = NSMenuItem()
        let fileMenu = NSMenu(title: "File")
        let itemsFile: [(String, Selector, String)] = [
            ("New Virtual Machine...", #selector(MVBMainWindowController.newVMAction), "n"),
            ("Import Appliance...", #selector(MVBMainWindowController.importApplianceAction), "i"),
            ("Export Appliance...", #selector(MVBMainWindowController.exportApplianceAction), "e"),
            ("Virtual Media Manager...", #selector(MVBMainWindowController.openMediaManagerAction), "m")
        ]
        for (title, sel, key) in itemsFile {
            let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            mi.target = target
            fileMenu.addItem(mi)
        }
        fileItem.submenu = fileMenu
        mainMenu.addItem(fileItem)

        // Machine Menu
        let machItem = NSMenuItem()
        let machMenu = NSMenu(title: "Machine")
        let itemsMach: [(String, Selector, String)] = [
            ("Settings...", #selector(MVBMainWindowController.openSettingsAction), "s"),
            ("Start (Normal)", #selector(MVBMainWindowController.startNormalAction), ""),
            ("Start (Headless VNC)", #selector(MVBMainWindowController.startHeadlessAction), ""),
            ("Start (Detachable)", #selector(MVBMainWindowController.startDetachableAction), ""),
            ("Pause / Resume", #selector(MVBMainWindowController.pauseOrResumeAction), "p"),
            ("ACPI Shutdown", #selector(MVBMainWindowController.acpiShutdownAction), ""),
            ("Reset", #selector(MVBMainWindowController.resetVMAction), ""),
            ("Force Power Off", #selector(MVBMainWindowController.forcePowerOffAction), ""),
            ("QMP Console...", #selector(MVBMainWindowController.openQMPConsoleAction), "k"),
            ("Clone...", #selector(MVBMainWindowController.cloneVMAction), "d"),
            ("Delete...", #selector(MVBMainWindowController.deleteVMAction), "")
        ]
        for (title, sel, key) in itemsMach {
            let mi = NSMenuItem(title: title, action: sel, keyEquivalent: key)
            mi.target = target
            machMenu.addItem(mi)
        }
        machItem.submenu = machMenu
        mainMenu.addItem(machItem)

        // View Menu
        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: "View")
        let toggleDark = NSMenuItem(title: "Toggle Dark / Light Mode", action: #selector(MVBMainWindowController.toggleTheme), keyEquivalent: "D")
        toggleDark.target = target
        let refreshItem = NSMenuItem(title: "Refresh", action: #selector(MVBMainWindowController.refreshAllAction), keyEquivalent: "r")
        refreshItem.target = target
        viewMenu.addItem(toggleDark)
        viewMenu.addItem(refreshItem)
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        // Window Menu
        let winItem = NSMenuItem()
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        winItem.submenu = winMenu
        mainMenu.addItem(winItem)

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = winMenu
    }
}

// MARK: - Entry Point

if CommandLine.arguments.contains("--self-test") {
    exit(runSelfTest())
}

let instanceGuard = MVBSingleInstanceGuard()
if !instanceGuard.acquire() {
    DistributedNotificationCenter.default().postNotificationName(
        MVBConstants.ipcActivateNotification,
        object: nil,
        userInfo: nil,
        deliverImmediately: true
    )
    exit(0)
}

let app = NSApplication.shared
let delegate = MVBAppDelegate()
app.delegate = delegate
app.run()
