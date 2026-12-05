import Cocoa
import SwiftUI

// MARK: - Touch Bar Item Identifiers

extension NSTouchBarItem.Identifier {
    static let agyBrand         = NSTouchBarItem.Identifier("com.antigravity.tb.brand")
    static let statusIndicator  = NSTouchBarItem.Identifier("com.antigravity.tb.status")
    static let sessionTimer     = NSTouchBarItem.Identifier("com.antigravity.tb.timer")
    static let actionsPopover   = NSTouchBarItem.Identifier("com.antigravity.tb.actions")

    // Popover expanded action items
    static let actionFocus      = NSTouchBarItem.Identifier("com.antigravity.tb.act.focus")
    static let actionOpen       = NSTouchBarItem.Identifier("com.antigravity.tb.act.open")
    static let actionRefresh    = NSTouchBarItem.Identifier("com.antigravity.tb.act.refresh")
    static let actionToggleMon  = NSTouchBarItem.Identifier("com.antigravity.tb.act.toggleMon")
}

// MARK: - Main Companion Window & Touch Bar Controller

@MainActor
final class CompanionWindowController: NSWindowController, NSTouchBarDelegate {
    let store: CompanionStore
    weak var appDelegate: AppDelegate?

    private var tbStatusButton: NSButton?
    private var tbTimerButton: NSButton?
    private var tbActionsPopover: NSPopoverTouchBarItem?
    private var tbFocusButton: NSButton?
    private var tbRefreshButton: NSButton?
    private var tbToggleMonButton: NSButton?
    private var lastTouchBarEnabled: Bool

    init(store: CompanionStore, appDelegate: AppDelegate) {
        self.store = store
        self.appDelegate = appDelegate
        self.lastTouchBarEnabled = store.config.touchBarEnabled

        let rootView = CompanionRootView(store: store)
        let hostingController = NSHostingController(rootView: rootView)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 780, height: 540),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "AGY Touch Bar Companion"
        window.contentViewController = hostingController
        window.minSize = NSSize(width: 660, height: 460)
        window.setFrameAutosaveName("AGYCompanionMainWindow")
        window.isReleasedWhenClosed = false
        window.center()

        super.init(window: window)
        applyAppearance(store.config.appearance)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) not supported")
    }

    func applyAppearance(_ mode: AppearanceMode) {
        window?.appearance = mode.nsAppearance
        NSApp.appearance = mode.nsAppearance
    }

    func showWindow(section: NavSection? = nil) {
        if let section {
            store.selectedSection = section
        }
        applyAppearance(store.config.appearance)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        updateTouchBarControls()
    }

    func updateTouchBarControls() {
        let cfg = store.config
        let snap = store.snapshot

        // Rebuild Touch Bar if enabled setting toggled
        if cfg.touchBarEnabled != lastTouchBarEnabled {
            lastTouchBarEnabled = cfg.touchBarEnabled
            self.touchBar = nil
            window?.touchBar = nil
        }

        guard cfg.touchBarEnabled else { return }

        // 1. Status Button (Highest Priority)
        if let statusBtn = tbStatusButton {
            if !cfg.monitoringEnabled {
                statusBtn.title = cfg.showStatusIndicatorOnTouchBar ? "⏸ Paused" : "Paused"
                statusBtn.bezelColor = NSColor(white: 0.22, alpha: 1.0)
            } else {
                let titleText = cfg.showStatusIndicatorOnTouchBar
                    ? "\(snap.status.shortDot) \(snap.status.compactLabel)"
                    : snap.status.compactLabel
                statusBtn.title = titleText
                switch snap.status {
                case .error:
                    statusBtn.bezelColor = NSColor.systemRed.withAlphaComponent(0.75)
                case .working:
                    statusBtn.bezelColor = NSColor.systemYellow.withAlphaComponent(0.32)
                case .processing, .waiting:
                    statusBtn.bezelColor = NSColor.systemOrange.withAlphaComponent(0.45)
                case .idle, .completed:
                    statusBtn.bezelColor = NSColor.systemGreen.withAlphaComponent(0.30)
                default:
                    statusBtn.bezelColor = NSColor(white: 0.20, alpha: 1.0)
                }
            }
            statusBtn.setAccessibilityLabel("AGY status: \(snap.status.displayName)")
        }

        // 2. Session Timer Button (Second Priority)
        if let timerBtn = tbTimerButton {
            var parts: [String] = []
            if cfg.showElapsedOnTouchBar {
                if let start = snap.turnStartTime, snap.status.isActiveWork {
                    parts.append("⏱ \(formatCompactDuration(Date().timeIntervalSince(start)))")
                } else if let start = snap.sessionStartTime, snap.status != .offline {
                    parts.append("⏱ \(formatCompactDuration(Date().timeIntervalSince(start)))")
                }
            }
            if cfg.showTokensOnTouchBar && snap.tokens.hasData {
                let tok = snap.tokens.context > 0 ? snap.tokens.context : snap.tokens.total
                parts.append(formatTokens(tok))
            }
            if parts.isEmpty {
                timerBtn.title = "—"
                timerBtn.isHidden = !cfg.showElapsedOnTouchBar
            } else {
                timerBtn.title = parts.joined(separator: " • ")
                timerBtn.isHidden = false
            }
            timerBtn.setAccessibilityLabel("Session timer: \(timerBtn.title)")
        }

        // 3. Actions Popover Controls
        if let toggleBtn = tbToggleMonButton {
            toggleBtn.title = cfg.monitoringEnabled ? "Pause" : "Resume"
            toggleBtn.setAccessibilityLabel(cfg.monitoringEnabled ? "Pause monitoring" : "Resume monitoring")
        }
    }

    // MARK: - NSTouchBarDelegate (Glanceable Default Layout)
    // Layout: [ AGY ] [ Status: Working ] [ Timer ] [ Actions ]

    override func makeTouchBar() -> NSTouchBar? {
        guard store.config.touchBarEnabled else { return nil }
        let bar = NSTouchBar()
        bar.delegate = self
        bar.defaultItemIdentifiers = [
            .agyBrand,
            .statusIndicator,
            .sessionTimer,
            .actionsPopover
        ]
        return bar
    }

    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        switch identifier {
        case .agyBrand:
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.visibilityPriority = .low
            let btn = NSButton(title: "AGY", target: self, action: #selector(onBrandTapped))
            btn.bezelColor = NSColor(white: 0.16, alpha: 1.0)
            btn.setAccessibilityLabel("Open AGY Companion")
            item.view = btn
            return item

        case .statusIndicator:
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.visibilityPriority = .high
            let btn = NSButton(title: "⚪ Offline", target: self, action: #selector(onStatusTapped))
            btn.bezelColor = NSColor(white: 0.20, alpha: 1.0)
            btn.setAccessibilityLabel("Antigravity status")
            item.view = btn
            tbStatusButton = btn
            DispatchQueue.main.async { [weak self] in self?.updateTouchBarControls() }
            return item

        case .sessionTimer:
            let item = NSCustomTouchBarItem(identifier: identifier)
            item.visibilityPriority = .normal
            let btn = NSButton(title: "—", target: self, action: #selector(onTimerTapped))
            btn.bezelColor = NSColor(white: 0.18, alpha: 1.0)
            btn.setAccessibilityLabel("Session duration")
            item.view = btn
            tbTimerButton = btn
            DispatchQueue.main.async { [weak self] in self?.updateTouchBarControls() }
            return item

        case .actionsPopover:
            let pop = NSPopoverTouchBarItem(identifier: identifier)
            pop.visibilityPriority = .normal
            pop.collapsedRepresentationLabel = "Actions"
            pop.collapsedRepresentationImage = NSImage(systemSymbolName: "bolt.fill", accessibilityDescription: "Quick Actions")
            pop.showsCloseButton = true

            let expandedBar = NSTouchBar()
            expandedBar.delegate = self
            expandedBar.defaultItemIdentifiers = [
                .actionFocus,
                .actionOpen,
                .actionRefresh,
                .actionToggleMon
            ]
            pop.popoverTouchBar = expandedBar
            tbActionsPopover = pop
            return pop

        case .actionFocus:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "Focus AGY", target: self, action: #selector(onFocusTapped))
            btn.setAccessibilityLabel("Focus Antigravity Terminal")
            item.view = btn
            tbFocusButton = btn
            return item

        case .actionOpen:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "Open…", target: self, action: #selector(onOpenTapped))
            btn.setAccessibilityLabel("Open Antigravity in a project folder")
            item.view = btn
            return item

        case .actionRefresh:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: "↻ Refresh", target: self, action: #selector(onRefreshTapped))
            btn.setAccessibilityLabel("Refresh Antigravity status")
            item.view = btn
            tbRefreshButton = btn
            return item

        case .actionToggleMon:
            let item = NSCustomTouchBarItem(identifier: identifier)
            let btn = NSButton(title: store.config.monitoringEnabled ? "Pause" : "Resume", target: self, action: #selector(onToggleMonitorTapped))
            btn.setAccessibilityLabel("Toggle monitoring")
            item.view = btn
            tbToggleMonButton = btn
            return item

        default:
            return nil
        }
    }

    // MARK: - Touch Bar Actions with Immediate Tactile/Visual Feedback

    @objc private func onBrandTapped() {
        showWindow(section: .overview)
    }

    @objc private func onStatusTapped() {
        if !store.snapshot.lastError.isEmpty || !store.snapshot.monitorError.isEmpty {
            showWindow(section: .activity)
        } else {
            showWindow(section: .overview)
        }
    }

    @objc private func onTimerTapped() {
        showWindow(section: .sessions)
    }

    @objc private func onFocusTapped() {
        appDelegate?.focusAntigravity()
        flashButton(tbFocusButton, temporaryTitle: "✓ Focused", restoreTitle: "Focus AGY")
    }

    @objc private func onOpenTapped() {
        tbActionsPopover?.dismissPopover(nil)
        appDelegate?.chooseProjectAndLaunch()
    }

    @objc private func onRefreshTapped() {
        appDelegate?.forceRefresh()
        flashButton(tbRefreshButton, temporaryTitle: "✓ Updated", restoreTitle: "↻ Refresh")
    }

    @objc private func onToggleMonitorTapped() {
        appDelegate?.toggleMonitoring()
        updateTouchBarControls()
    }

    private func flashButton(_ button: NSButton?, temporaryTitle: String, restoreTitle: String) {
        guard let btn = button else { return }
        btn.title = temporaryTitle
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) {
            btn.title = restoreTitle
        }
    }
}
