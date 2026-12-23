import Foundation
import AppKit
import Darwin

// MARK: - Single-Instance Lock Manager (Swift 6 Safe: O_EXLOCK | O_NONBLOCK)

extension Notification.Name {
    static let dupSweepActivate = Notification.Name("com.dupsweep.mac.Activate")
}

final class SingleInstanceManager {
    static let shared = SingleInstanceManager()
    private var lockFD: Int32 = -1

    func acquireOrActivateExisting() -> Bool {
        let cacheDir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/\(DSConstants.bundleId)", isDirectory: true)
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let lockPath = cacheDir.appendingPathComponent("instance.lock").path

        let fd = Darwin.open(lockPath, O_CREAT | O_RDWR | O_EXLOCK | O_NONBLOCK, S_IRUSR | S_IWUSR)
        if fd >= 0 {
            lockFD = fd
            let pidStr = "\(ProcessInfo.processInfo.processIdentifier)\n"
            _ = ftruncate(fd, 0)
            _ = pidStr.withCString { Darwin.write(fd, $0, strlen($0)) }
            return true
        }

        if errno == EWOULDBLOCK || errno == EAGAIN {
            DistributedNotificationCenter.default().post(name: .dupSweepActivate, object: nil)
            let myPID = ProcessInfo.processInfo.processIdentifier
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: DSConstants.bundleId)
            for app in running where app.processIdentifier != myPID {
                app.activate(options: [])
            }
            return false
        }
        return true
    }

    func release() {
        if lockFD >= 0 {
            Darwin.close(lockFD)
            lockFD = -1
        }
    }
}

// MARK: - Native CLI Mode (`DupSweep --cli scan <dir> [--json]`)

private func runCLIIfRequested() -> Int32? {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let first = args.first, first == "--cli" || first == "scan" || first == "compare" else {
        return nil
    }
    let sub = first == "--cli" ? Array(args.dropFirst()) : args
    guard let cmd = sub.first else {
        print("Usage: DupSweep --cli scan <folder> [--json] | compare <folderA> <folderB>")
        return 0
    }
    let engine = DSScanEngine()
    let settings = DSStore.shared.getSettings()

    switch cmd {
    case "scan":
        let asJSON = sub.contains("--json")
        let paths = sub.dropFirst().filter { !$0.hasPrefix("--") }
        let roots = paths.isEmpty ? [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path] : paths
        let res = engine.scanDuplicates(roots: roots, settings: settings) { _ in }
        if asJSON, let data = try? JSONEncoder().encode(res), let s = String(data: data, encoding: .utf8) {
            print(s)
        } else {
            print("DupSweep \(DSConstants.appVersion) — Scanned \(res.totalFilesScanned) files in \(String(format: "%.2fs", res.durationSec))")
            print("Duplicate groups: \(res.groups.count) | Extra files: \(res.totalDuplicateFiles) | Reclaimable: \(DSConstants.formatSize(res.totalReclaimableBytes))")
        }
        return 0

    case "compare":
        let paths = sub.dropFirst().filter { !$0.hasPrefix("--") }
        guard paths.count >= 2 else {
            print("Usage: DupSweep --cli compare <folderA> <folderB>")
            return 2
        }
        let cmp = engine.compareFolders(folderA: paths[0], folderB: paths[1], settings: settings)
        print("Identical: \(cmp.identicalInBoth.count) | Unique to A: \(cmp.uniqueToA.count) | Unique to B: \(cmp.uniqueToB.count) | Modified: \(cmp.differentContent.count)")
        return 0

    default:
        print("Unknown command: \(cmd)")
        return 2
    }
}

// MARK: - AppKit Delegate

final class DupSweepAppDelegate: NSObject, NSApplicationDelegate {
    private var mainController: DupSweepMainController?
    private var activationObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = DupSweepMainController()
        mainController = controller
        controller.show()

        activationObserver = DistributedNotificationCenter.default().addObserver(
            forName: .dupSweepActivate,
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
            NSApp.activate()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        if let obs = activationObserver {
            DistributedNotificationCenter.default().removeObserver(obs)
            activationObserver = nil
        }
        SingleInstanceManager.shared.release()
    }
}

// MARK: - Entry Point

if let cliCode = runCLIIfRequested() {
    exit(cliCode)
}

if !SingleInstanceManager.shared.acquireOrActivateExisting() {
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = DupSweepAppDelegate()
app.delegate = delegate
app.run()
