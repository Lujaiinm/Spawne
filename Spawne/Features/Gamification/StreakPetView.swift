import FirebaseFirestore
import SwiftUI
import UIKit

// MARK: - The pet

/// The streak pet with its flame and accessories. All layers share one square canvas,
/// so an accessory always lands in the right place.
struct StreakPetView: View {
    let stage: PetStage
    let mood: PetMood
    var outfit: [PetSlot: String] = [:]
    var size: CGFloat = 160
    var isAnimated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moves: Bool { isAnimated && !reduceMotion }

    /// The breathing is worked out from the clock instead of a repeating animation. A repeating
    /// animation can also pick up the pet's position and make it drift out of its card.
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !moves)) { context in
            layers(breath: moves ? breath(at: context.date) : 0)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stage.name), \(mood.rawValue), \(stage.flameName)")
    }

    /// Goes smoothly from 0 to 1 and back. A happy pet breathes faster.
    private func breath(at date: Date) -> CGFloat {
        let period: Double = mood == .happy ? 1.8 : 3.6
        let progress = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        return CGFloat((1 - cos(progress * 2 * Double.pi)) / 2)
    }

    private func layers(breath: CGFloat) -> some View {
        ZStack {
            Image("pet_flame_\(stage.rawValue)")
                .resizable()
                .scaledToFit()
                .frame(width: size * 1.04, height: size * 1.04)
                .scaleEffect(x: 1 + 0.02 * breath, y: 1 + 0.03 * breath, anchor: .bottom)
                .offset(y: -size * 0.058)
                .opacity(mood == .happy ? 1 : 0.5)

            ZStack {
                Image("pet_\(stage.rawValue)_\(mood.rawValue)")
                    .resizable()
                    .scaledToFit()

                // The egg has not hatched yet, so it cannot wear anything.
                if stage != .egg {
                    ForEach(PetSlot.allCases) { slot in
                        if let id = outfit[slot], let item = PetCatalog.item(id) {
                            Image(item.imageName)
                                .resizable()
                                .scaledToFit()
                        }
                    }
                }
            }
            .frame(width: size * 0.78, height: size * 0.78)
            .scaleEffect(x: 1, y: 1 + 0.02 * breath, anchor: .bottom)
            .offset(y: size * 0.07)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Evolution path

/// Every stage with the day it unlocks. Stages the player has not reached are silhouettes.
struct PetEvolutionPath: View {
    let streak: Int

    private var current: PetStage { PetStage.stage(forStreak: streak) }

    private var caption: String {
        guard streak > 0 else { return "Play today to get your egg." }
        guard let next = current.next else { return "Your pet has reached its final form." }
        let left = next.firstDay - streak
        return "\(left) more \(left == 1 ? "day" : "days") until \(next.name)"
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(PetStage.allCases) { stage in
                    stageCell(stage)
                }
            }
            Text(caption)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PT.textSecondary)
        }
    }

    private func stageCell(_ stage: PetStage) -> some View {
        let isReached = streak >= stage.firstDay
        let isCurrent = streak > 0 && stage == current

        return VStack(spacing: 4) {
            Image("pet_\(stage.rawValue)_happy")
                .renderingMode(isReached ? .original : .template)
                .resizable()
                .scaledToFit()
                .foregroundColor(PT.text.opacity(0.16))
                .frame(width: 36, height: 36)
                .padding(4)
                .background(Circle().fill(isCurrent ? PT.flame.opacity(0.22) : Color.clear))
                .overlay(Circle().stroke(isCurrent ? PT.flame : Color.clear, lineWidth: 1.5))
            Text("Day \(stage.firstDay)")
                .font(.system(size: 9, weight: isCurrent ? .bold : .medium))
                .foregroundColor(isCurrent ? PT.flame : PT.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(stage.name), day \(stage.firstDay), \(isReached ? "reached" : "not reached")")
    }
}

// MARK: - Profile card

/// The pet as it appears on a profile, with the streak number next to it.
struct PetProfileCard: View {
    let streak: Int
    let best: Int
    let state: GamificationRules.StreakState
    let outfit: [PetSlot: String]

    private var stage: PetStage { PetStage.stage(forStreak: streak) }

    var body: some View {
        HStack(spacing: 16) {
            TimelineView(.everyMinute) { context in
                StreakPetView(stage: stage, mood: PetMood.mood(for: state, at: context.date), outfit: outfit, size: 104)
            }
            .grayscale(streak > 0 ? 0 : 0.9)
            .opacity(streak > 0 ? 1 : 0.6)

            VStack(alignment: .leading, spacing: 4) {
                Text("STREAK PET")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(1.2)
                    .foregroundColor(PT.flame)
                Text(streak > 0 ? "\(streak)-day streak" : "No active streak")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundColor(PT.text)
                Text(streak > 0 ? "\(stage.name) · \(stage.flameName)" : "A new egg is waiting.")
                    .font(.system(size: 12))
                    .foregroundColor(PT.textSecondary)
                Label("Best: \(best) \(best == 1 ? "day" : "days")", systemImage: "crown.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(PT.gold)
            }

            Spacer(minLength: 0)
        }
        .padding(14)
        .ptCard(radius: 20, stroke: PT.flame.opacity(0.25))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Past pets

struct PastPetsSection: View {
    let pets: [PastPet]

    var body: some View {
        if !pets.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Past pets")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(PT.text)
                        .accessibilityAddTraits(.isHeader)
                    Text("Streaks that ended, but are not forgotten")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(pets) { pet in
                            petCell(pet)
                        }
                    }
                }
            }
        }
    }

    private func petCell(_ pet: PastPet) -> some View {
        let ended = GamificationRules.date(forDay: pet.endedDay).formatted(.dateTime.day().month().year())
        return VStack(spacing: 4) {
            StreakPetView(stage: pet.stage, mood: .sleepy, outfit: pet.outfit, size: 84, isAnimated: false)
            Text(pet.stage.name)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(PT.text)
            Text("\(pet.days) days")
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(PT.flame)
            Text(ended)
                .font(.system(size: 9))
                .foregroundColor(PT.textSecondary)
        }
        .padding(10)
        .ptCard(radius: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pet.stage.name), \(pet.days)-day streak, ended \(ended)")
    }
}

// MARK: - Another player's pet

/// Shown on a public profile. Stays hidden if the player has no pet or keeps their profile private.
struct PublicPetSection: View {
    let playerID: String
    @State private var pet: PublicPet?
    @State private var pastPets: [PastPet] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if let pet {
                let state = pet.state(today: GamificationRules.dropDay(for: Date()))
                PetProfileCard(
                    streak: state == .none ? 0 : pet.streakCount,
                    best: max(pet.bestStreakCount, pet.streakCount),
                    state: state,
                    outfit: PetCatalog.outfit(from: pet.outfit)
                )
                PastPetsSection(pets: pastPets)
            }
        }
        .task(id: playerID) { await load() }
    }

    private func load() async {
        let database = Firestore.firestore()
        // A private profile is refused by the rules, and then there is nothing to show.
        guard let data = try? await database.collection("playerPets").document(playerID)
            .getDocument(source: .server).data(), !Task.isCancelled else { return }
        pet = PublicPet(data: data)

        let past = try? await database.collection("users").document(playerID).collection("pastPets")
            .order(by: "endedDay", descending: true).limit(to: 10).getDocuments(source: .server)
        guard !Task.isCancelled else { return }
        pastPets = past?.documents.compactMap { PastPet(data: $0.data()) } ?? []
    }
}

// MARK: - Evolution celebration

struct PetEvolvedSheet: View {
    let stage: PetStage
    let outfit: [PetSlot: String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            StreakPetView(stage: stage, mood: .happy, outfit: outfit, size: 200)
                .padding(.top, 24)
            Text(stage == .hatchling ? "Your egg hatched!" : "Your pet evolved!")
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(PT.text)
            Text("Day \(stage.firstDay): meet your \(stage.name) and its new \(stage.flameName.lowercased()).")
                .font(.system(size: 14))
                .foregroundColor(PT.textSecondary)
                .multilineTextAlignment(.center)
            if stage == .hatchling {
                Text("It can now wear accessories from Rewards.")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.highlight)
            }
            PTPrimaryButton(title: "Keep it going") { dismiss() }
                .padding(.top, 6)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PT.bg.ignoresSafeArea())
    }
}

// MARK: - Reminder settings

/// Lets the player turn the evening reminder on or off and choose its time.
struct StreakReminderCard: View {
    @ObservedObject private var reminders = StreakReminderService.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    private var time: Binding<Date> {
        let calendar = GamificationRules.bahrainCalendar
        return Binding(
            get: {
                GamificationRules.date(forDay: GamificationRules.dropDay(for: Date()), minuteOfDay: reminders.minuteOfDay)
            },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                reminders.setMinuteOfDay((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { reminders.isEnabled }, set: { reminders.setEnabled($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Streak reminder", systemImage: "bell.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(PT.text)
                    Text("Get a notification if you haven't played and your streak is about to end.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }
            .tint(PT.accent)

            if reminders.isEnabled {
                DatePicker("Remind me at (Bahrain time)", selection: time, displayedComponents: .hourAndMinute)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PT.textSecondary)
                    .environment(\.timeZone, GamificationRules.bahrainCalendar.timeZone)
                    .environment(\.calendar, GamificationRules.bahrainCalendar)

                if reminders.isBlockedInSettings {
                    Button("Notifications are off for Spawne. Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.danger)
                }
            }
        }
        .padding(16)
        .ptCard(radius: 20)
        .task(id: scenePhase) {
            if scenePhase == .active { await reminders.refreshPermission() }
        }
    }
}

#Preview("Stages") {
    ScrollView {
        VStack(spacing: 24) {
            ForEach(PetStage.allCases) { stage in
                HStack {
                    StreakPetView(stage: stage, mood: .happy, size: 110)
                    StreakPetView(stage: stage, mood: .sleepy, size: 110)
                    StreakPetView(stage: stage, mood: .sad, size: 110)
                }
            }
        }
    }
    .background(PT.bg)
}
