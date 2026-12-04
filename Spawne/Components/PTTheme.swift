import SwiftUI

// MARK: - Colors
enum PT {
    static let bg            = Color(red: 0.027, green: 0.027, blue: 0.047)
    static let card          = Color(red: 0.059, green: 0.059, blue: 0.086)
    static let field         = Color(red: 0.075, green: 0.075, blue: 0.098)
    static let stroke        = Color.white.opacity(0.08)
    static let textSecondary = Color(white: 0.55)
    static let accent        = Color(red: 0.48, green: 0.65, blue: 0.98)
    static let verified      = Color(red: 0.36, green: 0.80, blue: 0.96)
    static let danger        = Color(red: 0.96, green: 0.42, blue: 0.52)
    static let purple        = Color(red: 0.42, green: 0.30, blue: 0.85)
}

// MARK: - Background with soft purple glow
struct PTBackground: View {
    var body: some View {
        ZStack {
            PT.bg
            RadialGradient(
                colors: [PT.purple.opacity(0.18), .clear],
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
                            .background(Circle().fill(PT.card))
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
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 12)

            Rectangle().fill(PT.stroke).frame(height: 1)
        }
    }
}

// MARK: - Card style
extension View {
    func ptCard(radius: CGFloat = 20, stroke: Color = PT.stroke, lineWidth: CGFloat = 1) -> some View {
        self
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(PT.card))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(stroke, lineWidth: lineWidth))
    }
}

// MARK: - Banner (diagonal lines + purple glow)
struct PTDiagonalLines: View {
    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            let step: CGFloat = 14
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: 0))
                path.addLine(to: CGPoint(x: x + size.height, y: size.height))
                x += step
            }
            ctx.stroke(path, with: .color(.white.opacity(0.05)), lineWidth: 1)
        }
    }
}

struct PTBanner: View {
    var showLines: Bool = true
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(white: 0.10), Color(white: 0.07)],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [PT.purple.opacity(0.45), .clear],
                center: UnitPoint(x: 0.75, y: 0.15),
                startRadius: 0, endRadius: 150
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
                .fill(LinearGradient(
                    colors: [Color(white: 0.20), Color(white: 0.12)],
                    startPoint: .top, endPoint: .bottom))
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
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.16)))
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
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PT.accent))
        }
    }
}
