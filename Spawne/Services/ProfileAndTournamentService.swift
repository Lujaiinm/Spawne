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
        var fields: [String: Any] = [
            "displayName": profile.displayName,
            "username": profile.displayName,
            "gamertag": profile.gamertag,
            "bio": profile.bio,
            "location": profile.location,
            "isPrivate": profile.isPrivate,
            "theme": profile.theme.rawValue,
            "showcaseBadges": profile.showcaseBadges
        ]
        if let avatarURL { fields["avatarURL"] = avatarURL }
        if let bannerURL { fields["bannerURL"] = bannerURL }
        let user = db.collection("users").document(uid)
        if !profile.isPrivate {
            try await user.setData(fields, merge: true)
            return
        }

        let card = db.collection("spawnePlayersPublic").document(uid)
        _ = try await db.runTransaction { [fields] transaction, errorPointer in
            do {
                let activity = try transaction.getDocument(card).data()?["activity"] as? String
                transaction.setData(fields, forDocument: user, merge: true)
                if activity.flatMap(PlayerActivityStatus.init(rawValue:)) != nil {
                    transaction.updateData(["activity": "", "isPlaying": false], forDocument: card)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func synchronizeActivityStatus(_ selection: PlayerActivityStatus? = nil) async throws {
        let uid = try await AuthService.shared.signInIfNeeded()
        let user = db.collection("users").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)

        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let profile = try transaction.getDocument(user).data() ?? [:]
                let status = selection ?? (profile["status"] as? String).flatMap(PlayerActivityStatus.init(rawValue:))
                guard let status else { return nil }

                let shareStatus = profile["isPrivate"] as? Bool != true
                let sharedFields = shareStatus ? try transaction.getDocument(card).data() : nil

                if selection != nil {
                    transaction.setData([
                        "status": status.rawValue,
                        "statusUpdatedAt": FieldValue.serverTimestamp()
                    ], forDocument: user, merge: true)
                }

                if let sharedFields {
                    let isPlaying = status == .inGame
                    if sharedFields["activity"] as? String != status.rawValue ||
                        sharedFields["isPlaying"] as? Bool != isPlaying {
                        transaction.updateData(["activity": status.rawValue, "isPlaying": isPlaying], forDocument: card)
                    }
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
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

    func setTournamentStatus(_ status: TournamentStatus, tournamentID: String) async throws {
        guard try await AuthService.shared.tournamentAccess().isAdmin else {
            throw TournamentError.adminRequired
        }
        try await db.collection("tournaments").document(tournamentID).updateData(["status": status.rawValue])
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
    case invalidTitle, missing, closed, full, invalidRegistration, adminRequired

    var errorDescription: String? {
        switch self {
        case .adminRequired: "An admin account is required to change registration."
        case .invalidTitle: "Enter a tournament title."
        case .missing: "This tournament has been removed."
        case .closed: "Registration has closed."
        case .full: "This tournament is full."
        case .invalidRegistration: "Could not confirm the registration."
        }
    }
}
