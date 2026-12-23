import AppKit
import Darwin
import Foundation

// Ignore SIGPIPE globally so closed usbmuxd/lockdownd sockets can never kill the app
Darwin.signal(SIGPIPE, SIG_IGN)

// MARK: - App Delegate

final class IMTAppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: IMTMainWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        IMTConstants.ensureDirectories()
        setupMainMenu()

        let controller = IMTMainWindowController()
        mainController = controller
        showMainWindow()

        // Ensure window reliably comes to front even when launched via Terminal `open`
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.showMainWindow()
        }

        // Start disk & USB discovery asynchronously after the window is visible
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            controller.startServices()
        }

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(handleExternalActivate),
            name: IMTConstants.activateNotification,
            object: nil
        )
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func applicationWillTerminate(_ notification: Notification) {
        IMTDeviceBridge.shared.stopSyslogStream()
        IMTDeviceBridge.shared.cleanupTempKeychains()
    }

    private func showMainWindow() {
        guard let controller = mainController else { return }
        controller.showWindow(nil)
        controller.window?.deminiaturize(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        controller.window?.orderFrontRegardless()
        NSApp.activate()
    }

    @objc private func handleExternalActivate() {
        DispatchQueue.main.async { [weak self] in
            self?.showMainWindow()
        }
    }

    @objc private func triggerRefresh() {
        mainController?.refreshDevices()
    }

    @objc private func triggerThemeToggle() {
        mainController?.toggleTheme()
    }

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "About \(IMTConstants.appName)", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Refresh Connected iDevices", action: #selector(triggerRefresh), keyEquivalent: "r")
        appMenu.addItem(withTitle: "Toggle Dark / Light Theme", action: #selector(triggerThemeToggle), keyEquivalent: "t")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit \(IMTConstants.appName)", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }
}

// MARK: - Entry Point

if CommandLine.arguments.contains("--self-test") {
    IMTConstants.ensureDirectories()
    let sample = ConnectedDevice(
        udid: "00008130-SELFTEST",
        name: "iPhone 16 Pro",
        productType: "iPhone17,1",
        marketingName: IMTConstants.marketingName(for: "iPhone17,1"),
        iosVersion: "18.2",
        buildVersion: "22C152",
        connectionType: "USB",
        serialNumber: "F2LTEST1234",
        modelNumber: "MYWV3LL/A",
        regionInfo: "LL/A",
        ecid: "0x1234567890",
        imei: "",
        wifiMAC: "AA:BB:CC:DD:EE:FF",
        bluetoothMAC: "",
        activationState: "Activated",
        hardwarePlatform: "A18 Pro",
        color: "Desert Titanium",
        lastSeen: IMTConstants.isoTimestamp(),
        isOnline: true,
        devicectlIdentifier: "00008130-SELFTEST"
    )
    let report = VerificationReport.build(from: DeviceSummary(device: sample, battery: BatteryInfo(currentPercent: 92, cycleCount: 45, designCapacity: 3582, nominalMaxCapacity: 3546), storage: StorageInfo(totalDiskBytes: 256_000_000_000, totalDataCapacity: 256_000_000_000, totalDataAvailable: 148_000_000_000)))
    print("iMacTools self-test passed: \(sample.marketingName) | Score: \(report.score)/100 | \(report.verdict)")
    exit(0)
}

// Native AppKit single-instance check (only defers to an already-launched healthy instance)
let currentPID = ProcessInfo.processInfo.processIdentifier
let others = NSRunningApplication.runningApplications(withBundleIdentifier: IMTConstants.bundleID)
    .filter { $0.processIdentifier != currentPID && !$0.isTerminated && $0.isFinishedLaunching }
if let existing = others.first {
    existing.activate(options: [.activateAllWindows])
    DistributedNotificationCenter.default().postNotificationName(
        IMTConstants.activateNotification,
        object: nil,
        userInfo: nil,
        deliverImmediately: true
    )
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
app.applicationIconImage = IMTImageIO.appIcon()
let delegate = IMTAppDelegate()
app.delegate = delegate
app.run()
