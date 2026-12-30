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
                        .foregroundColor(PT.text)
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
                        .foregroundColor(PT.text)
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

/// A miniature of the app drawn in the theme's own colours, so players can see
/// what they are buying before they buy it.
struct RewardArt: View {
    let theme: RewardTheme
    var locked = false

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                theme.backgroundColor
                RadialGradient(colors: [theme.glowColor.opacity(0.55), .clear],
                               center: .topLeading, startRadius: 0, endRadius: 120)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Circle().fill(theme.cardColor)
                            .overlay(Image(systemName: "person").font(.system(size: 9)).foregroundColor(.white.opacity(0.8)))
                            .frame(width: 22, height: 22)
                        Capsule().fill(Color.white.opacity(0.75)).frame(width: 46, height: 5)
                        Spacer()
                    }
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(theme.cardColor)
                        .overlay(alignment: .leading) {
                            Capsule().fill(theme.secondaryAccentColor).frame(width: 34, height: 5).padding(.leading, 8)
                        }
                        .frame(height: 22)
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(theme.accentColor)
                        .frame(height: 16)
                        .overlay(Capsule().fill(Color.white.opacity(0.9)).frame(width: 30, height: 4))
                }
                .padding(10)
            }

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
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.08)))
        .accessibilityHidden(true)
    }
}

// MARK: - Rewards

struct RewardsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DropStore.shared
    @State private var selectedTheme: RewardTheme?
    @State private var themeToBuy: RewardTheme?
    @State private var confirmShield = false
    @State private var powerUpToBuy: PowerUp?
    @State private var petItemToBuy: PetAccessory?
    /// Shown only on the preview pet. Nothing is saved until the player buys it.
    /// One for each slot, so a full look can be tried on together.
    @State private var petItemsToTry: [PetSlot: PetAccessory] = [:]
    @State private var notice: String?
    @State private var celebrate = 0

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var previewing: RewardTheme? { ThemeManager.shared.preview }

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
                    tint: PT.gold,
                    caption: "Points & collections",
                    title: "Rewards"
                ) {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 26) {
                        if let previewing { previewBanner(previewing) }
                        pointsCard
                        if let notice { noticeBanner(notice) }
                        if store.isUpdatingReward {
                            HStack(spacing: 8) {
                                ProgressView().tint(PT.accent)
                                Text("Saving reward…")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(PT.textSecondary)
                            }
                        }
                        powerUpSection
                        petSection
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
                    .tint(PT.accent)
                    .padding(18)
                    .background(PT.card, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task { store.start() }
        .onDisappear { ThemeManager.shared.endPreview() }
        .sheet(item: $selectedTheme) { theme in
            ThemeDetailSheet(
                theme: theme,
                points: store.points,
                onPreview: {
                    selectedTheme = nil
                    ThemeManager.shared.startPreview(theme)
                },
                onBuy: {
                    selectedTheme = nil
                    themeToBuy = theme
                }
            )
            .presentationDetents([.medium])
            .presentationDragIndicator(.visible)
        }
        .alert(
            "Buy \(themeToBuy?.name ?? "theme")?",
            isPresented: Binding(get: { themeToBuy != nil }, set: { if !$0 { themeToBuy = nil } }),
            presenting: themeToBuy
        ) { theme in
            Button("Buy for \(theme.cost.formatted()) SP") { buy(theme) }
            Button("Cancel", role: .cancel) {}
        } message: { theme in
            Text("You'll have \((store.points - theme.cost).formatted()) SP left. It will be equipped straight away, and you can switch themes any time.")
        }
        .alert("Buy a Streak Shield?", isPresented: $confirmShield) {
            Button("Buy for \(GamificationRules.shieldCost) SP") { buyShield() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("If you miss exactly one day, a shield is used automatically and your streak continues. You'll have \((store.points - GamificationRules.shieldCost).formatted()) SP left.")
        }
        .sensoryFeedback(.success, trigger: celebrate)
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Preview banner

    private func previewBanner(_ theme: RewardTheme) -> some View {
        let canAfford = store.points >= theme.cost
        return VStack(alignment: .leading, spacing: 10) {
            Label("Previewing \(theme.name)", systemImage: "eye.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(PT.text)
            Text(canAfford
                 ? "This is how Spawne will look. Buy it to keep it."
                 : "You need \((theme.cost - store.points).formatted()) more SP. Play the Daily Drop to earn it.")
                .font(.system(size: 11))
                .foregroundColor(PT.textSecondary)
            HStack(spacing: 10) {
                Button("Stop preview") { ThemeManager.shared.endPreview() }
                    .buttonStyle(.bordered)
                    .tint(PT.text)
                if canAfford && !store.claimedRewards.contains(theme.id) {
                    Button("Buy for \(theme.cost.formatted()) SP") { themeToBuy = theme }
                        .buttonStyle(.borderedProminent)
                        .tint(PT.accent)
                }
            }
            .font(.system(size: 13, weight: .semibold))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptCard(radius: 18, stroke: PT.highlight.opacity(0.6), lineWidth: 1.5)
    }

    private func noticeBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill").foregroundColor(PT.success)
            Text(text)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(PT.text)
            Spacer()
        }
        .padding(12)
        .ptCard(radius: 14, stroke: PT.success.opacity(0.5))
        .transition(.opacity)
    }

    // MARK: Points balance

    private var pointsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("SPAWNE POINTS")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)

            HStack {
                Image(systemName: "sparkles")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(PT.highlight)

                Text(store.points.formatted())
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(PT.text)
                    .contentTransition(.numericText())

                Spacer()

                NavigationLink {
                    DailyDropView()
                } label: {
                    HStack(spacing: 4) {
                        Text(store.hasPlayedToday ? "Today's Drop done" : "Earn SP")
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.highlight)
                }
            }

            Text("Earn up to \(GamificationRules.maximumDailyScore) SP a day from the Daily Drop. Your balance is checked and saved by Spawne's server.")
                .font(.system(size: 10))
                .foregroundColor(PT.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [PT.glow.opacity(0.30), PT.card],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(PT.accent.opacity(0.35), lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }

    // MARK: Power-ups

    private var powerUpSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Power-ups", detail: "Used up when you play, so there is always something to save for")
            ForEach(PowerUp.allCases) { powerUp in
                powerUpCard(powerUp)
            }
            shieldCard
        }
        .alert(
            "Buy \(powerUpToBuy?.title ?? "power-up")?",
            isPresented: Binding(get: { powerUpToBuy != nil }, set: { if !$0 { powerUpToBuy = nil } }),
            presenting: powerUpToBuy
        ) { powerUp in
            Button("Buy for \(powerUp.cost) SP") { buy(powerUp) }
            Button("Cancel", role: .cancel) {}
        } message: { powerUp in
            Text("\(powerUp.detail) It is used up after one use. You'll have \((store.points - powerUp.cost).formatted()) SP left.")
        }
    }

    private func powerUpCard(_ powerUp: PowerUp) -> some View {
        let held = store.held(powerUp)
        let isFull = held >= PowerUp.limit
        let canAfford = store.points >= powerUp.cost

        return HStack(spacing: 14) {
            PTIconTile(systemName: powerUp.icon, tint: PT.gold, size: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text(powerUp.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)
                Text("\(powerUp.detail) You have \(held) of \(PowerUp.limit).")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button(isFull ? "Full" : "\(powerUp.cost) SP") { powerUpToBuy = powerUp }
                .font(.system(size: 12, weight: .bold))
                .buttonStyle(.borderedProminent)
                .tint(PT.accent)
                .disabled(isFull || !canAfford || !store.isReady || store.isUpdatingReward)
                .accessibilityHint(isFull ? "You already have the maximum number."
                                   : canAfford ? "Buy one \(powerUp.title) for \(powerUp.cost) points."
                                   : "Not enough points.")
        }
        .padding(14)
        .ptCard(radius: 18)
    }

    // MARK: Pet accessories

    /// The accessories being tried on. Once one is owned, it is worn for real instead.
    private var triedPetItems: [PetAccessory] {
        PetSlot.allCases.compactMap { petItemsToTry[$0] }.filter { !store.petItems.contains($0.id) }
    }

    private var previewOutfit: [PetSlot: String] {
        var outfit = store.petOutfit
        for item in triedPetItems { outfit[item.slot] = item.id }
        return outfit
    }

    private var petSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Pet accessories", detail: store.petStage == .egg
                         ? "Mix three: head, face and neck. Your pet can wear them after it hatches on day 3"
                         : "Wear up to three at once: one on the head, face and neck")

            HStack {
                Spacer()
                StreakPetView(stage: store.petStage == .egg ? .hatchling : store.petStage, mood: .happy,
                              outfit: previewOutfit, size: 150)
                Spacer()
            }

            ForEach(triedPetItems) { item in
                tryOnBar(item)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(PetCatalog.all) { item in
                    petItemTile(item)
                }
            }
        }
        .alert(
            "Buy \(petItemToBuy?.name ?? "accessory")?",
            isPresented: Binding(get: { petItemToBuy != nil }, set: { if !$0 { petItemToBuy = nil } }),
            presenting: petItemToBuy
        ) { item in
            Button("Buy for \(item.cost.formatted()) SP") { buy(item) }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("Your pet will wear it straight away, and other players can see it on your profile. You'll have \((store.points - item.cost).formatted()) SP left.")
        }
    }

    private func tryOnBar(_ item: PetAccessory) -> some View {
        let missing = item.cost - store.points

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Trying on: \(item.name)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(PT.text)
                Text(missing > 0 ? "You need \(missing.formatted()) more SP" : "Only you can see this preview")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }

            Spacer(minLength: 4)

            Button("Take off") {
                withAnimation(.easeOut(duration: 0.2)) { petItemsToTry[item.slot] = nil }
            }
            .accessibilityLabel("Take off \(item.name)")
            .font(.system(size: 12, weight: .semibold))
            .buttonStyle(.bordered)
            .tint(PT.text)

            Button("\(item.cost.formatted()) SP") { petItemToBuy = item }
                .font(.system(size: 12, weight: .bold))
                .buttonStyle(.borderedProminent)
                .tint(PT.accent)
                .disabled(missing > 0 || !store.isReady || store.isUpdatingReward)
                .accessibilityLabel("Buy \(item.name) for \(item.cost) points")
        }
        .padding(12)
        .ptCard(radius: 16, stroke: PT.gold.opacity(0.5))
    }

    private func petItemTile(_ item: PetAccessory) -> some View {
        let isOwned = store.petItems.contains(item.id)
        let isWorn = store.petOutfit[item.slot] == item.id
        let isTrying = !isOwned && petItemsToTry[item.slot] == item
        let place = item.slot.rawValue.capitalized
        let status = isTrying ? "Trying on" : isWorn ? "Wearing" : isOwned ? "Owned" : "\(item.cost.formatted()) SP"
        let highlight = isTrying ? PT.gold : PT.highlight
        let isActive = isTrying || isWorn

        return Button {
            if isOwned {
                // If a try-on covers the item that is worn, the first tap only removes the try-on.
                let wasCovered = triedPetItems.contains { $0.slot == item.slot }
                petItemsToTry[item.slot] = nil
                if !(isWorn && wasCovered) { toggle(item) }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { petItemsToTry[item.slot] = isTrying ? nil : item }
            }
        } label: {
            VStack(spacing: 6) {
                Image(item.imageName)
                    .resizable()
                    .scaledToFit()
                    .frame(height: 74)
                Text(item.name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(PT.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("\(place) · \(status)")
                    .font(.system(size: 10, weight: isActive ? .bold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundColor(isActive ? highlight : PT.textSecondary)
            }
            .padding(8)
            .frame(maxWidth: .infinity)
            .ptCard(radius: 16, stroke: isActive ? highlight.opacity(0.7) : PT.stroke)
        }
        .buttonStyle(.plain)
        .disabled(!store.isReady || store.isUpdatingReward)
        .accessibilityLabel("\(item.name), \(place), \(status)")
        .accessibilityHint(isOwned ? "Puts it on or takes it off." : "Shows it on your pet before you buy.")
    }

    // MARK: Streak Shield

    private var shieldCard: some View {
        let isFull = store.streakShields >= GamificationRules.maxShields
        let canAfford = store.points >= GamificationRules.shieldCost

        return HStack(spacing: 14) {
            PTIconTile(systemName: "shield.fill", tint: PT.highlight, size: 46)

            VStack(alignment: .leading, spacing: 4) {
                Text("Streak Shield")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(PT.text)
                Text("Saves your streak if you miss one day. You have \(store.streakShields) of \(GamificationRules.maxShields).")
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            Button(isFull ? "Full" : "\(GamificationRules.shieldCost) SP") {
                confirmShield = true
            }
            .font(.system(size: 12, weight: .bold))
            .buttonStyle(.borderedProminent)
            .tint(PT.accent)
            .disabled(isFull || !canAfford || !store.isReady || store.isUpdatingReward)
            .accessibilityHint(isFull ? "You already have the maximum number of shields."
                               : canAfford ? "Buy a Streak Shield for \(GamificationRules.shieldCost) points."
                               : "Not enough points.")
        }
        .padding(14)
        .ptCard(radius: 18)
    }

    // MARK: Collection

    private var collectionSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Your collection", detail: "Tap a theme to equip it")

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(ownedThemes) { theme in
                    let isEquipped = store.equippedThemeID == theme.id
                    themeTile(
                        theme,
                        subtitle: isEquipped ? "Equipped" : "Tap to equip",
                        highlight: isEquipped,
                        locked: false
                    ) {
                        equip(theme)
                    }
                    .disabled(isEquipped || !store.isReady || store.isUpdatingReward)
                    .accessibilityHint(isEquipped ? "This theme is equipped." : "Equip this theme.")
                }
            }
        }
    }

    // MARK: Shop

    private var shopSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle("Rewards shop", detail: "Tap to preview before you buy")

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(shopThemes) { theme in
                    let canAfford = store.points >= theme.cost
                    themeTile(
                        theme,
                        subtitle: canAfford ? "\(theme.cost.formatted()) SP"
                            : "\(theme.cost.formatted()) SP · need \((theme.cost - store.points).formatted())",
                        highlight: previewing?.id == theme.id,
                        locked: !canAfford
                    ) {
                        selectedTheme = theme
                    }
                    .disabled(!store.isReady || store.isUpdatingReward)
                    .accessibilityHint("Shows details, a preview, and the price of \(theme.cost) points.")
                }
            }
        }
    }

    // MARK: Reusable UI

    private func sectionTitle(_ text: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(PT.text)
                .accessibilityAddTraits(.isHeader)
            Text(detail)
                .font(.system(size: 11))
                .foregroundColor(PT.textSecondary)
        }
    }

    private func themeTile(
        _ theme: RewardTheme,
        subtitle: String,
        highlight: Bool,
        locked: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                RewardArt(theme: theme, locked: locked)
                    .overlay(alignment: .topTrailing) {
                        if highlight {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 19))
                                .foregroundColor(.white)
                                .padding(8)
                        }
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(theme.name)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(PT.text)
                    Text(subtitle)
                        .font(.system(size: 10, weight: highlight ? .bold : .regular))
                        .foregroundColor(highlight ? PT.highlight : PT.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .ptCard(radius: 18, stroke: highlight ? PT.highlight.opacity(0.7) : PT.stroke)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.name), \(subtitle)")
    }

    // MARK: Actions

    private func buy(_ theme: RewardTheme) {
        let session = store.accountSessionID
        Task {
            do {
                try await store.purchaseReward(theme)
                ThemeManager.shared.endPreview()
                try await store.equipReward(theme)
                celebrate += 1
                showNotice("\(theme.name) unlocked and equipped across Spawne.")
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    private func buy(_ powerUp: PowerUp) {
        run {
            try await store.purchasePowerUp(powerUp)
            celebrate += 1
            showNotice("\(powerUp.title) added. Use it in your next Daily Drop.")
        }
    }

    private func buy(_ item: PetAccessory) {
        run {
            try await store.purchasePetItem(item)
            if store.petOutfit[item.slot] != item.id { try await store.togglePetItem(item) }
            celebrate += 1
            showNotice("Your pet is wearing the \(item.name).")
        }
    }

    private func toggle(_ item: PetAccessory) {
        run { try await store.togglePetItem(item) }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        let session = store.accountSessionID
        Task {
            do {
                try await action()
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    private func buyShield() {
        let session = store.accountSessionID
        Task {
            do {
                try await store.purchaseStreakShield()
                celebrate += 1
                showNotice("Streak Shield added. Your streak is protected for one missed day.")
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
                ThemeManager.shared.endPreview()
                try await store.equipReward(theme)
            } catch {
                guard store.accountSessionID == session, !(error is CancellationError) else { return }
                store.issue = error.localizedDescription
            }
        }
    }

    private func showNotice(_ text: String) {
        withAnimation { notice = text }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { if notice == text { notice = nil } }
        }
    }
}

// MARK: - Theme detail sheet

private struct ThemeDetailSheet: View {
    let theme: RewardTheme
    let points: Int
    let onPreview: () -> Void
    let onBuy: () -> Void

    private var canAfford: Bool { points >= theme.cost }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            RewardArt(theme: theme)
                .frame(height: 150)

            VStack(alignment: .leading, spacing: 4) {
                Text(theme.name)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(PT.text)
                Text(theme.tagline)
                    .font(.system(size: 13))
                    .foregroundColor(PT.textSecondary)
            }

            HStack {
                Label("\(theme.cost.formatted()) SP", systemImage: "sparkles")
                Spacer()
                Text(canAfford
                     ? "\((points - theme.cost).formatted()) SP left after"
                     : "Need \((theme.cost - points).formatted()) more SP")
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(canAfford ? PT.highlight : PT.textSecondary)

            HStack(spacing: 10) {
                Button(action: onPreview) {
                    Label("Try it on", systemImage: "eye")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .tint(PT.text)

                Button(action: onBuy) {
                    Text("Buy")
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(PT.accent)
                .disabled(!canAfford)
            }
            .font(.system(size: 15, weight: .bold))
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(PT.bg.ignoresSafeArea())
    }
}

#Preview {
    NavigationStack { RewardsView() }
}
