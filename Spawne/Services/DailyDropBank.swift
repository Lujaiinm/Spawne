import Foundation

/// A Daily Drop question. The correct answer is deliberately NOT stored in the app:
/// it lives in the server-only `dailyDropKeys` collection, which a player can read
/// only after they have finished that day's Drop.
///
/// Questions normally come from the Open Trivia DB API through `dailyDropSets/{day}`
/// (see `QuestionBankStore`). The built-in bank below is the backup for days without a set.
nonisolated struct DailyDropQuestion: Identifiable, Equatable, Sendable {
    enum Category: String {
        case gaming = "Gaming"
        case esports = "Esports"
        case gulf = "Gulf culture"
    }

    let id: Int
    let category: String
    let prompt: String
    let options: [String]

    init(id: Int, category: String, prompt: String, options: [String]) {
        self.id = id
        self.category = category
        self.prompt = prompt
        self.options = options
    }

    /// Reads one question of a published API set.
    init?(id: Int, data: [String: Any]) {
        guard let prompt = data["prompt"] as? String,
              let options = data["options"] as? [String],
              options.count == GamificationRules.answerLetters.count else { return nil }
        self.init(id: id, category: data["category"] as? String ?? "Gaming", prompt: prompt, options: options)
    }

    var fields: [String: Any] {
        ["category": category, "prompt": prompt, "options": options]
    }
}

nonisolated enum DailyDropBank {
    /// 14 slots x 3 questions. Day N uses slot N % 14, so the set rotates every two weeks.
    static func questions(forDay day: Int) -> [DailyDropQuestion] {
        let start = GamificationRules.slot(forDay: day) * GamificationRules.questionsPerDrop
        return Array(all[start..<(start + GamificationRules.questionsPerDrop)])
    }

    static let all: [DailyDropQuestion] = {
        let entries: [(DailyDropQuestion.Category, String, [String])] = [
            // Slot 0
            (.gaming, "Which of these Valorant maps has three bomb sites?", ["Bind", "Split", "Ascent", "Haven"]),
            (.gaming, "Which block do you need to build a Nether portal in Minecraft?", ["Bedrock", "Obsidian", "Netherrack", "Cobblestone"]),
            (.gaming, "Which company makes the PlayStation?", ["Nintendo", "Microsoft", "Sega", "Sony"]),
            // Slot 1
            (.gaming, "Which princess does Mario usually rescue?", ["Princess Peach", "Princess Zelda", "Princess Daisy", "Rosalina"]),
            (.esports, "How many players are on each team in a standard League of Legends match?", ["3", "4", "5", "6"]),
            (.gaming, "Which game celebrates a win with the message \"Victory Royale\"?", ["Apex Legends", "Fortnite", "PUBG", "Warzone"]),
            // Slot 2
            (.gaming, "What colour is the ghost Blinky in Pac-Man?", ["Red", "Pink", "Cyan", "Orange"]),
            (.gaming, "In Among Us, who are the crewmates trying to find?", ["The Captain", "The Engineer", "The Impostor", "The Spy"]),
            (.gaming, "Which of these consoles is made by Nintendo?", ["Xbox Series X", "Steam Deck", "PlayStation 5", "Switch"]),
            // Slot 3
            (.gaming, "Which game series stars Master Chief?", ["Destiny", "Halo", "Gears of War", "Doom"]),
            (.gaming, "Which Overwatch hero can rewind time with the Recall ability?", ["Mercy", "D.Va", "Tracer", "Widowmaker"]),
            (.esports, "What does \"GG\" mean in gaming chat?", ["Good game", "Get going", "Great goal", "Go go"]),
            // Slot 4
            (.gaming, "Which company makes the Xbox?", ["Sony", "Valve", "Nintendo", "Microsoft"]),
            (.esports, "In Rocket League, which sport do the cars play?", ["Basketball", "Football (soccer)", "Ice hockey", "Tennis"]),
            (.gulf, "Which Gulf city hosts the Esports World Cup?", ["Dubai", "Doha", "Riyadh", "Manama"]),
            // Slot 5
            (.gaming, "What is the name of the hero you play as in The Legend of Zelda?", ["Link", "Zelda", "Ganon", "Epona"]),
            (.esports, "What genre is Valorant?", ["Racing", "MOBA", "Fighting", "Tactical shooter"]),
            (.gaming, "Which Minecraft mob explodes when it gets close to you?", ["Zombie", "Creeper", "Skeleton", "Enderman"]),
            // Slot 6
            (.gaming, "Which company developed Fortnite?", ["Riot Games", "Valve", "Epic Games", "Blizzard"]),
            (.esports, "How many rounds does a team need to win a standard Valorant match?", ["13", "12", "15", "16"]),
            (.gaming, "What is the in-game currency of Fortnite called?", ["Robux", "Coins", "Gems", "V-Bucks"]),
            // Slot 7
            (.esports, "Which studio makes League of Legends?", ["Valve", "Riot Games", "Blizzard", "Ubisoft"]),
            (.gaming, "What is the in-game currency of Roblox called?", ["V-Bucks", "Gold", "Robux", "Credits"]),
            (.gulf, "What is the traditional Gulf coffee pot called?", ["Dallah", "Finjan", "Mabkhara", "Sadu"]),
            // Slot 8
            (.gulf, "What is the capital of Bahrain?", ["Muharraq", "Riffa", "Isa Town", "Manama"]),
            (.esports, "In Counter-Strike 2, which side plants the bomb?", ["Counter-Terrorists", "Terrorists", "Both sides", "Neither side"]),
            (.gaming, "Which puzzle game is built around a portal gun?", ["Portal", "Half-Life", "BioShock", "Doom"]),
            // Slot 9
            (.gaming, "In Pokémon, which type is strong against Water?", ["Fire", "Ground", "Grass", "Rock"]),
            (.gaming, "Which Pokémon is Ash's famous partner?", ["Eevee", "Charmander", "Squirtle", "Pikachu"]),
            (.gaming, "How many blocks make up each Tetris piece?", ["3", "4", "5", "6"]),
            // Slot 10
            (.gulf, "Bahrain's UNESCO-listed Pearling Path is in which city?", ["Muharraq", "Manama", "Riffa", "Sitra"]),
            (.gaming, "Which item makes Mario grow bigger?", ["Fire Flower", "Super Star", "Super Mushroom", "Cape Feather"]),
            (.gaming, "Which Nintendo hero is a pink puffball who copies enemies' powers?", ["Yoshi", "Kirby", "Toad", "Jigglypuff"]),
            // Slot 11
            (.gaming, "What does \"NPC\" stand for?", ["New player class", "Next power charge", "Network player count", "Non-player character"]),
            (.gaming, "Which studio made The Witcher 3: Wild Hunt?", ["Bethesda", "CD Projekt Red", "BioWare", "Rockstar Games"]),
            (.esports, "In gaming, what does \"FPS\" stand for as a genre?", ["Fast play session", "Free player server", "First-person shooter", "Final power strike"]),
            // Slot 12
            (.esports, "In Valorant, what is the bomb called?", ["The Spike", "The Core", "The Charge", "The Orb"]),
            (.gaming, "Which series is set in the fictional city of Los Santos?", ["Red Dead Redemption", "Watch Dogs", "Saints Row", "Grand Theft Auto"]),
            (.esports, "How many players does each team have on the pitch in EA Sports FC?", ["9", "11", "10", "12"]),
            // Slot 13
            (.gulf, "What is the traditional Gulf sitting room where guests gather called?", ["Souq", "Barjeel", "Majlis", "Dhow"]),
            (.gaming, "Which company made the Game Boy?", ["Sega", "Sony", "Atari", "Nintendo"]),
            (.gaming, "Which game lets you pick Survival or Creative mode in a world made of blocks?", ["Terraria", "Minecraft", "Roblox", "Fortnite"])
        ]

        let questions = entries.enumerated().map { index, entry in
            DailyDropQuestion(id: index, category: entry.0.rawValue, prompt: entry.1, options: entry.2)
        }
        assert(questions.count == GamificationRules.bankSlots * GamificationRules.questionsPerDrop,
               "The question bank must fill every answer-key slot.")
        assert(questions.allSatisfy { $0.options.count == GamificationRules.answerLetters.count })
        return questions
    }()
}
