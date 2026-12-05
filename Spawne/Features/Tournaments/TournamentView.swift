import SwiftUI

struct TournamentView: View {
    @Binding var selectedTab: Int
    @Environment(\.dismiss) private var dismiss
    @State private var isRegistered = false
    @State private var showBracket = false

    var body: some View {
        ZStack {
            PTBackground()
            VStack(spacing: 0) {
                PTHeader(caption: "Weekly tournament", title: "Gulf Clash") {
                    dismiss()
                };              ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        hero
                        statTiles
                        if isRegistered { registeredCard } else {
                            PTPrimaryButton(title: "Register your team") {
                                withAnimation(.easeInOut(duration: 0.25)) { isRegistered = true }
                            }
                        }
                        howItWorks
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    // MARK: Hero
    // Add your hero photo to Assets.xcassets with the name "gulfclash_hero".
    // Until then a purple gradient is shown.
    private var hero: some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear.overlay(heroBackground)
            LinearGradient(colors: [.clear, Color.black.opacity(0.75)],
                           startPoint: .center, endPoint: .bottom)

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(PT.accent).frame(width: 6, height: 6)
                    Text("REGISTRATION OPEN")
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.0)
                        .foregroundColor(PT.accent)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.35)))
                .overlay(Capsule().stroke(PT.accent.opacity(0.4), lineWidth: 1))

                Spacer()

                Text("Gulf Clash\nChampionship")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                    .lineSpacing(-2)
                Text("5v5 · Single elimination · MENA servers")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.top, 8)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 274)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(PT.stroke, lineWidth: 1))
    }

    @ViewBuilder
    private var heroBackground: some View {
        if UIImage(named: "gulfclash_hero") != nil {
            Image("gulfclash_hero").resizable().scaledToFill()
        } else {
            LinearGradient(
                colors: [Color(red: 0.30, green: 0.12, blue: 0.62),
                         Color(red: 0.10, green: 0.05, blue: 0.25)],
                startPoint: .topTrailing, endPoint: .bottomLeading)
        }
    }

    // MARK: Stat tiles
    private var statTiles: some View {
        HStack(spacing: 10) {
            statTile("trophy", "Prize pool", "8,000 SP")
            statTile("person.2", "Teams", "128 / 160")
            statTile("clock", "Starts", "Fri · 8 PM")
        }
    }

    private func statTile(_ icon: String, _ caption: String, _ value: String) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(PT.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(caption).font(.system(size: 9)).foregroundColor(PT.textSecondary)
                Text(value)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 66)
        .ptCard(radius: 16)
    }

    // MARK: Registered card
    private var registeredCard: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(PT.accent))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Team registered").font(.system(size: 14, weight: .bold)).foregroundColor(.white)
                    Text("Complete your roster and check in before Friday.")
                        .font(.system(size: 10)).foregroundColor(PT.textSecondary)
                }
                Spacer()
            }

            Rectangle().fill(PT.stroke).frame(height: 1)

            actionRow("person.2", "Complete roster", "4/5 players", enabled: true)
            actionRow("checkmark.shield", "Team check-in", "Complete roster first", enabled: false)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showBracket.toggle() }
            } label: {
                actionRow("arrow.triangle.branch", "View bracket", "Round of 128",
                          enabled: true, chevron: showBracket ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(.plain)

            if showBracket {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(["Round of 128", "Round of 64", "Round of 32", "Round of 16",
                             "Quarter-finals", "Semi-finals", "Grand final"], id: \.self) { round in
                        Text(round).font(.system(size: 11)).foregroundColor(PT.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
            }

            Button {
                withAnimation(.easeInOut(duration: 0.25)) {
                    isRegistered = false
                    showBracket = false
                }
            } label: {
                Text("Cancel registration")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(PT.danger)
            }
            .padding(.bottom, 2)
        }
        .padding(16)
        .ptCard(radius: 24, stroke: PT.accent.opacity(0.55), lineWidth: 1.5)
    }

    private func actionRow(_ icon: String, _ title: String, _ subtitle: String,
                           enabled: Bool, chevron: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(.white.opacity(0.8))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(.white)
                Text(subtitle).font(.system(size: 10)).foregroundColor(PT.textSecondary)
            }
            Spacer()
            if let chevron {
                Image(systemName: chevron)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.05)))
        .opacity(enabled ? 1 : 0.4)
    }

    // MARK: How it works
    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .padding(.top, 10)

            stepRow("01", "Create your roster", "Invite 4 teammates and one substitute.")
            stepRow("02", "Check in", "Confirm your team 30 minutes before start.")
            stepRow("03", "Climb the bracket", "Win each round to reach the grand final.")
        }
    }

    private func stepRow(_ number: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 14) {
            Text(number)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(red: 0.62, green: 0.58, blue: 0.98))
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 0.55, green: 0.50, blue: 0.98).opacity(0.16)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                Text(subtitle).font(.system(size: 11)).foregroundColor(PT.textSecondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .ptCard(radius: 18)
    }
}

#Preview {
    TournamentView(selectedTab: .constant(2))
}
