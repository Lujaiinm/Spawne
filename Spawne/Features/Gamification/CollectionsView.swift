import SwiftUI

// MARK: - Shared header for gamification screens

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

// MARK: - Reward art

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
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.30), lineWidth: 5)
                                .frame(width: 60, height: 60)
                        )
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
    @ObservedObject private var store = DropStore.shared

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var ownedThemes: [RewardTheme] {
        RewardCatalog.all.filter { store.claimedRewards.contains($0.id) }
    }

    private var shopThemes: [RewardTheme] {
        RewardCatalog.all.filter { !store.claimedRewards.contains($0.id) }
    }

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTIconHeader(
                    icon: "gift",
                    tint: Color(red: 0.98, green: 0.68, blue: 0.35),
                    caption: "Points & collections",
                    title: "Rewards"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 26) {
                        pointsCard
                        if store.isUpdatingReward {
                            HStack(spacing: 8) {
                                ProgressView().tint(store.theme.accentColor)
                                Text("Saving reward…")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PT.textSecondary)
                            }
                        }
                        collectionSection
                        if !shopThemes.isEmpty { shopSection }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 120)
                }
            }

            if store.isLoading && !store.isReady {
                ProgressView("Loading your rewards…")
                    .tint(store.theme.accentColor)
                    .padding(18)
                    .background(store.theme.cardColor, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task { store.start() }
        .preferredColorScheme(.dark)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Points balance

    private var pointsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SPAWNE POINTS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            HStack {
                Image(systemName: "link.circle")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(store.theme.secondaryAccentColor)

                Text(store.points.formatted())
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)

                Spacer()

                NavigationLink {
                    DailyDropView()
                } label: {
                    HStack(spacing: 4) {
                        Text("Earn SP")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(store.theme.secondaryAccentColor)
                }
            }

            Text("Your balance is saved to your Spawne account.")
                .font(.system(size: 10))
                .foregroundColor(PT.textSecondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [store.theme.glowColor.opacity(0.30), store.theme.cardColor],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(store.theme.accentColor.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    // MARK: Collection

    private var collectionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Your collection")

            if ownedThemes.isEmpty {
                emptyCollection
            } else {
                LazyVGrid(columns: columns, spacing: 12) {
                    ForEach(ownedThemes) { theme in
                        themeTile(
                            theme,
                            isOwned: true,
                            isEquipped: store.equippedThemeID == theme.id,
                            canAfford: true
                        )
                    }
                }
            }
        }
    }

    private var emptyCollection: some View {
        VStack(spacing: 8) {
            Image(systemName: "shippingbox")
                .font(.system(size: 22))
                .foregroundColor(PT.textSecondary)
            Text("Your collection is waiting")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
            Text("Unlock a theme from the shop to customise Spawne.")
                .font(.system(size: 10))
                .foregroundColor(PT.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .ptCard(radius: 18)
    }

    // MARK: Shop

    private var shopSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Rewards shop")

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shopThemes) { theme in
                    themeTile(
                        theme,
                        isOwned: false,
                        isEquipped: false,
                        canAfford: store.points >= theme.cost
                    )
                }
            }
        }
    }

    // MARK: Reusable UI

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 20, weight: .semibold))
            .foregroundColor(.white)
            .accessibilityAddTraits(.isHeader)
    }

    private func themeTile(
        _ theme: RewardTheme,
        isOwned: Bool,
        isEquipped: Bool,
        canAfford: Bool
    ) -> some View {
        let subtitle: String = {
            if isEquipped { return "Claimed · Equipped" }
            if isOwned { return "Tap to equip" }
            return "\(theme.cost.formatted()) SP"
        }()

        return Button {
            if isOwned {
                equip(theme)
            } else {
                buy(theme)
            }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                RewardArt(colors: theme.previewColors, locked: !isOwned && !canAfford)
                    .overlay(alignment: .topTrailing) {
                        if isEquipped {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 19))
                                .foregroundColor(.white)
                                .padding(8)
                        }
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                    Text(subtitle)
                        .font(.system(size: 10, weight: isEquipped ? .bold : .regular))
                        .foregroundColor(isEquipped ? store.theme.secondaryAccentColor : PT.textSecondary)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptCard(radius: 18)
        }
        .buttonStyle(.plain)
        .disabled(isEquipped || (!isOwned && !canAfford) || !store.isReady || store.isUpdatingReward)
        .accessibilityHint(
            isEquipped ? "This theme is already equipped."
                : isOwned ? "Equip this theme."
                : canAfford ? "Purchase this theme for \(theme.cost) points."
                : "Not enough points to purchase this theme."
        )
    }

    // MARK: Actions

    private func buy(_ theme: RewardTheme) {
        let session = store.accountSessionID
        Task {
            do {
                try await store.purchaseReward(theme)
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    private func equip(_ theme: RewardTheme) {
        let session = store.accountSessionID
        Task {
            do {
                try await store.equipReward(theme)
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }
}

#Preview {
    NavigationStack { RewardsView() }
}
