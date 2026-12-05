import SwiftUI

struct SettingsView: View {
    @ObservedObject var store: CompanionStore
    @State private var showResetConfigConfirm = false
    @State private var showResetStateConfirm = false

    var body: some View {
        Form {
            // MARK: - General
            Section {
                Toggle(isOn: binding(\.launchAtLogin)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Launch at Login")
                        Text("Start AGY Companion automatically when macOS starts.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: binding(\.autoStartMonitoring)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Start Monitoring Automatically")
                        Text("Begin watching Antigravity status as soon as the companion opens.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("Appearance", selection: binding(\.appearance)) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("General")
            }

            // MARK: - Touch Bar
            Section {
                Toggle(isOn: binding(\.touchBarEnabled)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable Touch Bar Integration")
                        Text("Display live AGY status, timer, and quick actions on the Touch Bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: binding(\.showStatusIndicatorOnTouchBar)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show Status Indicator")
                        Text("Include a color-coded icon alongside the status label on Touch Bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!store.config.touchBarEnabled)

                Toggle(isOn: binding(\.showElapsedOnTouchBar)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Show Session Timer")
                        Text("Display active session or task duration on the Touch Bar.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .disabled(!store.config.touchBarEnabled)

                DisclosureGroup("Customize Display") {
                    Toggle("Show Token Usage on Touch Bar", isOn: binding(\.showTokensOnTouchBar))
                        .disabled(!store.config.touchBarEnabled)
                    Toggle("Show Token Usage in Menu Bar", isOn: binding(\.showTokensInMenuBar))
                    Toggle("Show Workspace Name in Menu Bar", isOn: binding(\.showWorkspaceInMenuBar))
                }
            } header: {
                Text("Touch Bar & Menu Bar")
            }

            // MARK: - Notifications
            Section {
                Toggle(isOn: binding(\.notificationsEnabled)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enable macOS Notifications")
                        Text("Receive desktop alerts for important Antigravity events.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle("Task Completed", isOn: binding(\.notifyTaskCompleted))
                    .disabled(!store.config.notificationsEnabled)

                Toggle("Error Detected", isOn: binding(\.notifyErrorDetected))
                    .disabled(!store.config.notificationsEnabled)

                Toggle("AGY Closed", isOn: binding(\.notifyAGYClosed))
                    .disabled(!store.config.notificationsEnabled)

                Toggle("Waiting for Input", isOn: binding(\.notifyWaitingForInput))
                    .disabled(!store.config.notificationsEnabled)
            } header: {
                Text("Notifications")
            }

            // MARK: - Monitoring
            Section {
                Toggle(isOn: binding(\.monitoringEnabled)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Active Monitoring")
                        Text("Pause or resume background status detection.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker(selection: binding(\.pollIntervalSeconds)) {
                    Text("2 seconds").tag(2.0)
                    Text("3 seconds (Recommended)").tag(3.0)
                    Text("5 seconds").tag(5.0)
                    Text("10 seconds").tag(10.0)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Monitoring Interval")
                        Text("How often to verify process status alongside live hook events.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: binding(\.autoRecovery)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Automatic Recovery")
                        Text("Automatically reconnect the file watcher if monitoring is interrupted.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: binding(\.debugLogging)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Debug Logging")
                        Text("Save diagnostic details to ~/.antigravity-menubar/debug.log.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Monitoring")
            }

            // MARK: - Advanced
            Section {
                LabeledContent("App Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "2.1.0")
                LabeledContent("Antigravity CLI", value: store.snapshot.agyInstalled ? "Installed" : "Not Found")
                LabeledContent("Status Source", value: store.snapshot.statusSource == "hook" ? "Live Hooks" : "Process Monitor")
                LabeledContent("Tracked Sessions", value: "\(store.snapshot.sessionCount)")

                HStack(spacing: 10) {
                    Button("Copy Diagnostics") {
                        store.onCopyDiagnostics?()
                    }
                    Button("Export Logs…") {
                        store.onExportLogs?()
                    }
                    Spacer()
                }
                .padding(.top, 2)

                HStack(spacing: 10) {
                    Button("Reset Monitoring State", role: .destructive) {
                        showResetStateConfirm = true
                    }
                    Button("Reset Configuration", role: .destructive) {
                        showResetConfigConfirm = true
                    }
                    Spacer()
                }
            } header: {
                Text("Advanced")
            }
        }
        .formStyle(.grouped)
        .confirmationDialog(
            "Reset Monitoring State?",
            isPresented: $showResetStateConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset State", role: .destructive) {
                store.onResetMonitoringState?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears cached session history and activity records. Running Antigravity processes will not be affected.")
        }
        .confirmationDialog(
            "Reset Configuration to Defaults?",
            isPresented: $showResetConfigConfirm,
            titleVisibility: .visible
        ) {
            Button("Reset Configuration", role: .destructive) {
                store.onResetConfiguration?()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("All preferences will return to their default values.")
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<CompanionConfig, T>) -> Binding<T> {
        Binding(
            get: { store.config[keyPath: keyPath] },
            set: { newValue in
                store.updateConfig { $0[keyPath: keyPath] = newValue }
            }
        )
    }
}
