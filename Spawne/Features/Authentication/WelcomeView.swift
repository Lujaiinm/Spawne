import SwiftUI

struct SpawneMark: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28)
                .fill(Color(red: 0.15, green: 0.09, blue: 0.28))
            RoundedRectangle(cornerRadius: size * 0.28)
                .strokeBorder(.white.opacity(0.19))
            Path { path in
                path.move(to: CGPoint(x: size * 0.65, y: size * 0.22))
                path.addLine(to: CGPoint(x: size * 0.35, y: size * 0.22))
                path.addLine(to: CGPoint(x: size * 0.24, y: size * 0.44))
                path.addLine(to: CGPoint(x: size * 0.65, y: size * 0.55))
                path.addLine(to: CGPoint(x: size * 0.56, y: size * 0.77))
                path.addLine(to: CGPoint(x: size * 0.30, y: size * 0.77))
                path.move(to: CGPoint(x: size * 0.70, y: size * 0.39))
                path.addLine(to: CGPoint(x: size * 0.79, y: size * 0.23))
            }
            .stroke(
                LinearGradient(colors: [.white, Color(red: 0.73, green: 0.60, blue: 1)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                style: StrokeStyle(lineWidth: size * 0.078, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct SpawneAuthBackground: View {
    var body: some View {
        ZStack {
            Color(red: 0.055, green: 0.045, blue: 0.10)
            RadialGradient(colors: [Color(red: 0.29, green: 0.15, blue: 0.51), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 530)
            RadialGradient(colors: [Color(red: 0.12, green: 0.20, blue: 0.36).opacity(0.8), .clear],
                           center: .bottomTrailing, startRadius: 0, endRadius: 460)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct WelcomeView: View {
    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 24) {
                        Spacer(minLength: 36)
                        VStack(spacing: 18) {
                            SpawneMark(size: 108)
                            Text("spawne")
                                .font(.system(size: 64, weight: .black, design: .rounded))
                                .tracking(-3)
                                .foregroundStyle(.white)
                                .accessibilityAddTraits(.isHeader)
                        }
                        Spacer(minLength: 36)
                        NavigationLink {
                            LoginView()
                        } label: {
                            Label("Log in / Register", systemImage: "arrow.right")
                                .labelStyle(.titleAndIcon)
                                .font(.headline)
                                .foregroundStyle(Color(red: 0.10, green: 0.05, blue: 0.19))
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(Color(red: 0.78, green: 0.69, blue: 1), in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(24)
                    .frame(maxWidth: 420)
                    .frame(minHeight: geometry.size.height)
                    .frame(maxWidth: .infinity)
                }
            }
            .background { SpawneAuthBackground() }
            .toolbar(.hidden, for: .navigationBar)
        }
    }
}
