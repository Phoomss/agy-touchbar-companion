import SwiftUI

// MARK: - Root Navigation Shell

struct CompanionRootView: View {
    @ObservedObject var store: CompanionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                // App Identity Header in Sidebar
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(0.16))
                            .frame(width: 30, height: 30)
                        Image(systemName: "sparkles")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                    VStack(alignment: .leading, spacing: 1) {
                        Text("AGY Companion")
                            .font(.headline)
                            .lineLimit(1)
                        Text("Touch Bar & Menu Bar")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 10)

                List(NavSection.allCases, selection: Binding(
                    get: { Optional(store.selectedSection) },
                    set: { if let v = $0 { store.selectedSection = v } }
                )) { section in
                    Label(section.rawValue, systemImage: section.icon)
                        .tag(section)
                        .accessibilityLabel(section.rawValue)
                }
                .listStyle(.sidebar)
            }
            .navigationSplitViewColumnWidth(min: 175, ideal: 195, max: 230)
        } detail: {
            ZStack(alignment: .bottom) {
                VStack(spacing: 0) {
                    HeaderBar(store: store)
                    Divider()
                    Group {
                        switch store.selectedSection {
                        case .overview:
                            OverviewView(store: store)
                        case .sessions:
                            SessionsView(store: store)
                        case .activity:
                            ActivityView(store: store)
                        case .settings:
                            SettingsView(store: store)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .background(Design.windowBackground)

                if let toast = store.toastMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        Text(toast)
                            .font(.callout.weight(.medium))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.regularMaterial, in: Capsule())
                    .overlay(
                        Capsule().strokeBorder(Design.subtleBorder, lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .padding(.bottom, 16)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                    .accessibilityLabel(toast)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: store.toastMessage)
        }
        .frame(minWidth: 660, minHeight: 460)
    }
}

// MARK: - Top Header Bar

struct HeaderBar: View {
    @ObservedObject var store: CompanionStore

    var body: some View {
        HStack(spacing: 12) {
            Text(store.selectedSection.rawValue)
                .font(.title2.weight(.semibold))
                .accessibilityAddTraits(.isHeader)

            Spacer()

            MonitoringBadge(
                enabled: store.config.monitoringEnabled,
                connected: store.snapshot.monitorConnected,
                hasError: !store.snapshot.monitorError.isEmpty
            )

            if store.selectedSection != .settings {
                Button {
                    store.selectedSection = .settings
                } label: {
                    Image(systemName: "gearshape")
                        .font(.body)
                }
                .buttonStyle(.borderless)
                .help("Open Settings (⌘4)")
                .accessibilityLabel("Open Settings")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }
}

// MARK: - 1. Overview (Main Dashboard)

struct OverviewView: View {
    @ObservedObject var store: CompanionStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sessionDurationText: String {
        let s = store.snapshot
        if let start = s.turnStartTime, s.status.isActiveWork {
            return formatDuration(store.now.timeIntervalSince(start))
        } else if let start = s.sessionStartTime, s.status != .offline {
            return formatDuration(store.now.timeIntervalSince(start))
        }
        return "—"
    }

    private var workspaceDisplay: String {
        let ws = store.snapshot.workspaceName
        return ws.isEmpty ? "No active workspace" : ws
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                // Contextual Alerts (Only shown when needed)
                if !store.snapshot.agyInstalled {
                    InlineNoticeBanner(
                        icon: "exclamationmark.triangle.fill",
                        title: "Antigravity CLI Not Found",
                        message: "Antigravity wasn't detected in ~/.local/bin/agy or your standard PATH. Install Antigravity CLI to launch and monitor sessions.",
                        tint: .orange
                    )
                }

                if store.config.monitoringEnabled && (!store.snapshot.monitorConnected || !store.snapshot.monitorError.isEmpty) {
                    InlineNoticeBanner(
                        icon: "wifi.exclamationmark",
                        title: "Monitoring Disconnected",
                        message: store.snapshot.monitorError.isEmpty
                            ? "The background status watcher lost connection."
                            : store.snapshot.monitorError,
                        tint: .red,
                        actionTitle: "Reconnect",
                        action: { store.onReconnectMonitor?() }
                    )
                }

                if !store.snapshot.lastError.isEmpty {
                    InlineNoticeBanner(
                        icon: "exclamationmark.octagon.fill",
                        title: "Antigravity Reported an Error",
                        message: store.snapshot.lastError,
                        tint: .red,
                        actionTitle: "View Activity",
                        action: { store.selectedSection = .activity }
                    )
                }

                // Main Status Card (Most Prominent Element)
                MainStatusCard(
                    snapshot: store.snapshot,
                    config: store.config,
                    sessionDuration: sessionDurationText,
                    workspaceDisplay: workspaceDisplay,
                    now: store.now
                )

                // Quick Actions
                VStack(alignment: .leading, spacing: Design.itemSpacing) {
                    Text("Quick Actions")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    LazyVGrid(columns: [
                        GridItem(.flexible(), spacing: 10),
                        GridItem(.flexible(), spacing: 10)
                    ], spacing: 10) {
                        QuickActionButton(
                            title: "Open Antigravity",
                            subtitle: "Choose a project folder",
                            icon: "folder.badge.plus",
                            disabled: !store.snapshot.agyInstalled
                        ) {
                            store.onOpenAntigravity?()
                        }

                        QuickActionButton(
                            title: "Focus Antigravity",
                            subtitle: "Bring Terminal to front",
                            icon: "macwindow",
                            disabled: !store.snapshot.agyInstalled
                        ) {
                            store.onFocusAntigravity?()
                        }

                        QuickActionButton(
                            title: store.isRefreshing ? "Refreshing…" : "Refresh Status",
                            subtitle: "Check live session state",
                            icon: "arrow.clockwise",
                            isBusy: store.isRefreshing
                        ) {
                            store.onRefreshStatus?()
                        }

                        QuickActionButton(
                            title: "View Session Details",
                            subtitle: "Workspace, model & usage",
                            icon: "doc.text.magnifyingglass"
                        ) {
                            store.selectedSection = .sessions
                        }
                    }
                }

                // Recent Activity
                VStack(alignment: .leading, spacing: Design.itemSpacing) {
                    HStack {
                        Text("Recent Activity")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if !store.snapshot.recentActivity.isEmpty {
                            Button("View All") {
                                store.selectedSection = .activity
                            }
                            .buttonStyle(.link)
                            .font(.subheadline)
                        }
                    }

                    VStack(spacing: 0) {
                        let items = Array(store.snapshot.recentActivity.prefix(5))
                        if items.isEmpty {
                            EmptyStateView(
                                icon: "clock",
                                title: "No Recent Activity",
                                message: "Events will appear here automatically as Antigravity starts, processes tasks, or finishes work."
                            )
                        } else {
                            ForEach(Array(items.enumerated()), id: \.element.id) { index, event in
                                ActivityRowView(event: event, now: store.now)
                                if index < items.count - 1 {
                                    Divider().padding(.leading, 38)
                                }
                            }
                        }
                    }
                    .surfaceCard(padding: 0)
                }
            }
            .padding(20)
        }
    }
}

struct MainStatusCard: View {
    let snapshot: LiveSnapshot
    let config: CompanionConfig
    let sessionDuration: String
    let workspaceDisplay: String
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("AGY Status")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Image(systemName: snapshot.status.sfSymbol)
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(snapshot.status.semanticColor)
                        Text(snapshot.status.displayName)
                            .font(.title.weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("AGY Status: \(snapshot.status.displayName)")

                    Text(snapshot.status.plainDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                StatusPillView(status: snapshot.status)
            }

            Divider()

            HStack(spacing: 16) {
                MetadataItem(
                    title: "Workspace",
                    value: workspaceDisplay,
                    icon: "folder"
                )
                MetadataItem(
                    title: "Session",
                    value: sessionDuration,
                    icon: "timer",
                    monospaced: true
                )
                MetadataItem(
                    title: "Last Update",
                    value: formatRelativeTime(snapshot.lastUpdated, relativeTo: now),
                    icon: "clock",
                    monospaced: true
                )
            }

            // Subtle compact telemetry footer when available
            if snapshot.tokens.hasData || snapshot.quota.hasData || !snapshot.modelName.isEmpty {
                Divider()
                HStack(spacing: 16) {
                    if !snapshot.modelName.isEmpty {
                        Label(snapshot.modelName, systemImage: "cpu")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    if snapshot.tokens.hasData {
                        let tok = snapshot.tokens.context > 0 ? snapshot.tokens.context : snapshot.tokens.total
                        Label("Context: \(formatTokens(tok)) tokens", systemImage: "circle.hexagongrid")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    if let q5 = snapshot.quota.gemini5hPercent {
                        Label("5h Quota: \(q5)%", systemImage: "gauge.with.dots.needle.67percent")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .surfaceCard(padding: 18)
    }
}

struct QuickActionButton: View {
    let title: String
    let subtitle: String
    let icon: String
    var disabled: Bool = false
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.accentColor.opacity(disabled ? 0.06 : 0.12))
                        .frame(width: 34, height: 34)
                    if isBusy {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: icon)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(disabled ? Color.secondary : Color.accentColor)
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(disabled ? .secondary : .primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: Design.smallCornerRadius, style: .continuous)
                    .fill(Design.surfaceColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.smallCornerRadius, style: .continuous)
                    .strokeBorder(Design.subtleBorder, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled || isBusy)
        .accessibilityLabel(title)
        .accessibilityHint(subtitle)
    }
}

// MARK: - 2. Sessions View

struct SessionsView: View {
    @ObservedObject var store: CompanionStore
    @State private var showClearUnusedConfirm = false
    @State private var sessionPendingDelete: SessionState? = nil

    private func isSessionActive(_ session: SessionState) -> Bool {
        session.conversationId == store.snapshot.activeConversationId && store.snapshot.processCount > 0
    }

    private var inactiveSessionCount: Int {
        store.snapshot.sessions.filter { !isSessionActive($0) }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                // Current Session Details
                VStack(alignment: .leading, spacing: Design.itemSpacing) {
                    Text("Current Session")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    if store.snapshot.status == .offline && store.snapshot.workspacePath.isEmpty {
                        VStack {
                            EmptyStateView(
                                icon: "terminal",
                                title: "No Active Session",
                                message: "Launch Antigravity in a project folder to view live session details, workspace info, and token usage.",
                                actionTitle: store.snapshot.agyInstalled ? "Open Antigravity" : nil,
                                action: store.snapshot.agyInstalled ? { store.onOpenAntigravity?() } : nil
                            )
                        }
                        .surfaceCard(padding: 0)
                    } else {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(store.snapshot.workspaceName.isEmpty ? "Default Workspace" : store.snapshot.workspaceName)
                                        .font(.title3.weight(.semibold))
                                    if !store.snapshot.workspacePath.isEmpty {
                                        Text(store.snapshot.workspacePath)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                }
                                Spacer()
                                StatusPillView(status: store.snapshot.status, compact: true)
                            }

                            Divider()

                            LazyVGrid(columns: [
                                GridItem(.flexible()),
                                GridItem(.flexible()),
                                GridItem(.flexible())
                            ], spacing: 12) {
                                MetadataItem(
                                    title: "Model",
                                    value: store.snapshot.modelName.isEmpty ? "Default" : store.snapshot.modelName,
                                    icon: "cpu"
                                )
                                MetadataItem(
                                    title: "Last Activity",
                                    value: store.snapshot.lastActivity,
                                    icon: "waveform.path.ecg"
                                )
                                MetadataItem(
                                    title: "Active Processes",
                                    value: "\(store.snapshot.processCount)",
                                    icon: "app.connected.to.app.below.fill",
                                    monospaced: true
                                )
                            }

                            if store.snapshot.tokens.hasData {
                                Divider()
                                HStack(spacing: 16) {
                                    MetadataItem(title: "Input Tokens", value: formatTokens(store.snapshot.tokens.input), icon: "arrow.down.circle", monospaced: true)
                                    MetadataItem(title: "Output Tokens", value: formatTokens(store.snapshot.tokens.output), icon: "arrow.up.circle", monospaced: true)
                                    MetadataItem(title: "Context Window", value: formatTokens(store.snapshot.tokens.context), icon: "circle.hexagongrid", monospaced: true)
                                }
                            }

                            if let q5 = store.snapshot.quota.gemini5hPercent, let qw = store.snapshot.quota.geminiWeeklyPercent {
                                Divider()
                                HStack(spacing: 16) {
                                    MetadataItem(title: "5-Hour Quota Remaining", value: "\(q5)%", icon: "gauge.with.dots.needle.67percent", monospaced: true)
                                    MetadataItem(title: "Weekly Quota Remaining", value: "\(qw)%", icon: "calendar", monospaced: true)
                                }
                            }

                            Divider()

                            HStack(spacing: 10) {
                                if !store.snapshot.workspacePath.isEmpty {
                                    Button("Open Workspace in Finder") {
                                        store.onOpenWorkspace?(store.snapshot.workspacePath)
                                    }
                                    .buttonStyle(.bordered)
                                }
                                Button("Change Model…") {
                                    store.onSelectModel?()
                                }
                                .buttonStyle(.bordered)
                                Spacer()
                            }
                        }
                        .surfaceCard()
                    }
                }

                // Tracked Session History
                VStack(alignment: .leading, spacing: Design.itemSpacing) {
                    HStack {
                        Text("Recent Sessions")
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if inactiveSessionCount > 0 {
                            Button(role: .destructive) {
                                showClearUnusedConfirm = true
                            } label: {
                                Label("Clear Unused (\(inactiveSessionCount))", systemImage: "trash")
                                    .font(.caption.weight(.medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .help("Remove all inactive cached sessions")
                            .accessibilityLabel("Clear \(inactiveSessionCount) unused sessions")
                        }
                    }

                    VStack(spacing: 0) {
                        if store.snapshot.sessions.isEmpty {
                            EmptyStateView(
                                icon: "clock.arrow.circlepath",
                                title: "No Tracked Sessions Yet",
                                message: "As you use Antigravity across workspaces, recent sessions will be summarized here."
                            )
                        } else {
                            ForEach(Array(store.snapshot.sessions.enumerated()), id: \.element.id) { index, session in
                                let active = isSessionActive(session)
                                HStack(spacing: 12) {
                                    Image(systemName: session.agyStatus.sfSymbol)
                                        .foregroundStyle(session.agyStatus.semanticColor)
                                        .font(.title3)
                                        .frame(width: 24)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(session.workspaceName.isEmpty ? "Workspace" : session.workspaceName)
                                                .font(.callout.weight(.medium))
                                            if active {
                                                Text("Active")
                                                    .font(.caption2.weight(.semibold))
                                                    .padding(.horizontal, 6)
                                                    .padding(.vertical, 2)
                                                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                                                    .foregroundStyle(Color.accentColor)
                                            }
                                        }
                                        Text("\(session.lastActivity) • \(session.modelName.isEmpty ? "Default model" : session.modelName)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }

                                    Spacer()

                                    VStack(alignment: .trailing, spacing: 2) {
                                        if let tok = session.tokens, tok.hasData {
                                            Text("\(formatTokens(tok.total)) tok")
                                                .font(.caption.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(formatRelativeTime(session.updatedDate, relativeTo: store.now))
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }

                                    if !session.workspacePath.isEmpty {
                                        Button {
                                            store.onOpenWorkspace?(session.workspacePath)
                                        } label: {
                                            Image(systemName: "folder")
                                        }
                                        .buttonStyle(.borderless)
                                        .help("Open \(session.workspaceName) in Finder")
                                        .accessibilityLabel("Open \(session.workspaceName) in Finder")
                                    }

                                    Button(role: .destructive) {
                                        sessionPendingDelete = session
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(active ? Color.secondary.opacity(0.35) : Color.secondary)
                                    }
                                    .buttonStyle(.borderless)
                                    .disabled(active)
                                    .help(active ? "Active session cannot be removed" : "Remove cached session")
                                    .accessibilityLabel(active ? "Active session cannot be removed" : "Remove session \(session.workspaceName)")
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)

                                if index < store.snapshot.sessions.count - 1 {
                                    Divider().padding(.leading, 50)
                                }
                            }
                        }
                    }
                    .surfaceCard(padding: 0)
                }
            }
            .padding(20)
        }
        .confirmationDialog(
            "Remove Session?",
            isPresented: Binding(
                get: { sessionPendingDelete != nil },
                set: { if !$0 { sessionPendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Session", role: .destructive) {
                if let target = sessionPendingDelete {
                    store.onDeleteSession?(target.conversationId)
                }
                sessionPendingDelete = nil
            }
            Button("Cancel", role: .cancel) {
                sessionPendingDelete = nil
            }
        } message: {
            if let target = sessionPendingDelete {
                Text("Remove cached session for \"\(target.workspaceName.isEmpty ? "Workspace" : target.workspaceName)\" and its activity entries? Your project files will not be affected.")
            }
        }
        .confirmationDialog(
            "Clear \(inactiveSessionCount) Unused Session\(inactiveSessionCount == 1 ? "" : "s")?",
            isPresented: $showClearUnusedConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear Unused", role: .destructive) {
                store.onClearInactiveSessions?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes all inactive cached sessions and their activity entries. Any currently active session and your project files will not be affected.")
        }
    }
}

// MARK: - 3. Activity View

enum ActivityFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case completed = "Completed"
    case errors = "Errors"

    var id: String { rawValue }
}

struct ActivityView: View {
    @ObservedObject var store: CompanionStore
    @State private var filter: ActivityFilter = .all

    private var filteredEvents: [ActivityEvent] {
        switch filter {
        case .all:
            return store.snapshot.recentActivity
        case .completed:
            return store.snapshot.recentActivity.filter { $0.type == "completed" }
        case .errors:
            return store.snapshot.recentActivity.filter { $0.type == "error" }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Design.sectionSpacing) {
                HStack {
                    Text("Chronological Activity")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Picker("Filter", selection: $filter) {
                        ForEach(ActivityFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 220)
                    .accessibilityLabel("Filter activity events")
                }

                VStack(spacing: 0) {
                    if filteredEvents.isEmpty {
                        EmptyStateView(
                            icon: filter == .errors ? "checkmark.shield" : "list.bullet.rectangle",
                            title: filter == .all ? "No Activity Recorded Yet" : "No \(filter.rawValue) Events",
                            message: filter == .all
                                ? "Real Antigravity lifecycle events will appear here as you work."
                                : "There are no matching events in your recent session history."
                        )
                    } else {
                        ForEach(Array(filteredEvents.enumerated()), id: \.element.id) { index, event in
                            ActivityRowView(event: event, now: store.now, showExactTime: true)
                            if index < filteredEvents.count - 1 {
                                Divider().padding(.leading, 38)
                            }
                        }
                    }
                }
                .surfaceCard(padding: 0)
            }
            .padding(20)
        }
    }
}

struct ActivityRowView: View {
    let event: ActivityEvent
    let now: Date
    var showExactTime: Bool = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: event.sfSymbol)
                .font(.body)
                .foregroundStyle(event.semanticColor)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(event.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.primary)
                    if !event.workspaceName.isEmpty {
                        Text(event.workspaceName)
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color.secondary.opacity(0.12), in: Capsule())
                            .foregroundStyle(.secondary)
                    }
                }
                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 1) {
                Text(formatRelativeTime(event.date, relativeTo: now))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if showExactTime {
                    Text(formatClockTime(event.date))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(event.title), \(event.detail), \(formatRelativeTime(event.date, relativeTo: now))")
    }
}
