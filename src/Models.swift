import Cocoa
import Darwin
import Foundation
import SwiftUI

// MARK: - Navigation & Appearance

enum NavSection: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case sessions = "Sessions"
    case activity = "Activity"
    case settings = "Settings"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .overview: return "square.grid.2x2"
        case .sessions: return "clock.arrow.circlepath"
        case .activity: return "list.bullet.rectangle"
        case .settings: return "gearshape"
        }
    }

    var shortcutKey: KeyEquivalent {
        switch self {
        case .overview: return "1"
        case .sessions: return "2"
        case .activity: return "3"
        case .settings: return "4"
        }
    }
}

enum AppearanceMode: String, CaseIterable, Codable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light:  return "Light"
        case .dark:   return "Dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light:  return NSAppearance(named: .aqua)
        case .dark:   return NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Core Status Model

enum AGYStatus: String, Codable, Equatable {
    case idle
    case starting
    case working
    case processing
    case waiting
    case completed
    case error
    case offline
    case unknown

    var displayName: String {
        switch self {
        case .idle:       return "Ready"
        case .starting:   return "Starting"
        case .working:    return "Working"
        case .processing: return "Processing"
        case .waiting:    return "Waiting for Input"
        case .completed:  return "Task Completed"
        case .error:      return "Error"
        case .offline:    return "Offline"
        case .unknown:    return "Unknown"
        }
    }

    var compactLabel: String {
        switch self {
        case .idle:       return "Ready"
        case .starting:   return "Starting"
        case .working:    return "Working"
        case .processing: return "Processing"
        case .waiting:    return "Waiting"
        case .completed:  return "Done"
        case .error:      return "Error"
        case .offline:    return "Offline"
        case .unknown:    return "Unknown"
        }
    }

    var shortDot: String {
        switch self {
        case .idle:       return "🟢"
        case .starting:   return "🔵"
        case .working:    return "🟡"
        case .processing: return "🟠"
        case .waiting:    return "🟠"
        case .completed:  return "🟢"
        case .error:      return "🔴"
        case .offline:    return "⚪"
        case .unknown:    return "⚪"
        }
    }

    var touchBarLabel: String {
        "\(shortDot) \(compactLabel)"
    }

    var sfSymbol: String {
        switch self {
        case .idle:       return "checkmark.circle.fill"
        case .starting:   return "arrow.triangle.2.circlepath.circle.fill"
        case .working:    return "sparkles"
        case .processing: return "gearshape.2.fill"
        case .waiting:    return "hand.raised.circle.fill"
        case .completed:  return "checkmark.seal.fill"
        case .error:      return "exclamationmark.triangle.fill"
        case .offline:    return "circle.dashed"
        case .unknown:    return "questionmark.circle.fill"
        }
    }

    var plainDescription: String {
        switch self {
        case .idle:       return "Antigravity is open and ready for your next prompt."
        case .starting:   return "Antigravity is starting up."
        case .working:    return "Antigravity is actively thinking and working on your task."
        case .processing: return "Antigravity is running tools and processing your task."
        case .waiting:    return "Antigravity is waiting for your reply to continue."
        case .completed:  return "Your latest Antigravity task finished successfully."
        case .error:      return "Antigravity encountered an issue that needs attention."
        case .offline:    return "Antigravity is not currently running."
        case .unknown:    return "Unable to determine the current Antigravity status."
        }
    }

    var semanticColor: Color {
        switch self {
        case .idle, .completed:      return .green
        case .starting:              return .blue
        case .working:               return .yellow
        case .processing, .waiting:  return .orange
        case .error:                 return .red
        case .offline, .unknown:     return .secondary
        }
    }

    var nsSemanticColor: NSColor {
        switch self {
        case .idle, .completed:      return .systemGreen
        case .starting:              return .systemBlue
        case .working:               return .systemYellow
        case .processing, .waiting:  return .systemOrange
        case .error:                 return .systemRed
        case .offline, .unknown:     return .secondaryLabelColor
        }
    }

    var isActiveWork: Bool {
        self == .working || self == .processing
    }
}

// MARK: - Telemetry & Hook State Models

struct TokenUsage: Codable, Equatable {
    var input: Int = 0
    var output: Int = 0
    var cacheRead: Int = 0
    var total: Int = 0
    var context: Int = 0

    var hasData: Bool {
        input > 0 || output > 0 || cacheRead > 0 || context > 0
    }
}

struct QuotaInfo: Equatable {
    var gemini5hPercent: Int? = nil
    var geminiWeeklyPercent: Int? = nil
    var lastFetched: Date? = nil

    var hasData: Bool {
        gemini5hPercent != nil || geminiWeeklyPercent != nil
    }
}

struct ActivityEvent: Identifiable, Codable, Equatable {
    var id: String
    var timestamp: Double
    var type: String
    var title: String
    var detail: String
    var workspaceName: String
    var conversationId: String

    var date: Date { Date(timeIntervalSince1970: timestamp) }

    var sfSymbol: String {
        switch type {
        case "started":    return "play.circle.fill"
        case "processing": return "gearshape.2.fill"
        case "waiting":    return "hand.raised.circle.fill"
        case "completed":  return "checkmark.circle.fill"
        case "error":      return "exclamationmark.triangle.fill"
        case "closed":     return "power.circle.fill"
        default:           return "circle.fill"
        }
    }

    var semanticColor: Color {
        switch type {
        case "started":    return .blue
        case "processing": return .orange
        case "waiting":    return .orange
        case "completed":  return .green
        case "error":      return .red
        case "closed":     return .secondary
        default:           return .secondary
        }
    }
}

struct SessionState: Codable, Equatable, Identifiable {
    var conversationId: String
    var sessionStartTime: Double
    var turnStartTime: Double
    var status: String
    var statusSource: String
    var workspacePath: String
    var workspaceName: String
    var modelName: String
    var lastActivity: String
    var lastTool: String
    var lastError: String
    var lastCompletedAt: Double?
    var lastCompletedSummary: String
    var tokens: TokenUsage?
    var updatedAt: Double

    var id: String { conversationId }

    var agyStatus: AGYStatus {
        AGYStatus(rawValue: status) ?? .unknown
    }

    var updatedDate: Date {
        Date(timeIntervalSince1970: updatedAt)
    }

    var startDate: Date {
        Date(timeIntervalSince1970: sessionStartTime)
    }
}

struct HookStateFile: Codable {
    var schemaVersion: Int?
    var activeConversationId: String?
    var sessions: [String: SessionState]?
    var recentActivity: [ActivityEvent]?
    var updatedAt: Double?
}

// MARK: - Companion Configuration

struct CompanionConfig: Codable, Equatable {
    // General
    var launchAtLogin: Bool = true
    var autoStartMonitoring: Bool = true
    var appearance: AppearanceMode = .system

    // Touch Bar & Menu Bar
    var touchBarEnabled: Bool = true
    var showElapsedOnTouchBar: Bool = true
    var showStatusIndicatorOnTouchBar: Bool = true
    var showTokensOnTouchBar: Bool = true
    var showTokensInMenuBar: Bool = true
    var showWorkspaceInMenuBar: Bool = false

    // Notifications
    var notificationsEnabled: Bool = true
    var notifyTaskCompleted: Bool = true
    var notifyErrorDetected: Bool = true
    var notifyAGYClosed: Bool = true
    var notifyWaitingForInput: Bool = true

    // Monitoring
    var monitoringEnabled: Bool = true
    var pollIntervalSeconds: Double = 3.0
    var autoRecovery: Bool = true
    var debugLogging: Bool = false

    static let configPath = (NSHomeDirectory() as NSString).appendingPathComponent(".antigravity-menubar/config.json")

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? true
        autoStartMonitoring = try c.decodeIfPresent(Bool.self, forKey: .autoStartMonitoring) ?? true
        appearance = try c.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? .system

        touchBarEnabled = try c.decodeIfPresent(Bool.self, forKey: .touchBarEnabled) ?? true
        showElapsedOnTouchBar = try c.decodeIfPresent(Bool.self, forKey: .showElapsedOnTouchBar) ?? true
        showStatusIndicatorOnTouchBar = try c.decodeIfPresent(Bool.self, forKey: .showStatusIndicatorOnTouchBar) ?? true
        showTokensOnTouchBar = try c.decodeIfPresent(Bool.self, forKey: .showTokensOnTouchBar) ?? true
        showTokensInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showTokensInMenuBar) ?? true
        showWorkspaceInMenuBar = try c.decodeIfPresent(Bool.self, forKey: .showWorkspaceInMenuBar) ?? false

        notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        notifyTaskCompleted = try c.decodeIfPresent(Bool.self, forKey: .notifyTaskCompleted) ?? true
        notifyErrorDetected = try c.decodeIfPresent(Bool.self, forKey: .notifyErrorDetected) ?? true
        notifyAGYClosed = try c.decodeIfPresent(Bool.self, forKey: .notifyAGYClosed) ?? true
        notifyWaitingForInput = try c.decodeIfPresent(Bool.self, forKey: .notifyWaitingForInput) ?? true

        monitoringEnabled = try c.decodeIfPresent(Bool.self, forKey: .monitoringEnabled) ?? true
        pollIntervalSeconds = try c.decodeIfPresent(Double.self, forKey: .pollIntervalSeconds) ?? 3.0
        autoRecovery = try c.decodeIfPresent(Bool.self, forKey: .autoRecovery) ?? true
        debugLogging = try c.decodeIfPresent(Bool.self, forKey: .debugLogging) ?? false
    }

    static func load() -> CompanionConfig {
        guard let data = FileManager.default.contents(atPath: configPath),
              let cfg = try? JSONDecoder().decode(CompanionConfig.self, from: data) else {
            return CompanionConfig()
        }
        return cfg
    }

    func save() {
        let dir = (CompanionConfig.configPath as NSString).deletingLastPathComponent
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(self) {
            try? data.write(to: URL(fileURLWithPath: CompanionConfig.configPath), options: .atomic)
        }
    }
}

// MARK: - Live Snapshot & Observable Store

struct LiveSnapshot: Equatable {
    var status: AGYStatus = .offline
    var statusSource: String = "process"
    var workspaceName: String = ""
    var workspacePath: String = ""
    var modelName: String = ""
    var lastActivity: String = "Antigravity is not running"
    var lastError: String = ""
    var lastCompletedSummary: String = ""
    var sessionStartTime: Date? = nil
    var turnStartTime: Date? = nil
    var lastUpdated: Date = Date()
    var processCount: Int = 0
    var sessionCount: Int = 0
    var activeConversationId: String = ""
    var tokens: TokenUsage = TokenUsage()
    var quota: QuotaInfo = QuotaInfo()
    var monitorConnected: Bool = true
    var monitorError: String = ""
    var agyInstalled: Bool = true
    var sessions: [SessionState] = []
    var recentActivity: [ActivityEvent] = []
}

@MainActor
final class CompanionStore: ObservableObject {
    @Published var snapshot: LiveSnapshot = LiveSnapshot()
    @Published var config: CompanionConfig = CompanionConfig.load()
    @Published var selectedSection: NavSection = .overview
    @Published var isRefreshing: Bool = false
    @Published var toastMessage: String? = nil
    @Published var now: Date = Date()

    // Action hooks wired by AppDelegate
    var onOpenAntigravity: (() -> Void)?
    var onLaunchInHome: (() -> Void)?
    var onFocusAntigravity: (() -> Void)?
    var onOpenWorkspace: ((String) -> Void)?
    var onRefreshStatus: (() -> Void)?
    var onReconnectMonitor: (() -> Void)?
    var onSelectModel: (() -> Void)?
    var onApplyConfig: ((CompanionConfig) -> Void)?
    var onResetMonitoringState: (() -> Void)?
    var onResetConfiguration: (() -> Void)?
    var onDeleteSession: ((String) -> Void)?
    var onClearInactiveSessions: (() -> Void)?
    var onExportLogs: (() -> Void)?
    var onCopyDiagnostics: (() -> Void)?

    private var toastWorkItem: DispatchWorkItem?

    func showToast(_ message: String) {
        toastWorkItem?.cancel()
        toastMessage = message
        let item = DispatchWorkItem { [weak self] in
            self?.toastMessage = nil
        }
        toastWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2, execute: item)
    }

    func updateConfig(_ mutate: (inout CompanionConfig) -> Void) {
        var next = config
        mutate(&next)
        config = next
        next.save()
        onApplyConfig?(next)
    }
}

// MARK: - Formatting & System Helpers

func formatTokens(_ n: Int) -> String {
    if n >= 1_000_000 {
        return String(format: "%.1fM", Double(n) / 1_000_000.0)
    } else if n >= 1_000 {
        return String(format: "%.1fK", Double(n) / 1_000.0)
    } else {
        return "\(max(0, n))"
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    if h > 0 {
        return String(format: "%dh %dm", h, m)
    } else if m > 0 {
        return String(format: "%dm %02ds", m, s)
    } else {
        return "\(s)s"
    }
}

func formatCompactDuration(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds))
    let h = total / 3600
    let m = (total % 3600) / 60
    if h > 0 {
        return "\(h)h\(m)m"
    } else if m > 0 {
        return "\(m)m"
    } else {
        return "\(total)s"
    }
}

func formatRelativeTime(_ date: Date, relativeTo now: Date = Date()) -> String {
    let diff = max(0, Int(now.timeIntervalSince(date)))
    if diff < 5 { return "Just now" }
    if diff < 60 { return "\(diff)s ago" }
    let mins = diff / 60
    if mins < 60 { return "\(mins)m ago" }
    let hrs = mins / 60
    if hrs < 24 { return "\(hrs)h ago" }
    let fmt = DateFormatter()
    fmt.dateStyle = .short
    fmt.timeStyle = .short
    return fmt.string(from: date)
}

func formatClockTime(_ date: Date) -> String {
    let fmt = DateFormatter()
    fmt.timeStyle = .short
    return fmt.string(from: date)
}

func detectAGYBinaryPath() -> String? {
    let candidates = [
        (NSHomeDirectory() as NSString).appendingPathComponent(".local/bin/agy"),
        "/usr/local/bin/agy",
        "/opt/homebrew/bin/agy",
    ]
    for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
        return path
    }
    return nil
}

// MARK: - Cached Local Transcript Token Reader (Zero Network)

final class LocalTranscriptTokenReader {
    private var cachedPath: String = ""
    private var cachedMtime: Date = .distantPast
    private var cachedTokens: TokenUsage = TokenUsage()

    func clearCache() {
        cachedPath = ""
        cachedMtime = .distantPast
        cachedTokens = TokenUsage()
    }

    func readLatest(conversationId: String) -> TokenUsage {
        let brainDir = (NSHomeDirectory() as NSString).appendingPathComponent(".gemini/antigravity-cli/brain")
        var targetPath: String? = nil

        if !conversationId.isEmpty && conversationId != "default" {
            let p = "\(brainDir)/\(conversationId)/.system_generated/logs/transcript.jsonl"
            if FileManager.default.fileExists(atPath: p) {
                targetPath = p
            }
        }

        if targetPath == nil {
            if let entries = try? FileManager.default.contentsOfDirectory(atPath: brainDir) {
                var bestPath: String? = nil
                var bestDate: Date = .distantPast
                for entry in entries {
                    let p = "\(brainDir)/\(entry)/.system_generated/logs/transcript.jsonl"
                    if let attrs = try? FileManager.default.attributesOfItem(atPath: p),
                       let mtime = attrs[.modificationDate] as? Date,
                       mtime > bestDate {
                        bestDate = mtime
                        bestPath = p
                    }
                }
                targetPath = bestPath
            }
        }

        guard let path = targetPath,
              let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let mtime = attrs[.modificationDate] as? Date else {
            return TokenUsage()
        }

        if path == cachedPath && mtime == cachedMtime {
            return cachedTokens
        }

        var usage = TokenUsage()
        if let content = try? String(contentsOfFile: path, encoding: .utf8) {
            for line in content.split(separator: "\n") {
                guard line.contains("\"input_tokens\"") || line.contains("\"output_tokens\"") else { continue }
                guard let data = line.data(using: .utf8),
                      let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                let i = (obj["input_tokens"] as? Int) ?? 0
                let o = (obj["output_tokens"] as? Int) ?? 0
                let c = (obj["cache_read_tokens"] as? Int) ?? 0
                if i > 0 || o > 0 || c > 0 {
                    usage.input += i
                    usage.output += o
                    usage.cacheRead += c
                    usage.context = i + c
                }
            }
            usage.total = usage.input + usage.output
        }

        cachedPath = path
        cachedMtime = mtime
        cachedTokens = usage
        return usage
    }
}

// MARK: - Native Process Inspector (Zero Subprocess Spawns)

enum NativeProcessMonitor {
    static func countProcesses(named targetName: String) -> Int {
        let estimatedCount = proc_listallpids(nil, 0)
        guard estimatedCount > 0 else { return 0 }
        let capacity = Int(estimatedCount) + 64
        var pids = [pid_t](repeating: 0, count: capacity)
        let bytesReturned = proc_listallpids(&pids, Int32(capacity * MemoryLayout<pid_t>.size))
        guard bytesReturned > 0 else { return 0 }
        let count = Int(bytesReturned)
        var matched = 0
        var nameBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        for i in 0..<min(count, capacity) {
            let pid = pids[i]
            if pid <= 0 { continue }
            let len = proc_name(pid, &nameBuffer, UInt32(nameBuffer.count))
            if len > 0 {
                let name = String(cString: nameBuffer)
                if name == targetName || name.hasPrefix("\(targetName).") {
                    matched += 1
                }
            }
        }
        return matched
    }
}
