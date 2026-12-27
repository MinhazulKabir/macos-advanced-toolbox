import AppKit
import WebKit
import Foundation

// SiteMirror Pro 3 — compact native macOS website archiver.
// Archive only sites and accounts you own or are explicitly authorized to access.

func cleanURL(_ u: URL) -> URL? {
    guard var parts = URLComponents(url:u,resolvingAgainstBaseURL:true),
          let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
          parts.scheme == "https" || (parts.scheme == "http" && ["localhost","127.0.0.1","::1","[::1]"].contains(host))
          else { return nil }
    parts.fragment = nil
    if parts.path.isEmpty { parts.path = "/" }
    return parts.url
}

@main
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        let menu = NSMenu()
        let application = NSMenu()
        application.addItem(withTitle:"Quit SiteMirror Pro",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let first = NSMenuItem()
        menu.addItem(first); first.submenu = application
        let edit = NSMenu(title:"Edit")
        for (name,action,key) in [("Undo","undo:","z"),("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        let editItem = NSMenuItem()
        menu.addItem(editItem); editItem.submenu = edit
        app.mainMenu = menu
        withExtendedLifetime(delegate) { app.run() }
    }
    private var window: NSWindow!
    func applicationDidFinishLaunching(_ n: Notification) {
        let vc = MainViewController()
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1180, height: 820),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "SiteMirror Pro 3.3"
        window.minSize = NSSize(width: 1090, height: 690)
        window.contentViewController = vc
        window.center(); window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

final class MainViewController: NSViewController, WKNavigationDelegate {
    private var browser: WKWebView!
    private let stack = NSStackView()
    private let address = NSTextField(string: "")
    private let full = NSButton(checkboxWithTitle:"Full site",target:nil,action:nil)
    private let pageLimit = NSTextField(string: "1000")
    private let depthLimit = NSTextField(string: "8")
    private let delayField = NSTextField(string: "200")
    private let status = NSTextField(labelWithString: "Open a site, sign in if required, then archive it.")
    private let progress = NSProgressIndicator()
    private let log = NSTextView()
    private let start = NSButton(title: "Start / Resume", target: nil, action: nil)
    private let pause = NSButton(title: "Pause", target: nil, action: nil)
    private let stop = NSButton(title: "Stop", target: nil, action: nil)
    private let folder = NSButton(title: "Archive folder…", target: nil, action: nil)
    private var destination: URL?
    private var engine: MirrorEngine?
    private var job: Task<Void,Never>?
    private var lastFolder: URL?
    private var ready = false
    private let cdns = NSTextField(string:"")
    private let fresh = NSButton(checkboxWithTitle:"New archive",target:nil,action:nil)
    private let showFiles = NSButton(title:"Show files",target:nil,action:nil)
    private let clear = NSButton(title:"Clear session",target:nil,action:nil)
    private let deleteButton = NSButton(title:"Delete archives…",target:nil,action:nil)
    private var deleting = false
    private var controls = [NSControl]()

    override func loadView() {
        view = NSView(frame:NSRect(x:0,y:0,width:1180,height:820))
        stack.orientation = .vertical; stack.alignment = .leading; stack.spacing = 9
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 14),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -14),
            stack.topAnchor.constraint(equalTo: view.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14)])
        let header = NSStackView(); header.orientation = .horizontal; header.alignment = .centerY
        let title = NSTextField(labelWithString: "SiteMirror Pro 3.3")
        title.font = .boldSystemFont(ofSize: 23)
        let sub = NSTextField(labelWithString: "Native website mirroring · authenticated browser · resumable archive")
        sub.textColor = .secondaryLabelColor
        if let url = Bundle.main.url(forResource:"AppIcon",withExtension:"icns"), let image = NSImage(contentsOf:url) {
            let mark = NSImageView()
            mark.image = image
            mark.imageScaling = .scaleProportionallyDown
            mark.widthAnchor.constraint(equalToConstant:44).isActive = true
            mark.heightAnchor.constraint(equalToConstant:44).isActive = true
            header.addArrangedSubview(mark)
        }
        header.addArrangedSubview(title); header.addArrangedSubview(sub); header.addArrangedSubview(NSView())
        clear.target = self; clear.action = #selector(clearSession)
        header.addArrangedSubview(clear)
        stack.addArrangedSubview(header)

        let nav = NSStackView(); nav.orientation = .horizontal; nav.spacing = 6
        let back = button("‹", #selector(backInBrowser)); let forward = button("›", #selector(forwardInBrowser))
        address.placeholderString = "Website URL"; address.setContentHuggingPriority(.defaultLow, for: .horizontal)
        address.target = self; address.action = #selector(go)
        nav.addArrangedSubview(back); nav.addArrangedSubview(forward); nav.addArrangedSubview(address)
        let openSite = button("Go", #selector(go)); nav.addArrangedSubview(openSite); stack.addArrangedSubview(nav)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        browser = WKWebView(frame: .zero, configuration: config)
        browser.navigationDelegate = self
        browser.translatesAutoresizingMaskIntoConstraints = false
        browser.heightAnchor.constraint(greaterThanOrEqualToConstant: 285).isActive = true
        stack.addArrangedSubview(browser)

        let extras = NSStackView()
        extras.orientation = .horizontal; extras.alignment = .centerY
        extras.addArrangedSubview(NSTextField(labelWithString:"Extra asset hosts"))
        cdns.placeholderString = "Optional • cdn.example.org, fonts.example.org"
        cdns.setContentHuggingPriority(.defaultLow,for:.horizontal)
        extras.addArrangedSubview(cdns)
        extras.addArrangedSubview(fresh)
        showFiles.target = self; showFiles.action = #selector(reveal)
        showFiles.isEnabled = false
        extras.addArrangedSubview(showFiles)
        deleteButton.target = self
        deleteButton.action = #selector(chooseArchivesToDelete)
        deleteButton.toolTip = "Review one or more local SiteMirror archives for permanent deletion"
        deleteButton.image = NSImage(systemSymbolName:"trash",accessibilityDescription:"Delete archives")
        deleteButton.imagePosition = .imageLeading
        extras.addArrangedSubview(deleteButton)
        stack.addArrangedSubview(extras)
        let settings = NSStackView(); settings.orientation = .horizontal; settings.alignment = .centerY; settings.spacing = 7
        full.state = .on
        full.target = self
        full.action = #selector(modeChanged)
        full.toolTip = "Follow all reachable links within the starting origin. Turn off to set page and depth limits."
        settings.addArrangedSubview(full)
        modeChanged()
        folder.widthAnchor.constraint(lessThanOrEqualToConstant:155).isActive = true
        addSetting("Pages", pageLimit, width: 65, to: settings)
        addSetting("Depth", depthLimit, width: 48, to: settings)
        addSetting("Delay ms", delayField, width: 58, to: settings)
        folder.target = self; folder.action = #selector(chooseFolder); settings.addArrangedSubview(folder)
        start.target = self; start.action = #selector(startArchive); settings.addArrangedSubview(start)
        pause.target = self; pause.action = #selector(togglePause); pause.isEnabled = false; settings.addArrangedSubview(pause)
        stop.target = self; stop.action = #selector(stopArchive); stop.isEnabled = false; settings.addArrangedSubview(stop)
        stack.addArrangedSubview(settings)

        progress.minValue = 0; progress.maxValue = 1; progress.doubleValue = 0
        stack.addArrangedSubview(progress); stack.addArrangedSubview(status)
        let scroll = NSScrollView(); scroll.hasVerticalScroller = true; scroll.borderType = .bezelBorder
        log.isEditable = false; log.font = .monospacedSystemFont(ofSize: 11, weight: .regular)
        scroll.documentView = log; scroll.heightAnchor.constraint(equalToConstant: 105).isActive = true
        stack.addArrangedSubview(scroll)
        for row in [header,nav,browser!,extras,progress,status,scroll] as [NSView] {
            row.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
        }
        controls = [back,forward,address,openSite,clear,pageLimit,depthLimit,delayField,cdns,fresh,folder,start,deleteButton,full]
        progress.isIndeterminate = false
        status.lineBreakMode = .byTruncatingMiddle
        log.isVerticallyResizable = true
        log.autoresizingMask = [.width]
        log.frame = NSRect(x:0,y:0,width:900,height:105)
        log.textContainer?.widthTracksTextView = true
        address.placeholderString = "Enter an HTTPS address and press Return"
        start.isEnabled = false
    }
    private func button(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action); b.bezelStyle = .rounded; return b
    }
    private func addSetting(_ title: String, _ field: NSTextField, width: CGFloat, to stack: NSStackView) {
        stack.addArrangedSubview(NSTextField(labelWithString: title))
        field.widthAnchor.constraint(equalToConstant: width).isActive = true; stack.addArrangedSubview(field)
    }
    @objc private func backInBrowser() { if browser.canGoBack { browser.goBack() } }
    @objc private func forwardInBrowser() { if browser.canGoForward { browser.goForward() } }
    @objc private func go() { navigate(address.stringValue) }
    private func navigate(_ raw: String) {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = s.contains("://") ? s : "https://" + s
        guard job == nil, !deleting, let u = URL(string:value), cleanURL(u) != nil else {
            writeLog("Enter a valid HTTPS URL without a username or password."); return
        }
        ready = false; start.isEnabled = false; address.stringValue = u.absoluteString; browser.load(URLRequest(url: u))
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        guard job == nil, !deleting, let u = webView.url, cleanURL(u) != nil else { return }
        address.stringValue = u.absoluteString
        ready = true; start.isEnabled = true
        status.stringValue = "Ready • " + (u.host ?? "")
    }
    @objc private func chooseFolder() {
        let p = NSOpenPanel(); p.canChooseFiles = false; p.canChooseDirectories = true
        p.canCreateDirectories = true; p.prompt = "Choose"
        if p.runModal() == .OK { destination = p.url; folder.title = p.url?.lastPathComponent ?? "Archive folder…" }
    }
    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        ready = false; start.isEnabled = false
        status.stringValue = "Loading…"
    }
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.targetFrame?.isMainFrame == true {
            guard job == nil, !deleting, let u = action.request.url, cleanURL(u) != nil || u.absoluteString == "about:blank"
            else { decisionHandler(.cancel); return }
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) || !(http.mimeType?.contains("html") ?? false) {
            ready = false; start.isEnabled = false
            writeLog("Cannot archive this response • HTTP \(http.statusCode)")
            decisionHandler(.cancel); return
        }
        decisionHandler(.allow)
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        ready = false; start.isEnabled = false; status.stringValue = "Unable to open this page. Check the address and connection."
    }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        ready = false; start.isEnabled = false; status.stringValue = "Page load failed."
    }
    @objc private func clearSession() {
        guard job == nil else { return }
        ready = false; start.isEnabled = false
        browser.stopLoading()
        if let position = stack.arrangedSubviews.firstIndex(of:browser) {
            browser.navigationDelegate = nil
            stack.removeArrangedSubview(browser)
            browser.removeFromSuperview()
            let config = WKWebViewConfiguration()
            config.websiteDataStore = .nonPersistent()
            browser = WKWebView(frame:.zero,configuration:config)
            browser.navigationDelegate = self
            browser.translatesAutoresizingMaskIntoConstraints = false
            stack.insertArrangedSubview(browser,at:position)
            browser.heightAnchor.constraint(greaterThanOrEqualToConstant:285).isActive = true
            browser.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive = true
        }
        address.stringValue = ""
        status.stringValue = "Session cleared. Saved archives remain on disk."
    }
    @objc private func reveal() {
        if let folder = lastFolder { NSWorkspace.shared.open(folder) }
    }
    @objc private func chooseArchivesToDelete() {
        guard job == nil, !deleting else { return }
        let panel = NSOpenPanel()
        panel.title = "Choose local SiteMirror archives"
        panel.message = "Select the SiteMirror-… folders themselves. Hold ⌘ to include previous copies."
        panel.prompt = "Review"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.resolvesAliases = false
        panel.allowsMultipleSelection = true
        panel.directoryURL = lastFolder?.deletingLastPathComponent() ?? destination
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        let chosen = panel.urls
        let prior = status.stringValue
        deleting = true
        controls.forEach { $0.isEnabled = false }
        showFiles.isEnabled = false
        status.stringValue = "Checking the selected archives…"
        Task { @MainActor [self] in
            defer {
                deleting = false
                controls.forEach { $0.isEnabled = true }
                modeChanged(); start.isEnabled = ready
                showFiles.isEnabled = lastFolder != nil
            }
            do {
                let reviews = try await Task.detached(priority:.userInitiated) {
                    try DeletionReview.prepare(chosen)
                }.value
                let ask = NSAlert()
                ask.alertStyle = .critical
                ask.messageText = reviews.count == 1 ? "Permanently delete this archive?" : "Permanently delete \(reviews.count) archives?"
                let total = reviews.reduce(0) { $0 + $1.count }
                let size = reviews.reduce(Int64(0)) { min(Int64.max - $0, $1.bytes) + $0 }
                let amount = ByteCountFormatter.string(fromByteCount:size,countStyle:.file)
                ask.informativeText = "\(total) files • \(amount)\nAll files in the listed folders, including reports and resume data, will be removed without using Trash. This cannot be undone here. Other copies are outside this operation."
                let box = NSView(frame:NSRect(x:0,y:0,width:450,height:170))
                let scroll = NSScrollView(frame:NSRect(x:0,y:34,width:450,height:136))
                scroll.borderType = .bezelBorder
                scroll.hasVerticalScroller = true
                let text = NSTextView(frame:NSRect(x:0,y:0,width:420,height:135))
                text.isEditable = false
                text.isVerticallyResizable = true
                text.textContainer?.widthTracksTextView = true
                text.autoresizingMask = [.width]
                text.font = .systemFont(ofSize:12)
                text.string = reviews.map { item in
                    "\(item.host)  •  \(item.count) files\n\(item.folder.path)"
                }.joined(separator:"\n\n")
                scroll.documentView = text
                box.addSubview(scroll)
                let session = NSButton(checkboxWithTitle:"Also clear the current in-app browser session",target:nil,action:nil)
                session.frame = NSRect(x:0,y:2,width:450,height:24)
                session.state = .off
                box.addSubview(session)
                ask.accessoryView = box
                let cancel = ask.addButton(withTitle:"Cancel")
                cancel.keyEquivalent = "\r"
                let confirm = ask.addButton(withTitle:"Delete permanently")
                confirm.hasDestructiveAction = true
                confirm.keyEquivalent = ""
                guard ask.runModal() == .alertSecondButtonReturn else {
                    status.stringValue = prior
                    return
                }
                status.stringValue = "Deleting and checking the selected archives…"
                let done = await Task.detached(priority:.userInitiated) {
                    DeletionReview.removeConfirmed(reviews)
                }.value
                if let last = lastFolder, done.contains(where: { $0.path == last.resolvingSymlinksInPath().path || $0.path == last.path }) {
                    lastFolder = nil
                    progress.doubleValue = 0
                    log.string = ""
                }
                if session.state == .on { clearSession() }
                if done.count == reviews.count {
                    status.stringValue = "Deleted and verified • \(done.count) archives • \(total) files"
                } else {
                    let pending = reviews.dropFirst(done.count).map { $0.folder.path }.joined(separator:"\n")
                    status.stringValue = "Verified \(done.count) of \(reviews.count) deletions"
                    let alert = NSAlert()
                    alert.messageText = "Deletion incomplete"
                    alert.informativeText = "These folders changed or could not be fully removed. Some files may already be gone. Check permissions and review the folders again.\n\n" + pending
                    alert.runModal()
                }
            } catch {
                status.stringValue = "No archives deleted"
                let alert = NSAlert()
                alert.messageText = "Cannot delete this selection"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }
    @objc private func modeChanged() {
        pageLimit.isEnabled = full.state != .on
        depthLimit.isEnabled = full.state != .on
        if full.state == .on {
            pageLimit.stringValue = "All"
            depthLimit.stringValue = "All"
        } else if pageLimit.stringValue == "All" {
            pageLimit.stringValue = "1000"; depthLimit.stringValue = "8"
        }
    }
    @objc private func startArchive() {
        guard job == nil, !deleting, ready, !browser.isLoading, let url = browser.url, let root = cleanURL(url) else {
            writeLog("Wait for the page to load."); return
        }
        let unlimited = full.state == .on
        guard let pages = Int(unlimited ? "0" : pageLimit.stringValue), unlimited || (1...5000).contains(pages),
              let depth = Int(unlimited ? "-1" : depthLimit.stringValue), unlimited || (0...30).contains(depth),
              let delay = Int(delayField.stringValue), (200...60000).contains(delay) else {
            writeLog("Use 1–5000 pages, depth 0–30 and a delay of 200–60000 ms."); return
        }
        let hosts = cdns.stringValue.lowercased().split(separator:",").map { $0.trimmingCharacters(in:.whitespaces) }
        guard hosts.allSatisfy({ $0.range(of:#"^[a-z0-9.-]+$"#,options:.regularExpression) != nil }) else {
            writeLog("List only host names, separated by commas."); return
        }
        if destination == nil { chooseFolder() }
        guard let parent = destination else { return }
        let opts = ArchiveOptions(root:root,pages:pages,depth:depth,delay:delay,cdns:hosts)
        let alert = NSAlert()
        alert.messageText = "Archive \(root.host ?? "this site")?"
        alert.informativeText = "Only copy permitted content. Signed-in pages and URLs are stored unencrypted. Use separate folders for different accounts. Full site follows reachable links without page or depth limits and may fill the disk. Use Depth 0 for account pages."
        alert.addButton(withTitle:"Archive"); alert.addButton(withTitle:"Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        do {
            let worker = try MirrorEngine(options:opts,parent:parent,browser:browser,fresh:fresh.state == .on)
            engine = worker; lastFolder = worker.directory
            fresh.state = .off
            showFiles.isEnabled = true
            controls.forEach { $0.isEnabled = false }
            pause.isEnabled = true; stop.isEnabled = true
            log.string = ""; progress.doubleValue = 0
            status.stringValue = "Preparing archive…"
            worker.onLog = { [weak self] text in self?.writeLog(text) }
            worker.onUpdate = { [weak self] value,message in
                self?.progress.doubleValue = value
                self?.status.stringValue = message
            }
            job = Task { [self] in
                defer {
                    job = nil; engine = nil; controls.forEach { $0.isEnabled = true }
                    modeChanged(); start.isEnabled = ready; pause.isEnabled = false; stop.isEnabled = false; pause.title = "Pause"
                }
                do {
                    let message = try await worker.run()
                    status.stringValue = message
                    writeLog("Open index.html in " + worker.directory.lastPathComponent)
                } catch {
                    status.stringValue = Task.isCancelled ? "Stopped • Resume with the same page and settings." : "Archive interrupted"
                    if !Task.isCancelled { writeLog(error.localizedDescription) }
                }
            }
        } catch { writeLog(error.localizedDescription) }
    }
    @objc private func togglePause() {
        guard let worker = engine else { return }
        worker.paused.toggle()
        pause.title = worker.paused ? "Resume" : "Pause"
        status.stringValue = worker.paused ? "Pausing after the current item…" : "Resuming…"
    }
    @objc private func stopArchive() {
        stop.isEnabled = false; pause.isEnabled = false
        status.stringValue = "Stopping…"; job?.cancel()
    }
    private func writeLog(_ s: String) {
        log.textStorage?.append(NSAttributedString(string:s+"\n",attributes:[.foregroundColor:NSColor.labelColor,.font:NSFont.monospacedSystemFont(ofSize:11,weight:.regular)]))
        if let storage = log.textStorage, storage.length > 50000 { storage.deleteCharacters(in:NSRange(location:0,length:10000)) }
        log.scrollToEndOfDocument(nil)
    }
}
