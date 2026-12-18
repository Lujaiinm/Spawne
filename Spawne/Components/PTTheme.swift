import SwiftUI

// MARK: - Shared, equipped theme tokens

/// These tokens resolve from the player's currently equipped cosmetic.
/// Views using PTBackground, ptCard, or PTPrimaryButton update as soon as Firestore
/// reports a different `equippedCosmetics.theme` value.
enum PT {
    static var bg: Color { DropStore.shared.theme.backgroundColor }
    static var card: Color { DropStore.shared.theme.cardColor }
    static var field: Color { DropStore.shared.theme.cardColor.opacity(0.82) }
    static let stroke = Color.white.opacity(0.08)
    static let textSecondary = Color(white: 0.62)
    static var accent: Color { DropStore.shared.theme.accentColor }
    static let verified = Color(red: 0.36, green: 0.80, blue: 0.96)
    static let danger = Color(red: 0.96, green: 0.42, blue: 0.52)
    static var purple: Color { DropStore.shared.theme.glowColor }
}

// MARK: - Dynamic app background

struct PTBackground: View {
    @ObservedObject private var store = DropStore.shared

    var body: some View {
        ZStack {
            store.theme.backgroundColor

            LinearGradient(
                colors: [store.theme.backgroundColor, store.theme.cardColor.opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [store.theme.glowColor.opacity(0.24), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 480
            )
        }
        .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
        .ignoresSafeArea()
    }
}

// MARK: - Screen header

struct PTHeader: View {
    @ObservedObject private var store = DropStore.shared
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
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(store.theme.cardColor))
                            .overlay(Circle().stroke(PT.stroke, lineWidth: 1))
                    }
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
                            .background(Circle().fill(store.theme.cardColor))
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
        .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
    }
}

// MARK: - Dynamic card style

private struct PTCardModifier: ViewModifier {
    @ObservedObject private var store = DropStore.shared
    let radius: CGFloat
    let stroke: Color
    let lineWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(store.theme.cardColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(stroke, lineWidth: lineWidth)
            )
            .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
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
    @ObservedObject private var store = DropStore.shared
    var showLines: Bool = true

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [store.theme.cardColor, store.theme.backgroundColor],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            RadialGradient(
                colors: [store.theme.glowColor.opacity(0.45), .clear],
                center: UnitPoint(x: 0.75, y: 0.15),
                startRadius: 0,
                endRadius: 150
            )

            if showLines { PTDiagonalLines() }
        }
        .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
    }
}

// MARK: - Avatar

struct PTAvatar: View {
    @ObservedObject private var store = DropStore.shared
    var size: CGFloat = 88
    var showPlus: Bool = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [store.theme.cardColor, store.theme.backgroundColor],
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
                    .background(Circle().fill(store.theme.accentColor))
                    .overlay(Circle().stroke(store.theme.cardColor, lineWidth: 2))
                    .offset(x: 2, y: 2)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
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
    @ObservedObject private var store = DropStore.shared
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
                        .fill(store.theme.accentColor)
                )
        }
        .animation(.easeInOut(duration: 0.35), value: store.equippedThemeID)
    }
}
