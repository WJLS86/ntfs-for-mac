import SwiftUI

enum Theme {
    static let accent = Color(red: 0.00, green: 0.72, blue: 0.82)
    static let accentGlow = Color(red: 0.25, green: 0.85, blue: 0.92)
    static let accentDeep = Color(red: 0.00, green: 0.52, blue: 0.62)
    static let success = Color(red: 0.18, green: 0.80, blue: 0.44)
    static let warning = Color(red: 0.96, green: 0.60, blue: 0.16)
    static let danger = Color(red: 0.94, green: 0.25, blue: 0.28)
    static let neutral = Color(red: 0.55, green: 0.60, blue: 0.67)
    static let glassNeutral = Color.white.opacity(0.04)
    static let glassBorder = Color.white.opacity(0.10)
    static let window = Color(red: 0.11, green: 0.13, blue: 0.18)
    static let sidebar = Color(red: 0.08, green: 0.10, blue: 0.14)
    static let textPrimary = Color.white.opacity(0.92)
    static let textSecondary = Color.white.opacity(0.55)
    static let textTertiary = Color.white.opacity(0.35)
}

private struct GlassCard: ViewModifier {
    let material: Material
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(material, in: RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(Theme.glassBorder, lineWidth: 0.5)
            )
    }
}

extension View {
    func glassCard(cornerRadius: CGFloat = 16) -> some View {
        modifier(GlassCard(material: .regular, cornerRadius: cornerRadius))
    }

    func thinGlassCard(cornerRadius: CGFloat = 12) -> some View {
        modifier(GlassCard(material: .ultraThin, cornerRadius: cornerRadius))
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
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .foregroundStyle(.white)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(configuration.isPressed ? Theme.accentDeep : Theme.accent)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Theme.accentGlow.opacity(0.4), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct GlassSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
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
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct GlassDangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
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
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
