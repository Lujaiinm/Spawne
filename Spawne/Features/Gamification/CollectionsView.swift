import SwiftUI

// Requires PrototypeTheme.swift (the PT colors and helper views).

// MARK: - Header with icon tile (used by Rewards, Daily Drop, Achievements)
struct PTIconHeader: View {
    let icon: String
    let tint: Color
    let caption: String
    let title: String
    let onBack: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(PT.card))
                        .overlay(Circle().stroke(PT.stroke, lineWidth: 1))
                }
                .accessibilityLabel("Back")

                PTIconTile(systemName: icon, tint: tint, size: 44)

                VStack(alignment: .leading, spacing: 2) {
                    Text(caption.uppercased())
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(1.6)
                        .foregroundColor(PT.textSecondary)
                    Text(title)
                        .font(.system(size: 24, weight: .bold))
                        .foregroundColor(.white)
                        .accessibilityAddTraits(.isHeader)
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

// MARK: - Model
struct RewardItem: Identifiable {
    let name: String
    let cost: Int
    let colors: [Color]
    var id: String { name }
}

// MARK: - Art tile (gradient with avatar ring, optional lock)
struct RewardArt: View {
    let colors: [Color]
    var locked = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(
                    Circle()
                        .fill(Color(white: 0.12).opacity(0.92))
                        .frame(width: 50, height: 50)
                        .overlay(Circle().stroke(Color.white.opacity(0.30), lineWidth: 5).frame(width: 60, height: 60))
                        .overlay(
                            Image(systemName: "person")
                                .font(.system(size: 18, weight: .light))
                                .foregroundColor(.white.opacity(0.85))
                        )
                )

            if locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Color.black.opacity(0.65)))
                    .padding(8)
            }
        }
        .frame(height: 112)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Rewards
struct RewardsView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var points = 2480
    @State private var unclaimed: [RewardItem] = []          // rewards earned but not claimed yet
    @State private var collection: [RewardItem] = [
        RewardItem(name: "Neon Fade", cost: 0, colors: [
            Color(red: 0.80, green: 0.95, blue: 0.30),
            Color(red: 0.50, green: 0.35, blue: 0.98),
            Color(red: 0.95, green: 0.35, blue: 0.60)])
    ]
    @State private var equippedID = "Neon Fade"
    @State private var shop: [RewardItem] = [
        RewardItem(name: "Aqua Pulse", cost: 3200, colors: [
            Color(red: 0.35, green: 0.85, blue: 0.98),
            Color(red: 0.30, green: 0.40, blue: 0.85),
            Color(red: 0.45, green: 0.25, blue: 0.75)]),
        RewardItem(name: "Rose Surge", cost: 4500, colors: [
            Color(red: 0.95, green: 0.35, blue: 0.50),
            Color(red: 0.55, green: 0.22, blue: 0.70)]),
        RewardItem(name: "Midnight Grid", cost: 1200, colors: [
            Color(red: 0.20, green: 0.25, blue: 0.60),
            Color(red: 0.10, green: 0.10, blue: 0.25)]),
        RewardItem(name: "Solar Flare", cost: 900, colors: [
            Color(red: 0.98, green: 0.75, blue: 0.30),
            Color(red: 0.95, green: 0.40, blue: 0.35)])
    ]

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            PTBackground()
            VStack(spacing: 0) {
                PTIconHeader(icon: "gift",
                             tint: Color(red: 0.98, green: 0.68, blue: 0.35),
                             caption: "Points & collections",
                             title: "Rewards") { dismiss() }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 26) {
                        pointsCard
                        unlockedSection
                        collectionSection
                        if !shop.isEmpty { shopSection }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)   // clears the floating tab bar
                }
            }
        }
        .preferredColorScheme(.dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Points
    private var pointsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SPAWNE POINTS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            HStack {
                Image(systemName: "link.circle")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(.white)
                Text(points.formatted())
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button { } label: {
                    HStack(spacing: 4) {
                        Text("History")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12))
                    .foregroundColor(PT.textSecondary)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.14, green: 0.10, blue: 0.28),
                             Color(red: 0.08, green: 0.07, blue: 0.16)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(PT.purple.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    // MARK: Unlocked rewards
    private var unlockedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Unlocked rewards")

            if unclaimed.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .regular))
                        .foregroundColor(PT.textSecondary)
                    Text("All unlocked rewards claimed")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                    Text("Keep your streak active for the next drop.")
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                )
            } else {
                ForEach(unclaimed) { item in
                    HStack(spacing: 12) {
                        RewardArt(colors: item.colors)
                            .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                            Text("Ready to claim").font(.system(size: 11)).foregroundColor(PT.textSecondary)
                        }
                        Spacer()
                        Button("Claim") { claim(item) }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .frame(height: 36)
                            .background(Capsule().fill(PT.accent))
                    }
                    .padding(10)
                    .ptCard(radius: 18)
                }
            }
        }
    }

    // MARK: Collection
    private var collectionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Your collection")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(collection) { item in
                    tile(item,
                         subtitle: item.id == equippedID ? "Claimed · Equipped" : "Claimed",
                         locked: false) { equippedID = item.id }
                }
            }
        }
    }

    // MARK: Shop
    private var shopSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Rewards shop")
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shop) { item in
                    let canAfford = points >= item.cost
                    tile(item,
                         subtitle: "\(item.cost.formatted()) SP",
                         locked: !canAfford) { buy(item) }
                        .accessibilityHint(canAfford ? "Buy for \(item.cost) points" : "Locked. Not enough points")
                }
            }
        }
    }

    // MARK: Helpers
    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)
            .accessibilityAddTraits(.isHeader)
    }

    private func tile(_ item: RewardItem, subtitle: String, locked: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                RewardArt(colors: item.colors, locked: locked)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                    Text(subtitle).font(.system(size: 10)).foregroundColor(PT.textSecondary)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptCard(radius: 18)
        }
        .buttonStyle(.plain)
    }

    private func claim(_ item: RewardItem) {
        withAnimation(.easeInOut(duration: 0.25)) {
            unclaimed.removeAll { $0.id == item.id }
            collection.append(item)
        }
    }

    private func buy(_ item: RewardItem) {
        guard points >= item.cost else { return }
        withAnimation(.easeInOut(duration: 0.25)) {
            points -= item.cost
            collection.append(item)
            shop.removeAll { $0.id == item.id }
        }
    }
}

#Preview {
    NavigationStack { RewardsView() }
}
