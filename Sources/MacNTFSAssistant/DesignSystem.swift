import SwiftUI

enum Theme {
    static let accent = Color(nsColor: .systemTeal)
    static let accentGlow = Color(nsColor: .systemCyan)
    static let accentDeep = Color(nsColor: NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return .systemTeal
        }
        return NSColor(srgbRed: 0.00, green: 0.43, blue: 0.50, alpha: 1)
    })
    static let success = Color(nsColor: .systemGreen)
    static let warning = Color(nsColor: .systemOrange)
    static let danger = Color(nsColor: .systemRed)
    static let neutral = Color(nsColor: .secondaryLabelColor)
    static let glassNeutral = Color.primary.opacity(0.045)
    static let glassBorder = Color(nsColor: .separatorColor)
    static let window = Color(nsColor: .windowBackgroundColor)
    static let sidebar = Color(nsColor: .controlBackgroundColor)
    static let panel = Color(nsColor: .textBackgroundColor)
    static let panelSubtle = Color(nsColor: .controlBackgroundColor)
    static let textPrimary = Color(nsColor: .labelColor)
    static let textSecondary = Color(nsColor: .secondaryLabelColor)
    static let textTertiary = Color(nsColor: .tertiaryLabelColor)
}

private struct GlassCard: ViewModifier {
    let background: Color
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(background, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Theme.glassBorder, lineWidth: 0.5)
            )
            .shadow(color: Color.black.opacity(0.035), radius: 7, y: 2)
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCard(background: Theme.panel, cornerRadius: cornerRadius))
    }

    func thinGlassCard(cornerRadius: CGFloat = 12) -> some View {
        modifier(GlassCard(background: Theme.panelSubtle, cornerRadius: cornerRadius))
    }
}

struct StatusPill: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.15), in: Capsule())
            .overlay(Capsule().stroke(color.opacity(0.3), lineWidth: 0.5))
            .foregroundStyle(color)
    }
}

struct GlassPrimaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(configuration.isPressed ? Theme.accent : Theme.accentDeep)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.accentGlow.opacity(0.4), lineWidth: 1)
            )
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.98 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct GlassSecondaryButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .foregroundStyle(Theme.textPrimary)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(configuration.isPressed ? Theme.glassBorder : Theme.glassNeutral)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.glassBorder, lineWidth: 0.5)
            )
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.98 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct GlassDangerButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .foregroundStyle(Theme.danger)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(Theme.danger.opacity(configuration.isPressed ? 0.15 : 0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.danger.opacity(0.25), lineWidth: 0.5)
            )
            .scaleEffect(reduceMotion ? 1 : (configuration.isPressed ? 0.98 : 1))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
