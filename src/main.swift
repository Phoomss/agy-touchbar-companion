import Cocoa
import Carbon
import Foundation
import SwiftUI

// MARK: - Main Application Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let baseDir = (NSHomeDirectory() as NSString).appendingPathComponent(".antigravity-menubar")
    private var statePath: String { (baseDir as NSString).appendingPathComponent("state.json") }
    private var debugLogPath: String { (baseDir as NSString).appendingPathComponent("debug.log") }
    private var launchAgentPath: String { (NSHomeDirectory() as NSString).appendingPathComponent("Library/LaunchAgents/com.antigravity.menubar.plist") }

    private var statusItem: NSStatusItem!
    private var menu = NSMenu()
    private var pollTimer: Timer?
    private var uiTickTimer: Timer?
    private var dirWatcher: DispatchSourceFileSystemObject?
    private var dirFD: Int32 = -1
    private var hotKeyRef: EventHotKeyRef?

    private let store = CompanionStore()
    private let tokenReader = LocalTranscriptTokenReader()
    private var cachedQuota = QuotaInfo()
    private var isFetchingQuota = false
    private var previousStatus: AGYStatus = .unknown
    private var previousProcessCount: Int = 0
    private var lastNotificationKey: String = ""
    private var lastNotificationTime: Date = .distantPast
    private var localTransitionEvents: [ActivityEvent] = []

    private var companionWC: CompanionWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Enforce single instance
        if let bundleId = Bundle.main.bundleIdentifier {
            let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
            if running.count > 1 {
                NSApp.terminate(nil)
                return
            }
        }

        try? FileManager.default.createDirectory(atPath: baseDir, withIntermediateDirectories: true)
        if !store.config.autoStartMonitoring {
            store.config.monitoringEnabled = false
        }
        store.config.save()

        setupMainMenu()
        wireStoreActions()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        menu.delegate = self
        statusItem.menu = menu

        companionWC = CompanionWindowController(store: store, appDelegate: self)
        companionWC?.applyAppearance(store.config.appearance)

        registerGlobalHotKey()
        observeSystemWake()
        syncLaunchAgent()
        startUITickTimer()

        if store.config.monitoringEnabled {
            startMonitoring()
            fetchQuotaAsync(force: true)
        } else {
            refreshState(allowNotifications: false)
        }
        logDebug("AGY Touch Bar Companion launched.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopMonitoring()
        uiTickTimer?.invalidate()
        uiTickTimer = nil
        if let hk = hotKeyRef {
            UnregisterEventHotKey(hk)
        }
    }

    // MARK: - Main Menu (Keyboard Navigation: ⌘1-4, ⌘R, ⌘,, ⌘W, ⌘Q)

    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit AGY Companion", action: #selector(quitApp), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "View")
        viewMenu.addItem(withTitle: "Overview", action: #selector(showOverview), keyEquivalent: "1")
        viewMenu.addItem(withTitle: "Sessions", action: #selector(showSessions), keyEquivalent: "2")
        viewMenu.addItem(withTitle: "Activity", action: #selector(showActivity), keyEquivalent: "3")
        viewMenu.addItem(withTitle: "Settings", action: #selector(openSettings), keyEquivalent: "4")
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "Refresh Status", action: #selector(forceRefresh), keyEquivalent: "r")
        viewMenuItem.submenu = viewMenu

        let windowMenuItem = NSMenuItem()
        mainMenu.addItem(windowMenuItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowMenuItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    private func wireStoreActions() {
        store.onOpenAntigravity = { [weak self] in self?.chooseProjectAndLaunch() }
        store.onLaunchInHome = { [weak self] in self?.launchInHome() }
        store.onFocusAntigravity = { [weak self] in self?.focusAntigravity() }
        store.onOpenWorkspace = { [weak self] path in self?.openWorkspace(path: path) }
        store.onRefreshStatus = { [weak self] in self?.forceRefresh() }
        store.onReconnectMonitor = { [weak self] in self?.reconnectMonitoring() }
        store.onSelectModel = { [weak self] in self?.selectModel() }
        store.onApplyConfig = { [weak self] cfg in self?.applyConfig(cfg) }
        store.onResetMonitoringState = { [weak self] in self?.resetMonitoringState() }
        store.onResetConfiguration = { [weak self] in self?.resetConfiguration() }
        store.onDeleteSession = { [weak self] id in self?.deleteSession(conversationId: id) }
        store.onClearInactiveSessions = { [weak self] in self?.clearInactiveSessions() }
        store.onExportLogs = { [weak self] in self?.exportLogs() }
        store.onCopyDiagnostics = { [weak self] in self?.copyDiagnostics() }
    }

    // MARK: - Lightweight UI Clock Tick (Only when window is visible)

    private func startUITickTimer() {
        uiTickTimer?.invalidate()
        uiTickTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.companionWC?.window?.isVisible == true {
                    self.store.now = Date()
                    self.companionWC?.updateTouchBarControls()
                }
            }
        }
        if let t = uiTickTimer {
            RunLoop.main.add(t, forMode: .common)
        }
    }

    // MARK: - Global Hotkey (Control + Option + A) via Public Carbon API

    private func registerGlobalHotKey() {
        let hotKeyID = EventHotKeyID(signature: OSType(0x41475954), id: 1) // 'AGYT'
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))

        let selfPtr = UnsafeMutableRawPointer(Unmanaged.passUnretained(self).toOpaque())
        InstallEventHandler(GetApplicationEventTarget(), { (_, _, userData) -> OSStatus in
            guard let ptr = userData else { return noErr }
            let delegate = Unmanaged<AppDelegate>.fromOpaque(ptr).takeUnretainedValue()
            Task { @MainActor in
                delegate.toggleCompanionWindow()
            }
            return noErr
        }, 1, &eventType, selfPtr, nil)

        RegisterEventHotKey(UInt32(kVK_ANSI_A), UInt32(controlKey | optionKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func observeSystemWake() {
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.logDebug("System woke from sleep; refreshing monitor.")
                self?.forceRefresh()
            }
        }
    }

    // MARK: - Monitoring Lifecycle (Event-Driven + Automatic Recovery)

    private func startMonitoring() {
        stopMonitoring()
        startDirectoryWatcher()
        let interval = max(2.0, store.config.pollIntervalSeconds)
        pollTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.store.config.autoRecovery && self.dirWatcher == nil {
                    self.startDirectoryWatcher()
                }
                self.refreshState(allowNotifications: true)
            }
        }
        if let pt = pollTimer {
            RunLoop.main.add(pt, forMode: .common)
        }
        refreshState(allowNotifications: false)
    }

    private func stopMonitoring() {
        pollTimer?.invalidate()
        pollTimer = nil
        if let watcher = dirWatcher {
            watcher.cancel()
            dirWatcher = nil
        }
        if dirFD >= 0 {
            close(dirFD)
            dirFD = -1
        }
    }

    private func reconnectMonitoring() {
        store.config.monitoringEnabled = true
        store.config.save()
        startMonitoring()
        store.showToast("Monitoring reconnected")
    }

    private func startDirectoryWatcher() {
        dirFD = open(baseDir, O_EVTONLY)
        guard dirFD >= 0 else {
            store.snapshot.monitorConnected = false
            store.snapshot.monitorError = "Unable to watch \(baseDir)"
            logDebug("Failed to open directory watcher for \(baseDir)")
            return
        }
        store.snapshot.monitorConnected = true
        store.snapshot.monitorError = ""
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: dirFD, eventMask: [.write, .rename, .delete], queue: DispatchQueue.main)
        source.setEventHandler { [weak self] in
            Task { @MainActor [weak self] in
                self?.refreshState(allowNotifications: true)
            }
        }
        source.setCancelHandler { [weak self] in
            Task { @MainActor [weak self] in
                if let fd = self?.dirFD, fd >= 0 {
                    close(fd)
                    self?.dirFD = -1
                }
            }
        }
        source.resume()
        dirWatcher = source
    }

    // MARK: - State Reconciliation

    func refreshState(allowNotifications: Bool) {
        let now = Date()
        let procCount = NativeProcessMonitor.countProcesses(named: "agy")
        var next = LiveSnapshot()
        next.processCount = procCount
        next.lastUpdated = now
        next.agyInstalled = (detectAGYBinaryPath() != nil)
        next.monitorConnected = (dirWatcher != nil) || !store.config.monitoringEnabled
        next.monitorError = store.snapshot.monitorError
        next.modelName = readConfiguredModel()

        var hookSession: SessionState? = nil
        var allSessions: [SessionState] = []
        var hookEvents: [ActivityEvent] = []

        if FileManager.default.fileExists(atPath: statePath) {
            do {
                let data = try Data(contentsOf: URL(fileURLWithPath: statePath))
                let decoded = try JSONDecoder().decode(HookStateFile.self, from: data)
                if let sessions = decoded.sessions {
                    allSessions = sessions.values.sorted(by: { $0.updatedAt > $1.updatedAt })
                    if let activeId = decoded.activeConversationId, let s = sessions[activeId] {
                        hookSession = s
                    } else {
                        hookSession = allSessions.first
                    }
                }
                if let events = decoded.recentActivity {
                    hookEvents = events
                }
                next.monitorError = ""
            } catch {
                next.monitorError = "Could not read state file. Monitoring will retry automatically."
                logDebug("Failed to parse state.json: \(error)")
            }
        }

        next.sessions = allSessions
        next.sessionCount = allSessions.count

        if procCount == 0 {
            if previousProcessCount > 0 && previousStatus.isActiveWork {
                next.status = .error
                next.statusSource = "process"
                next.lastActivity = "Antigravity closed unexpectedly"
                next.lastError = "Antigravity closed while \(previousStatus.displayName.lowercased())."
                recordLocalTransition(type: "error", title: "Error Detected", detail: next.lastError, workspace: hookSession?.workspaceName ?? "")
            } else {
                next.status = .offline
                next.statusSource = "process"
                next.lastActivity = "Antigravity is not running"
                if previousProcessCount > 0 {
                    recordLocalTransition(type: "closed", title: "AGY Closed", detail: "Antigravity session ended", workspace: hookSession?.workspaceName ?? "")
                }
            }
            if let hs = hookSession {
                next.workspaceName = hs.workspaceName
                next.workspacePath = hs.workspacePath
                next.lastCompletedSummary = hs.lastCompletedSummary
            }
        } else if let hs = hookSession {
            let rawStatus = AGYStatus(rawValue: hs.status) ?? .unknown
            let age = now.timeIntervalSince1970 - hs.updatedAt

            if rawStatus == .completed && age > 45.0 {
                next.status = .idle
                next.lastActivity = "Ready"
            } else {
                next.status = rawStatus
                next.lastActivity = hs.lastActivity
            }
            next.statusSource = "hook"
            next.workspaceName = hs.workspaceName
            next.workspacePath = hs.workspacePath
            if !hs.modelName.isEmpty { next.modelName = hs.modelName }
            next.lastError = hs.lastError
            next.lastCompletedSummary = hs.lastCompletedSummary
            next.sessionStartTime = Date(timeIntervalSince1970: hs.sessionStartTime)
            next.turnStartTime = Date(timeIntervalSince1970: hs.turnStartTime)
            next.activeConversationId = hs.conversationId
        } else {
            next.status = previousProcessCount == 0 ? .starting : .idle
            next.statusSource = "process"
            next.lastActivity = "Running"
            next.sessionStartTime = store.snapshot.sessionStartTime ?? now
            if previousProcessCount == 0 {
                recordLocalTransition(type: "started", title: "AGY Started", detail: "Antigravity process detected", workspace: "")
            }
        }

        // Merge genuine hook events + real process-level transitions (no fabricated data)
        var merged = hookEvents + localTransitionEvents
        merged.sort(by: { $0.timestamp > $1.timestamp })
        var seenIds = Set<String>()
        next.recentActivity = merged.filter { seenIds.insert($0.id).inserted }.prefix(60).map { $0 }

        if let hsTok = hookSession?.tokens, hsTok.hasData {
            next.tokens = hsTok
        } else {
            next.tokens = tokenReader.readLatest(conversationId: next.activeConversationId)
        }
        next.quota = cachedQuota

        if procCount > 0 {
            fetchQuotaAsync(force: false)
        }

        if allowNotifications && store.config.notificationsEnabled {
            maybeNotifyTransition(from: previousStatus, oldProcCount: previousProcessCount, to: next)
        }

        previousStatus = next.status
        previousProcessCount = procCount
        store.snapshot = next
        store.now = now

        updateMenuBarButton()
        companionWC?.updateTouchBarControls()
    }

    private func recordLocalTransition(type: String, title: String, detail: String, workspace: String) {
        let now = Date().timeIntervalSince1970
        let ev = ActivityEvent(
            id: "\(Int(now * 1000))-local-\(type)",
            timestamp: now,
            type: type,
            title: title,
            detail: detail,
            workspaceName: workspace,
            conversationId: store.snapshot.activeConversationId
        )
        localTransitionEvents.insert(ev, at: 0)
        if localTransitionEvents.count > 20 {
            localTransitionEvents = Array(localTransitionEvents.prefix(20))
        }
    }

    private func maybeNotifyTransition(from oldStatus: AGYStatus, oldProcCount: Int, to next: LiveSnapshot) {
        let cfg = store.config
        var title = ""
        var body = ""
        var key = ""

        if oldProcCount > 0 && next.processCount == 0 && next.status == .offline {
            guard cfg.notifyAGYClosed else { return }
            title = "AGY Closed"
            body = next.workspaceName.isEmpty ? "Antigravity has closed." : "Antigravity closed (\(next.workspaceName))."
            key = "closed-\(Int(next.lastUpdated.timeIntervalSince1970 / 10))"
        } else {
            guard oldStatus != next.status else { return }
            switch next.status {
            case .completed:
                guard cfg.notifyTaskCompleted else { return }
                title = "Task Completed"
                body = next.workspaceName.isEmpty ? "Your Antigravity task finished." : "Completed in \(next.workspaceName)."
                key = "done-\(next.activeConversationId)-\(Int(next.lastUpdated.timeIntervalSince1970 / 10))"
            case .waiting:
                guard cfg.notifyWaitingForInput else { return }
                title = "Waiting for Input"
                body = next.lastActivity
                key = "wait-\(next.activeConversationId)-\(Int(next.lastUpdated.timeIntervalSince1970 / 10))"
            case .error:
                guard cfg.notifyErrorDetected else { return }
                title = "Error Detected"
                body = next.lastError.isEmpty ? "Antigravity encountered an error." : next.lastError
                key = "err-\(next.activeConversationId)-\(body.prefix(40))"
            default:
                return
            }
        }

        if key == lastNotificationKey && Date().timeIntervalSince(lastNotificationTime) < 15.0 {
            return
        }
        lastNotificationKey = key
        lastNotificationTime = Date()
        sendNotification(title: title, body: body)
    }

    private func sendNotification(title: String, body: String) {
        let escTitle = title.replacingOccurrences(of: "\"", with: "\\\"")
        let escBody = body.replacingOccurrences(of: "\"", with: "\\\"")
        let script = "display notification \"\(escBody)\" with title \"\(escTitle)\""
        DispatchQueue.global(qos: .utility).async {
            self.runAppleScript(script)
        }
    }

    private func fetchQuotaAsync(force: Bool) {
        if isFetchingQuota { return }
        if !force, let last = cachedQuota.lastFetched, Date().timeIntervalSince(last) < 300.0 {
            return
        }
        guard let agyBin = detectAGYBinaryPath() else { return }
        isFetchingQuota = true

        DispatchQueue.global(qos: .utility).async { [weak self] in
            defer {
                Task { @MainActor [weak self] in self?.isFetchingQuota = false }
            }
            let task = Process()
            task.executableURL = URL(fileURLWithPath: agyBin)
            task.arguments = ["usage", "--json"]
            let pipe = Pipe()
            task.standardOutput = pipe
            task.standardError = FileHandle.nullDevice
            do {
                try task.run()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                task.waitUntilExit()
                guard task.terminationStatus == 0,
                      let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let cmd = root["command"] as? [String: Any],
                      let cdata = cmd["data"] as? [String: Any],
                      let groups = cdata["groups"] as? [[String: Any]] else {
                    return
                }
                var q5: Int? = nil
                var qw: Int? = nil
                for g in groups {
                    if let name = g["name"] as? String, name.contains("Gemini"),
                       let buckets = g["buckets"] as? [[String: Any]] {
                        for b in buckets {
                            let win = (b["window"] as? String) ?? ""
                            if let frac = b["remaining_fraction"] as? Double {
                                let pct = Int((frac * 100.0).rounded())
                                if win == "5h" { q5 = pct }
                                if win == "weekly" { qw = pct }
                            }
                        }
                    }
                }
                let finalQ5 = q5
                let finalQW = qw
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.cachedQuota = QuotaInfo(gemini5hPercent: finalQ5, geminiWeeklyPercent: finalQW, lastFetched: Date())
                    self.store.snapshot.quota = self.cachedQuota
                    self.updateMenuBarButton()
                    self.companionWC?.updateTouchBarControls()
                }
            } catch {
                Task { @MainActor [weak self] in
                    self?.logDebug("Quota fetch error: \(error)")
                }
            }
        }
    }

    private func readConfiguredModel() -> String {
        let path = (NSHomeDirectory() as NSString).appendingPathComponent(".gemini/antigravity-cli/settings.json")
        guard let data = FileManager.default.contents(atPath: path),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let m = obj["model"] as? String else {
            return "Default"
        }
        return m
    }

    // MARK: - Menu Bar UI (Clean & Minimalist)

    private func updateMenuBarButton() {
        guard let button = statusItem.button else { return }
        let cfg = store.config
        let snap = store.snapshot

        if !cfg.monitoringEnabled {
            button.title = "⏸ AGY"
            button.toolTip = "AGY Companion — Monitoring Paused"
            return
        }

        var parts = ["\(snap.status.shortDot) AGY"]
        if snap.status.isActiveWork, let start = snap.turnStartTime {
            parts.append(formatCompactDuration(Date().timeIntervalSince(start)))
        } else if snap.status == .error {
            parts.append("Error")
        }
        if cfg.showTokensInMenuBar && snap.tokens.hasData {
            let tokVal = snap.tokens.context > 0 ? snap.tokens.context : snap.tokens.total
            parts.append(formatTokens(tokVal))
        }
        if cfg.showWorkspaceInMenuBar && !snap.workspaceName.isEmpty {
            parts.append("[\(snap.workspaceName)]")
        }
        button.title = parts.joined(separator: " ")
        button.toolTip = "AGY Status: \(snap.status.displayName) — \(snap.lastActivity)"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let snap = store.snapshot
        let cfg = store.config

        let header = NSMenuItem(title: "\(snap.status.shortDot) AGY: \(snap.status.displayName)", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if !snap.workspaceName.isEmpty {
            let wsItem = NSMenuItem(title: "Workspace: \(snap.workspaceName)", action: nil, keyEquivalent: "")
            wsItem.isEnabled = false
            menu.addItem(wsItem)
        }

        if let start = snap.turnStartTime, snap.status.isActiveWork {
            let durItem = NSMenuItem(title: "Session: \(formatDuration(Date().timeIntervalSince(start)))", action: nil, keyEquivalent: "")
            durItem.isEnabled = false
            menu.addItem(durItem)
        }

        if !snap.lastError.isEmpty {
            let errItem = NSMenuItem(title: "Error: \(String(snap.lastError.prefix(46)))", action: #selector(showActivity), keyEquivalent: "")
            errItem.target = self
            menu.addItem(errItem)
        }

        menu.addItem(.separator())

        let dashItem = NSMenuItem(title: "Open Dashboard (⌃⌥A)", action: #selector(showOverview), keyEquivalent: "")
        dashItem.target = self
        menu.addItem(dashItem)

        let focusItem = NSMenuItem(title: "Focus Antigravity", action: #selector(focusAntigravity), keyEquivalent: "f")
        focusItem.target = self
        focusItem.isEnabled = snap.agyInstalled
        menu.addItem(focusItem)

        let openItem = NSMenuItem(title: "Open Antigravity in Folder…", action: #selector(chooseProjectAndLaunch), keyEquivalent: "o")
        openItem.target = self
        openItem.isEnabled = snap.agyInstalled
        menu.addItem(openItem)

        let homeItem = NSMenuItem(title: "Launch in Home (~)", action: #selector(launchInHome), keyEquivalent: "h")
        homeItem.target = self
        homeItem.isEnabled = snap.agyInstalled
        menu.addItem(homeItem)

        if !snap.workspacePath.isEmpty {
            let wsOpen = NSMenuItem(title: "Reveal Workspace in Finder", action: #selector(openCurrentWorkspace), keyEquivalent: "")
            wsOpen.target = self
            menu.addItem(wsOpen)
        }

        menu.addItem(.separator())

        let refreshItem = NSMenuItem(title: "Refresh Status", action: #selector(forceRefresh), keyEquivalent: "r")
        refreshItem.target = self
        menu.addItem(refreshItem)

        let toggleMonItem = NSMenuItem(title: cfg.monitoringEnabled ? "Pause Monitoring" : "Resume Monitoring", action: #selector(toggleMonitoring), keyEquivalent: "")
        toggleMonItem.target = self
        menu.addItem(toggleMonItem)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit AGY Companion", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc func toggleCompanionWindow() {
        guard let wc = companionWC, let win = wc.window else { return }
        if win.isVisible && NSApp.isActive {
            win.orderOut(nil)
        } else {
            wc.showWindow()
        }
    }

    @objc func showOverview() { companionWC?.showWindow(section: .overview) }
    @objc func showSessions() { companionWC?.showWindow(section: .sessions) }
    @objc func showActivity() { companionWC?.showWindow(section: .activity) }
    @objc func openSettings() { companionWC?.showWindow(section: .settings) }

    @objc func focusAntigravity() {
        runAppleScript("""
        tell application "Terminal"
            activate
        end tell
        """)
    }

    @objc func openCurrentWorkspace() {
        openWorkspace(path: store.snapshot.workspacePath)
    }

    func openWorkspace(path: String) {
        guard !path.isEmpty else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    @objc func chooseProjectAndLaunch() {
        NSApp.activate(ignoringOtherApps: true)
        let openPanel = NSOpenPanel()
        openPanel.title = "Open Project with Antigravity"
        openPanel.prompt = "Open Antigravity"
        openPanel.canChooseFiles = false
        openPanel.canChooseDirectories = true
        openPanel.canCreateDirectories = true
        openPanel.allowsMultipleSelection = false
        openPanel.directoryURL = URL(fileURLWithPath: (NSHomeDirectory() as NSString).appendingPathComponent("Desktop"))

        if openPanel.runModal() == .OK, let selectedURL = openPanel.url {
            openTerminalInFolder(path: selectedURL.path)
            store.showToast("Launching Antigravity in \(selectedURL.lastPathComponent)")
        }
    }

    @objc func launchInHome() {
        openTerminalInFolder(path: NSHomeDirectory())
    }

    @objc func selectModel() {
        let scriptPath = (baseDir as NSString).appendingPathComponent("select_model_dialog.sh")
        guard FileManager.default.isExecutableFile(atPath: scriptPath) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/bin/bash")
            task.arguments = [scriptPath]
            try? task.run()
            task.waitUntilExit()
            Task { @MainActor in
                self.forceRefresh()
            }
        }
    }

    @objc func forceRefresh() {
        store.isRefreshing = true
        refreshState(allowNotifications: false)
        fetchQuotaAsync(force: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.store.isRefreshing = false
            self?.store.showToast("Status updated")
        }
    }

    @objc func toggleMonitoring() {
        store.updateConfig { $0.monitoringEnabled.toggle() }
    }

    func applyConfig(_ newConfig: CompanionConfig) {
        companionWC?.applyAppearance(newConfig.appearance)
        syncLaunchAgent()
        if newConfig.monitoringEnabled {
            startMonitoring()
        } else {
            stopMonitoring()
            updateMenuBarButton()
            companionWC?.updateTouchBarControls()
        }
    }

    func resetMonitoringState() {
        try? FileManager.default.removeItem(atPath: statePath)
        localTransitionEvents.removeAll()
        tokenReader.clearCache()
        previousStatus = .unknown
        refreshState(allowNotifications: false)
        store.showToast("Monitoring state cleared")
        logDebug("Monitoring state reset by user.")
    }

    func deleteSession(conversationId: String) {
        guard FileManager.default.fileExists(atPath: statePath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: statePath)),
              var decoded = try? JSONDecoder().decode(HookStateFile.self, from: data) else {
            return
        }

        decoded.sessions?.removeValue(forKey: conversationId)
        decoded.recentActivity?.removeAll(where: { $0.conversationId == conversationId })
        localTransitionEvents.removeAll(where: { $0.conversationId == conversationId })

        if decoded.activeConversationId == conversationId {
            decoded.activeConversationId = decoded.sessions?.values.max(by: { $0.updatedAt < $1.updatedAt })?.conversationId
        }
        decoded.updatedAt = Date().timeIntervalSince1970

        if writeHookState(decoded) {
            tokenReader.clearCache()
            refreshState(allowNotifications: false)
            store.showToast("Session removed")
            logDebug("Deleted cached session \(conversationId.prefix(8))")
        }
    }

    func clearInactiveSessions() {
        guard FileManager.default.fileExists(atPath: statePath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: statePath)),
              var decoded = try? JSONDecoder().decode(HookStateFile.self, from: data) else {
            return
        }

        let activeId = store.snapshot.processCount > 0 ? store.snapshot.activeConversationId : ""
        let beforeCount = decoded.sessions?.count ?? 0

        if !activeId.isEmpty, let activeSession = decoded.sessions?[activeId] {
            decoded.sessions = [activeId: activeSession]
            decoded.activeConversationId = activeId
            decoded.recentActivity = decoded.recentActivity?.filter { $0.conversationId == activeId }
            localTransitionEvents = localTransitionEvents.filter { $0.conversationId == activeId }
        } else {
            decoded.sessions = [:]
            decoded.activeConversationId = nil
            decoded.recentActivity = []
            localTransitionEvents.removeAll()
        }
        decoded.updatedAt = Date().timeIntervalSince1970

        let removed = max(0, beforeCount - (decoded.sessions?.count ?? 0))
        if writeHookState(decoded) {
            tokenReader.clearCache()
            refreshState(allowNotifications: false)
            store.showToast(removed == 1 ? "Removed 1 unused session" : "Removed \(removed) unused sessions")
            logDebug("Cleared \(removed) inactive sessions.")
        }
    }

    @discardableResult
    private func writeHookState(_ state: HookStateFile) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        guard let encoded = try? encoder.encode(state) else { return false }
        let url = URL(fileURLWithPath: statePath)
        do {
            try encoded.write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: statePath)
            return true
        } catch {
            logDebug("Failed to write state.json: \(error)")
            return false
        }
    }

    func resetConfiguration() {
        let defaults = CompanionConfig()
        store.config = defaults
        defaults.save()
        applyConfig(defaults)
        store.showToast("Configuration reset to defaults")
        logDebug("Configuration reset to defaults.")
    }

    func buildDiagnosticsText() -> String {
        let snap = store.snapshot
        let cfg = store.config
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.0"
        return """
        AGY Touch Bar Companion Diagnostics
        -----------------------------------
        App Version:        \(version)
        macOS:              \(ProcessInfo.processInfo.operatingSystemVersionString)
        AGY Binary:         \(detectAGYBinaryPath() ?? "Not Found")
        Current Status:     \(snap.status.displayName) (\(snap.statusSource))
        Monitoring:         \(cfg.monitoringEnabled ? (snap.monitorConnected ? "Connected" : "Disconnected") : "Paused")
        Poll Interval:      \(Int(cfg.pollIntervalSeconds))s
        Auto Recovery:      \(cfg.autoRecovery ? "Enabled" : "Disabled")
        Active Processes:   \(snap.processCount)
        Tracked Sessions:   \(snap.sessionCount)
        Workspace:          \(snap.workspaceName.isEmpty ? "None" : snap.workspaceName)
        Model:              \(snap.modelName.isEmpty ? "Default" : snap.modelName)
        Last Error:         \(snap.lastError.isEmpty ? "None" : snap.lastError)
        Monitor Error:      \(snap.monitorError.isEmpty ? "None" : snap.monitorError)
        Generated At:       \(ISO8601DateFormatter().string(from: Date()))
        """
    }

    func copyDiagnostics() {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(buildDiagnosticsText(), forType: .string)
        store.showToast("Diagnostics copied to clipboard")
    }

    func exportLogs() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.title = "Export AGY Companion Logs"
        panel.nameFieldStringValue = "agy-companion-diagnostics.txt"
        panel.canCreateDirectories = true

        if panel.runModal() == .OK, let dest = panel.url {
            var content = buildDiagnosticsText()
            if let debugLog = try? String(contentsOfFile: debugLogPath, encoding: .utf8), !debugLog.isEmpty {
                content += "\n\n--- Debug Log ---\n" + debugLog
            } else {
                content += "\n\n--- Debug Log ---\n(No debug log entries recorded)\n"
            }
            do {
                try content.write(to: dest, atomically: true, encoding: .utf8)
                store.showToast("Logs exported")
            } catch {
                store.showToast("Could not export logs")
            }
        }
    }

    private func syncLaunchAgent() {
        let fm = FileManager.default
        if store.config.launchAtLogin {
            let dir = (launchAgentPath as NSString).deletingLastPathComponent
            try? fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
            let appBinary = (NSHomeDirectory() as NSString).appendingPathComponent("Applications/AntigravityMenuBar.app/Contents/MacOS/AntigravityMenuBar")
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
                <key>Label</key>
                <string>com.antigravity.menubar</string>
                <key>ProgramArguments</key>
                <array>
                    <string>\(appBinary)</string>
                </array>
                <key>RunAtLoad</key>
                <true/>
                <key>KeepAlive</key>
                <dict>
                    <key>SuccessfulExit</key>
                    <false/>
                </dict>
                <key>ProcessType</key>
                <string>Interactive</string>
            </dict>
            </plist>
            """
            try? plist.write(toFile: launchAgentPath, atomically: true, encoding: .utf8)
        } else {
            try? fm.removeItem(atPath: launchAgentPath)
        }
    }

    func openTerminalInFolder(path: String) {
        let escapedPath = path.replacingOccurrences(of: "\"", with: "\\\"")
        let script = """
        tell application "Terminal"
            activate
            do script "cd \\\"\(escapedPath)\\\" && agy"
        end tell
        """
        runAppleScript(script)
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }

    @discardableResult
    nonisolated func runAppleScript(_ script: String) -> Bool {
        var error: NSDictionary?
        if let scriptObject = NSAppleScript(source: script) {
            scriptObject.executeAndReturnError(&error)
            return error == nil
        }
        return false
    }

    private func logDebug(_ msg: String) {
        guard store.config.debugLogging else { return }
        let ts = ISO8601DateFormatter().string(from: Date())
        let line = "[\(ts)] [app] \(msg)\n"
        if let data = line.data(using: .utf8) {
            if FileManager.default.fileExists(atPath: debugLogPath),
               let fh = FileHandle(forWritingAtPath: debugLogPath) {
                fh.seekToEndOfFile()
                fh.write(data)
                fh.closeFile()
            } else {
                try? data.write(to: URL(fileURLWithPath: debugLogPath))
            }
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
