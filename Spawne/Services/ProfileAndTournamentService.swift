import Foundation
import FirebaseFirestore

@MainActor
final class ProfileAndTournamentService {
    static let shared = ProfileAndTournamentService()
    private let db = Firestore.firestore()

    private init() {}

    func loadProfile() async throws -> UserProfileModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        let snapshot = try await db.collection("users").document(uid).getDocument()
        return UserProfileModel(data: snapshot.data() ?? [:])
    }

    func saveProfile(_ profile: UserProfileModel, avatarURL: String?, bannerURL: String?) async throws {
        let uid = try await AuthService.shared.signInIfNeeded()
        let name = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...60).contains(name.count), profile.bio.count <= 120 else {
            throw ProfileInputError.invalidLengths
        }
        var fields: [String: Any] = [
            "displayName": name,
            "bio": profile.bio,
            "location": profile.location,
            "isPrivate": profile.isPrivate,
            "theme": profile.theme.rawValue,
            "showcaseBadges": profile.showcaseBadges
        ]
        if let avatarURL { fields["avatarURL"] = avatarURL }
        if let bannerURL { fields["bannerURL"] = bannerURL }
        let user = db.collection("users").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)
        let isPrivate = profile.isPrivate
        _ = try await db.runTransaction { [fields] transaction, errorPointer in
            do {
                let shared = try transaction.getDocument(card).data()
                transaction.setData(fields, forDocument: user, merge: true)
                if let shared {
                    if isPrivate {
                        let activity = shared["activity"] as? String
                        if activity.flatMap(PlayerActivityStatus.init(rawValue:)) != nil {
                            transaction.updateData(["activity": "", "isPlaying": false], forDocument: card)
                        }
                    } else {
                        if shared["name"] as? String != name {
                            transaction.updateData(["name": name], forDocument: card)
                        }
                    }
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    static func normalizedGamertag(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        return tag.range(of: "^[A-Za-z0-9_]{3,24}$", options: .regularExpression) != nil ? tag : nil
    }

    func saveGamertag(_ input: String) async throws -> String {
        guard let gamertag = Self.normalizedGamertag(input) else {
            throw ProfileInputError.invalidGamertag
        }
        let uid = try await AuthService.shared.signInIfNeeded()
        let user = db.collection("users").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let profile = try transaction.getDocument(user).data() ?? [:]
                let isPrivate = profile["isPrivate"] as? Bool == true
                let shared = isPrivate ? nil : try transaction.getDocument(card).data()
                var fields: [String: Any] = ["gamertag": gamertag, "username": gamertag]
                if profile["displayName"] == nil,
                   let legacyName = profile["username"] as? String,
                   !legacyName.isEmpty {
                    fields["displayName"] = legacyName
                }
                transaction.setData(fields, forDocument: user, merge: true)
                if let shared, shared["handle"] as? String != gamertag {
                    transaction.updateData(["handle": gamertag], forDocument: card)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        return gamertag
    }

    func synchronizeActivityStatus() async throws {
        let uid = try await AuthService.shared.signInIfNeeded()
        let user = db.collection("users").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let fields = try transaction.getDocument(user).data() ?? [:]
                guard fields["status"] != nil else { return nil }
                let shared = try transaction.getDocument(card).data()
                let publicStatus = PlayerPresence(profile: fields)
                    .publicCardStatus(isPrivate: fields["isPrivate"] as? Bool == true)
                Self.updatePublicActivity(publicStatus, on: card, current: shared, in: transaction)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }

    // Returns false if the project can save preferences but cannot publish advanced status.
    func saveActivityStatus(
        _ selection: PlayerActivityStatus,
        message: String,
        visibility: ActivityVisibility,
        durationMinutes: Int
    ) async throws -> Bool {
        let uid = try await AuthService.shared.signInIfNeeded()
        let minutes = [30, 60, 240].contains(durationMinutes) ? durationMinutes : 0
        let expiresAt = minutes == 0 ? nil : Date().addingTimeInterval(Double(minutes) * 60)
        let presence: [String: Any] = [
            "status": selection.rawValue,
            "statusMessage": String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)),
            "statusVisibility": visibility.rawValue,
            "statusExpiresAt": expiresAt.map { Timestamp(date: $0) as Any } ?? NSNull()
        ]

        do {
            try await writeActivityStatus(presence, durationMinutes: minutes, userID: uid, publish: true)
            return true
        } catch let error as NSError
            where error.domain == FirestoreErrorDomain
                && error.code == FirestoreErrorCode.Code.permissionDenied.rawValue {
            guard AuthService.shared.currentUserId == uid else { throw CancellationError() }
            try await writeActivityStatus(presence, durationMinutes: minutes, userID: uid, publish: false)
            return visibility == .nobody || (visibility == .everyone && minutes == 0 && message.isEmpty)
        }
    }

    private func writeActivityStatus(
        _ presence: [String: Any], durationMinutes: Int, userID: String, publish: Bool
    ) async throws {
        let user = db.collection("users").document(userID)
        let card = db.collection("spawnePlayersPublic").document(userID)
        let sharedPresence = db.collection("playerPresence").document(userID)
        var ownerFields = presence
        ownerFields["statusDurationMinutes"] = durationMinutes
        ownerFields["statusUpdatedAt"] = FieldValue.serverTimestamp()

        _ = try await db.runTransaction { [ownerFields] transaction, errorPointer in
            do {
                let profile = try transaction.getDocument(user).data() ?? [:]
                let shared = try transaction.getDocument(card).data()
                let publicStatus = PlayerPresence(profile: presence)
                    .publicCardStatus(isPrivate: profile["isPrivate"] as? Bool == true)
                transaction.setData(ownerFields, forDocument: user, merge: true)
                if publish { transaction.setData(presence, forDocument: sharedPresence) }
                Self.updatePublicActivity(publicStatus, on: card, current: shared, in: transaction)
            } catch {
                errorPointer?.pointee = error as NSError
            }
            return nil
        }
    }

    private nonisolated static func updatePublicActivity(
        _ status: String, on card: DocumentReference, current: [String: Any]?, in transaction: Transaction
    ) {
        guard let current else { return }
        let isPlaying = status == PlayerActivityStatus.inGame.rawValue
        guard current["activity"] as? String != status || current["isPlaying"] as? Bool != isPlaying else { return }
        transaction.updateData(["activity": status, "isPlaying": isPlaying], forDocument: card)
    }

    func loadTournaments() async throws -> [TournamentModel] {
        _ = try await AuthService.shared.signInIfNeeded()
        let snapshot = try await db.collection("tournaments").getDocuments()
        return snapshot.documents.compactMap {
            TournamentModel(id: $0.documentID, data: $0.data())
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func createTournament(
        title: String,
        game: String,
        mode: String,
        schedule: String,
        prize: String,
        maxTeams: Int,
        bracketNotes: String
    ) async throws -> TournamentModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        guard try await AuthService.shared.tournamentAccess().canHost else { throw TournamentError.hostRequired }
        guard (1...80).contains(title.count), (1...60).contains(game.count),
              (1...120).contains(schedule.count), (2...160).contains(maxTeams) else {
            throw TournamentError.invalidTitle
        }
        let document = db.collection("tournaments").document()
        let data: [String: Any] = [
            "title": title,
            "gameTitle": game,
            "mode": mode,
            "scheduleText": schedule,
            "prizeOrXP": prize,
            "maxTeams": maxTeams,
            "bracketNotes": bracketNotes,
            "registeredUserIds": [String](),
            "status": "Upcoming",
            "createdBy": uid
        ]
        guard let tournament = TournamentModel(id: document.documentID, data: data) else {
            throw TournamentError.invalidTitle
        }
        try await document.setData(data)
        return tournament
    }

    func editTournament(_ id: String, title: String, game: String, mode: String, schedule: String,
                        prize: String, maxTeams: Int, bracketNotes: String) async throws -> TournamentModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        let access = try await AuthService.shared.tournamentAccess()
        guard access.canHost || access.isAdmin else { throw TournamentError.hostRequired }
        guard (1...80).contains(title.count), (1...60).contains(game.count),
              (1...120).contains(schedule.count), (2...160).contains(maxTeams) else {
            throw TournamentError.invalidTitle
        }
        let document = db.collection("tournaments").document(id)
        let fields: [String: Any] = [
            "title": title, "gameTitle": game, "mode": mode, "scheduleText": schedule,
            "prizeOrXP": prize, "maxTeams": maxTeams, "bracketNotes": bracketNotes
        ]
        let result = try await db.runTransaction { transaction, errorPointer in
            do {
                guard let data = try transaction.getDocument(document).data(),
                      let event = TournamentModel(id: id, data: data) else { throw TournamentError.missing }
                guard access.isAdmin || event.createdBy == uid else { throw TournamentError.hostRequired }
                guard event.status != TournamentStatus.cancelled.rawValue, event.bracketEntrants.isEmpty else {
                    throw TournamentError.bracketLocked
                }
                guard maxTeams >= event.registeredUserIds.count else { throw TournamentError.capacityBelowEntries }
                transaction.updateData(fields, forDocument: document)
                return TournamentModel(id: id, data: data.merging(fields) { _, new in new })
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let saved = result as? TournamentModel else { throw TournamentError.missing }
        return saved
    }

    func setTournamentStatus(_ status: TournamentStatus, tournamentID: String) async throws {
        guard try await AuthService.shared.tournamentAccess().isAdmin else {
            throw TournamentError.adminRequired
        }
        let document = db.collection("tournaments").document(tournamentID)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                guard let data = try transaction.getDocument(document).data(),
                      let event = TournamentModel(id: tournamentID, data: data) else {
                    throw TournamentError.missing
                }
                guard event.status != TournamentStatus.cancelled.rawValue,
                      status != .open || event.bracketEntrants.isEmpty else { throw TournamentError.bracketLocked }
                transaction.updateData(["status": status.rawValue], forDocument: document)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func updateBracket(tournamentID: String, score: (matchID: String, left: Int, right: Int)? = nil) async throws -> TournamentModel {
        guard try await AuthService.shared.tournamentAccess().isAdmin else { throw TournamentError.adminRequired }
        let document = db.collection("tournaments").document(tournamentID)
        let result = try await db.runTransaction { transaction, errorPointer in
            do {
                guard let data = try transaction.getDocument(document).data(),
                      var event = TournamentModel(id: tournamentID, data: data) else { throw TournamentError.missing }
                guard event.status.lowercased() == "closed" else { throw TournamentError.closeFirst }
                if let score {
                    guard (0...99).contains(score.left), (0...99).contains(score.right),
                          score.left != score.right,
                          event.matches.contains(where: { $0.id == score.matchID && $0.readyForScore }) else {
                        throw TournamentError.invalidScore
                    }
                    event.bracketScores[score.matchID] = [score.left, score.right]
                } else {
                    var seen = Set<String>()
                    let entries = event.registeredUserIds.filter { seen.insert($0).inserted }
                    guard event.bracketEntrants.isEmpty, (2...160).contains(entries.count) else {
                        throw TournamentError.invalidBracket
                    }
                    event.bracketEntrants = entries
                    event.bracketScores = [:]
                }
                transaction.updateData([
                    "bracketEntrants": event.bracketEntrants,
                    "bracketScores": event.bracketScores
                ], forDocument: document)
                return event
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let event = result as? TournamentModel else { throw TournamentError.invalidBracket }
        return event
    }

    func setRegistration(tournamentID: String, registered: Bool) async throws -> [String] {
        let uid = try await AuthService.shared.signInIfNeeded()
        let document = db.collection("tournaments").document(tournamentID)
        let legacyCapacity = tournamentID == "gulf_clash" ? 160 : 32
        let result = try await db.runTransaction { @Sendable transaction, errorPointer in
            do {
                let snapshot = try transaction.getDocument(document)
                guard let data = snapshot.data() else { throw TournamentError.missing }
                var ids = data["registeredUserIds"] as? [String] ?? []
                let alreadyRegistered = ids.contains(uid)
                guard registered != alreadyRegistered else { return ids }
                guard (data["bracketEntrants"] as? [String] ?? []).isEmpty else { throw TournamentError.bracketLocked }
                guard (data["status"] as? String)?.lowercased() != "cancelled" else { throw TournamentError.closed }

                if registered {
                    let status = (data["status"] as? String ?? "Upcoming").lowercased()
                    guard ["upcoming", "open"].contains(status) else { throw TournamentError.closed }
                    let capacity = data["maxTeams"] as? Int ?? legacyCapacity
                    guard ids.count < capacity else { throw TournamentError.full }
                    ids.append(uid)
                } else {
                    ids.removeAll { $0 == uid }
                }

                transaction.updateData(["registeredUserIds": ids], forDocument: document)
                return ids
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let ids = result as? [String] else { throw TournamentError.invalidRegistration }
        return ids
    }
}

nonisolated private enum TournamentError: LocalizedError {
    case invalidTitle, missing, closed, full, invalidRegistration, adminRequired, hostRequired
    case closeFirst, invalidScore, invalidBracket, bracketLocked, capacityBelowEntries

    var errorDescription: String? {
        switch self {
        case .adminRequired: "An admin account is required to change registration."
        case .hostRequired: "A Game Host account is required to create a tournament."
        case .invalidTitle: "Enter a title, game, and schedule within the displayed limits."
        case .closeFirst: "Close registration before publishing or scoring the bracket."
        case .invalidScore: "Enter two different scores from 0 to 99 for a match that is ready."
        case .invalidBracket: "A new bracket needs between 2 and 160 registered entrants."
        case .bracketLocked: "This action is unavailable after cancellation or bracket publication."
        case .capacityBelowEntries: "Capacity cannot be lower than the number of registered entrants."
        case .missing: "This tournament has been removed."
        case .closed: "Registration has closed."
        case .full: "This tournament is full."
        case .invalidRegistration: "Could not confirm the registration."
        }
    }
}

private enum ProfileInputError: LocalizedError {
    case invalidLengths, invalidGamertag
    var errorDescription: String? {
        switch self {
        case .invalidLengths: "Enter a display name of 1–60 characters and a bio up to 120 characters."
        case .invalidGamertag: "Use 3–24 letters, numbers, or underscores for your gamertag."
        }
    }
}
