import SwiftUI

struct SpawneMark: View {
    var size: CGFloat

    var body: some View {
        Image("SpawneLogo")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .shadow(
                color: PT.adaptive(Color.purple.opacity(0.42), light: Color.purple.opacity(0.22)),
                radius: size * 0.09,
                y: size * 0.035
            )
            .accessibilityHidden(true)
    }
}

struct SpawneAuthButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color(spawneHex: isEnabled ? "241238" : "61586C"))
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(.white, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.black.opacity(0.15)))
            .opacity(configuration.isPressed ? 0.84 : 1)
    }
}

struct SpawneAuthBackground: View {
    var body: some View {
        ZStack {
            PT.adaptive(Color(spawneHex: "0E0B1A"), light: Color(spawneHex: "FBF8FF"))
            RadialGradient(colors: [PT.adaptive(Color(spawneHex: "4A2682"), light: Color(spawneHex: "E8DCFF")), .clear],
                           center: .topLeading, startRadius: 0, endRadius: 530)
            RadialGradient(colors: [PT.adaptive(Color(spawneHex: "1F335C"), light: Color(spawneHex: "DCEAFE")).opacity(0.8), .clear],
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
                        VStack(spacing: 6) {
                            SpawneMark(size: min(220, geometry.size.width - 48))
                            Text("spawne")
                                .font(.system(size: 64, weight: .black, design: .rounded))
                                .tracking(-3)
                                .foregroundStyle(PT.text)
                                .accessibilityAddTraits(.isHeader)
                        }
                        Spacer(minLength: 36)
                        NavigationLink {
                            LoginView()
                        } label: {
                            Label("Log in / Register", systemImage: "arrow.right")
                                .labelStyle(.titleAndIcon)
                                .font(.headline)
                        }
                        .buttonStyle(SpawneAuthButtonStyle())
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
