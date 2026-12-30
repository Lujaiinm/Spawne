import Foundation

/// How the streak pet grows (Feature 7). The stage depends only on the streak, so the
/// pet can never show more days than the server has confirmed.
nonisolated enum PetStage: Int, CaseIterable, Identifiable, Sendable {
    case egg = 1
    case hatchling
    case kitten
    case prowler
    case champion
    case legend

    var id: Int { rawValue }

    /// The streak day on which this stage starts.
    var firstDay: Int {
        switch self {
        case .egg: return 1
        case .hatchling: return 3
        case .kitten: return 7
        case .prowler: return 14
        case .champion: return 30
        case .legend: return 60
        }
    }

    var name: String {
        switch self {
        case .egg: return "Mystery Egg"
        case .hatchling: return "Hatchling"
        case .kitten: return "Kitten"
        case .prowler: return "Prowler"
        case .champion: return "Champion"
        case .legend: return "Legend"
        }
    }

    var flameName: String {
        switch self {
        case .egg: return "Ember"
        case .hatchling: return "Orange flame"
        case .kitten: return "Ruby flame"
        case .prowler: return "Violet flame"
        case .champion: return "Blue flame"
        case .legend: return "Golden flame"
        }
    }

    var next: PetStage? { PetStage(rawValue: rawValue + 1) }

    static func stage(forStreak streak: Int) -> PetStage {
        allCases.last(where: { streak >= $0.firstDay }) ?? .egg
    }
}

nonisolated enum PetMood: String, Sendable {
    case happy
    case sleepy
    case sad

    /// Happy after today's Drop, sleepy while it waits, and sad when the streak is in danger.
    static func mood(for state: GamificationRules.StreakState, at date: Date) -> PetMood {
        switch state {
        case .playedToday: return .happy
        case .protectedByShield: return .sad
        case .continuesToday: return GamificationRules.isLastHours(at: date) ? .sad : .sleepy
        case .none: return .sleepy
        }
    }
}

/// Where an accessory is worn. The raw value is also the first part of the accessory ID,
/// which the security rules use to check that an item is in the right place.
nonisolated enum PetSlot: String, CaseIterable, Identifiable, Sendable {
    case neck
    case head
    case face

    var id: String { rawValue }
}

/// A cosmetic item for the pet (Feature 8). Prices are checked again on the server
/// (`spawnePetPrices()` in the rules).
nonisolated struct PetAccessory: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let slot: PetSlot
    let cost: Int

    var imageName: String { "pet_item_\(id)" }
}

nonisolated enum PetCatalog {
    static let all: [PetAccessory] = [
        PetAccessory(id: "neck_bowtie", name: "Bow Tie", slot: .neck, cost: 250),
        PetAccessory(id: "head_party", name: "Party Hat", slot: .head, cost: 350),
        PetAccessory(id: "face_glasses", name: "Gold Glasses", slot: .face, cost: 450),
        PetAccessory(id: "neck_scarf", name: "Cosy Scarf", slot: .neck, cost: 600),
        PetAccessory(id: "head_headset", name: "Pro Headset", slot: .head, cost: 900),
        PetAccessory(id: "face_shades", name: "Cool Shades", slot: .face, cost: 1100),
        PetAccessory(id: "head_ghutra", name: "Ghutra", slot: .head, cost: 1500),
        PetAccessory(id: "neck_medal", name: "Winner's Medal", slot: .neck, cost: 1800),
        PetAccessory(id: "head_crown", name: "Royal Crown", slot: .head, cost: 3000)
    ]

    static func item(_ id: String) -> PetAccessory? {
        all.first { $0.id == id }
    }

    /// Reads a saved outfit and ignores unknown items or items in the wrong slot.
    static func outfit(from value: Any?) -> [PetSlot: String] {
        guard let saved = value as? [String: Any] else { return [:] }
        var outfit: [PetSlot: String] = [:]
        for slot in PetSlot.allCases {
            if let id = saved[slot.rawValue] as? String, item(id)?.slot == slot {
                outfit[slot] = id
            }
        }
        return outfit
    }

    static func savedValue(_ outfit: [PetSlot: String]) -> [String: String] {
        var saved: [String: String] = [:]
        for (slot, id) in outfit { saved[slot.rawValue] = id }
        return saved
    }
}

/// A pet whose streak ended, stored at `users/{uid}/pastPets/{endedDay}`.
nonisolated struct PastPet: Identifiable, Equatable, Sendable {
    /// A pet is remembered once it has hatched. The rules use the same number.
    static let minimumDays = 3

    let endedDay: Int
    let days: Int
    let outfit: [PetSlot: String]

    var id: Int { endedDay }
    var stage: PetStage { PetStage.stage(forStreak: days) }

    init(endedDay: Int, days: Int, outfit: [PetSlot: String]) {
        self.endedDay = endedDay
        self.days = days
        self.outfit = outfit
    }

    init?(data: [String: Any]) {
        guard let endedDay = FirestoreValue.int(data["endedDay"]),
              let days = FirestoreValue.int(data["days"]) else { return nil }
        self.init(endedDay: endedDay, days: days, outfit: PetCatalog.outfit(from: data["outfit"]))
    }
}

/// The streak fields other players may see, stored at `playerPets/{uid}`.
/// The rules accept it only when it matches the owner's real streak.
nonisolated struct PublicPet: Equatable, Sendable {
    let streakCount: Int
    let bestStreakCount: Int
    let lastDropDay: Int
    let streakShields: Int
    let outfit: [String: String]

    /// Works for both the owner's user document and the public document.
    init(data: [String: Any]) {
        streakCount = FirestoreValue.int(data["streakCount"]) ?? 0
        bestStreakCount = FirestoreValue.int(data["bestStreakCount"]) ?? 0
        lastDropDay = FirestoreValue.int(data["lastDropDay"]) ?? -100
        streakShields = FirestoreValue.int(data["streakShields"]) ?? 0
        outfit = data["petOutfit"] as? [String: String] ?? [:]
    }

    var fields: [String: Any] {
        [
            "streakCount": streakCount,
            "bestStreakCount": bestStreakCount,
            "lastDropDay": lastDropDay,
            "streakShields": streakShields,
            "petOutfit": outfit
        ]
    }

    /// Worked out from the date, so an ended streak shows 0 even if its owner has not opened the app.
    func state(today: Int) -> GamificationRules.StreakState {
        GamificationRules.streakState(lastDropDay: lastDropDay, recordedStreak: streakCount,
                                      shields: streakShields, today: today)
    }
}
