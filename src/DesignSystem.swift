import SwiftUI

// MARK: - Design Tokens

enum Design {
    static let cornerRadius: CGFloat = 12
    static let smallCornerRadius: CGFloat = 8
    static let cardPadding: CGFloat = 16
    static let sectionSpacing: CGFloat = 18
    static let itemSpacing: CGFloat = 10

    static var surfaceColor: Color {
        Color(nsColor: .controlBackgroundColor)
    }

    static var subtleBorder: Color {
        Color(nsColor: .separatorColor).opacity(0.45)
    }

    static var windowBackground: Color {
        Color(nsColor: .windowBackgroundColor)
    }
}

// MARK: - Surface Card Modifier

struct SurfaceCardModifier: ViewModifier {
    var padding: CGFloat = Design.cardPadding

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: Design.cornerRadius, style: .continuous)
                    .fill(Design.surfaceColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Design.cornerRadius, style: .continuous)
                    .strokeBorder(Design.subtleBorder, lineWidth: 1)
            )
    }
}

extension View {
    func surfaceCard(padding: CGFloat = Design.cardPadding) -> some View {
        modifier(SurfaceCardModifier(padding: padding))
    }
}

// MARK: - Semantic Status Badge (Never Color Alone)

struct StatusPillView: View {
    let status: AGYStatus
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 5 : 7) {
            Image(systemName: status.sfSymbol)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(status.semanticColor)
            Text(compact ? status.compactLabel : status.displayName)
                .font(compact ? .caption.weight(.semibold) : .subheadline.weight(.semibold))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, compact ? 8 : 11)
        .padding(.vertical, compact ? 4 : 6)
        .background(
            Capsule(style: .continuous)
                .fill(status.semanticColor.opacity(0.14))
        )
        .overlay(
            Capsule(style: .continuous)
                .strokeBorder(status.semanticColor.opacity(0.32), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(status.displayName)")
    }
}

// MARK: - Monitoring Connection Badge

struct MonitoringBadge: View {
    let enabled: Bool
    let connected: Bool
    let hasError: Bool

    private var label: String {
        if !enabled { return "Paused" }
        if !connected || hasError { return "Disconnected" }
        return "Connected"
    }

    private var color: Color {
        if !enabled { return .secondary }
        if !connected || hasError { return .red }
        return .green
    }

    private var icon: String {
        if !enabled { return "pause.circle.fill" }
        if !connected || hasError { return "exclamationmark.circle.fill" }
        return "checkmark.circle.fill"
    }

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(color)
            Text("Monitoring: \(label)")
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            Capsule(style: .continuous)
                .fill(color.opacity(0.12))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Monitoring status: \(label)")
    }
}

// MARK: - Reusable Info Key-Value Cell

struct MetadataItem: View {
    let title: String
    let value: String
    let icon: String
    var monospaced: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(monospaced ? .callout.weight(.medium).monospacedDigit() : .callout.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(value)")
    }
}

// MARK: - Clean Empty State

struct EmptyStateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.regular)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }
}

// MARK: - Inline Notice / Alert Banner

struct InlineNoticeBanner: View {
    let icon: String
    let title: String
    let message: String
    let tint: Color
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
            Spacer(minLength: 8)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: Design.smallCornerRadius, style: .continuous)
                .fill(tint.opacity(0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Design.smallCornerRadius, style: .continuous)
                .strokeBorder(tint.opacity(0.30), lineWidth: 1)
        )
    }
}
