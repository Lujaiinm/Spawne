import Observation
import SwiftUI

// MARK: - App-wide theme

/// The single source of truth for the app's colours.
///
/// `ThemeManager` uses the Observation framework, so any view that reads a `PT` colour
/// while drawing its `body` is redrawn automatically when the theme changes. A screen
/// therefore only needs to use `PT.bg`, `PT.card`, `PT.accent`... (as computed properties,
/// not stored `let` constants) to follow the equipped reward theme.
@Observable
final class ThemeManager {
    static let shared = ThemeManager()

    /// The theme saved on the player's account.
    private(set) var equipped: RewardTheme = RewardCatalog.defaultTheme
    /// A theme the player is trying on in the Rewards shop. Never saved.
    private(set) var preview: RewardTheme?

    var current: RewardTheme { preview ?? equipped }
    var isPreviewing: Bool { preview != nil }

    private init() {}

    func apply(equippedID: String) {
        let theme = RewardCatalog.theme(for: equippedID)
        guard theme != equipped else { return }
        withAnimation(.easeInOut(duration: 0.35)) { equipped = theme }
    }

    func startPreview(_ theme: RewardTheme) {
        withAnimation(.easeInOut(duration: 0.35)) { preview = theme }
    }

    func endPreview() {
        guard preview != nil else { return }
        withAnimation(.easeInOut(duration: 0.35)) { preview = nil }
    }

    /// Called when the signed-in account changes.
    func reset() {
        preview = nil
        equipped = RewardCatalog.defaultTheme
    }
}

// MARK: - Shared theme tokens

enum PT {
    static var theme: RewardTheme { ThemeManager.shared.current }

    static var bg: Color { theme.backgroundColor }
    static var card: Color { theme.cardColor }
    static var field: Color { theme.cardColor.opacity(0.82) }
    static var accent: Color { theme.accentColor }
    /// The theme's highlight colour (mint in the default theme).
    static var highlight: Color { theme.secondaryAccentColor }
    static var purple: Color { theme.glowColor }
    static var glow: Color { theme.glowColor }

    static let stroke = Color.white.opacity(0.08)
    static let textSecondary = Color(white: 0.62)
    static let verified = Color(red: 0.36, green: 0.80, blue: 0.96)
    static let danger = Color(red: 0.96, green: 0.42, blue: 0.52)
    static let success = Color(red: 0.40, green: 0.90, blue: 0.75)
    static let flame = Color(red: 0.98, green: 0.62, blue: 0.25)
    static let gold = Color(red: 0.98, green: 0.78, blue: 0.35)
}

// MARK: - Dynamic app background

struct PTBackground: View {
    var body: some View {
        ZStack {
            PT.bg

            LinearGradient(
                colors: [PT.bg, PT.card.opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [PT.glow.opacity(0.24), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 480
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Screen header

struct PTHeader: View {
    let caption: String
    let title: String
    var action: (label: String, icon: String, perform: () -> Void)? = nil
    var onBack: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let onBack {
                    Button(action: onBack) {
                        Image(systemName: "arrow.left")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(PT.card))
                            .overlay(Circle().stroke(PT.stroke, lineWidth: 1))
                    }
                    .accessibilityLabel("Back")
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(caption.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(PT.textSecondary)
                    Text(title)
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.white)
                }

                Spacer()

                if let action {
                    Button(action: action.perform) {
                        Image(systemName: action.icon)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(PT.card))
                            .overlay(Circle().stroke(PT.stroke, lineWidth: 1))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(action.label)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)

            Rectangle().fill(PT.stroke).frame(height: 1)
        }
    }
}

// MARK: - Dynamic card style

private struct PTCardModifier: ViewModifier {
    let radius: CGFloat
    let stroke: Color
    let lineWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(PT.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(stroke, lineWidth: lineWidth)
            )
    }
}

extension View {
    func ptCard(
        radius: CGFloat = 20,
        stroke: Color = PT.stroke,
        lineWidth: CGFloat = 1
    ) -> some View {
        modifier(PTCardModifier(radius: radius, stroke: stroke, lineWidth: lineWidth))
    }
}

// MARK: - Banner (diagonal lines + equipped glow)

struct PTDiagonalLines: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            let step: CGFloat = 14
            var x: CGFloat = -size.height

            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                x += step
            }

            context.stroke(path, with: .color(.white.opacity(0.05)), lineWidth: 1)
        }
    }
}

struct PTBanner: View {
    var showLines: Bool = true

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [PT.card, PT.bg],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [PT.glow.opacity(0.45), .clear],
                center: UnitPoint(x: 0.75, y: 0.15),
                startRadius: 0,
                endRadius: 150
            )

            if showLines { PTDiagonalLines() }
        }
    }
}

// MARK: - Avatar

struct PTAvatar: View {
    var size: CGFloat = 88
    var showPlus: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [PT.card, PT.bg],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(Circle().stroke(Color.white.opacity(0.10), lineWidth: 3))
                .overlay(
                    Image(systemName: "person")
                        .font(.system(size: size * 0.38, weight: .light))
                        .foregroundColor(.white.opacity(0.85))
                )
                .frame(width: size, height: size)

            if showPlus {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(PT.accent))
                    .overlay(Circle().stroke(PT.card, lineWidth: 2))
                    .offset(x: 2, y: 2)
            }
        }
    }
}

// MARK: - Icon tile

struct PTIconTile: View {
    let systemName: String
    let tint: Color
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .medium))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(tint.opacity(0.16))
            )
    }
}

// MARK: - Primary button

struct PTPrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(PT.accent)
                )
        }
    }
}
