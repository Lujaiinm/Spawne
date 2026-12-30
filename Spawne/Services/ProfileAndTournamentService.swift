import Foundation
import FirebaseFirestore
import FirebaseAuth
import UIKit

@MainActor
final class ProfileAndTournamentService {
    static let shared = ProfileAndTournamentService()
    private let db = Firestore.firestore()

    private init() {}

    func loadProfile() async throws -> UserProfileModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        let user = db.collection("users").document(uid)
        let snapshot = try await user.getDocument()
        let profile = UserProfileModel(data: snapshot.data() ?? [:])
        if profile.avatarURL != nil || profile.bannerURL != nil {
            try? await syncSharedProfilePhotos(for: user)
        }
        return profile
    }

    private func syncSharedProfilePhotos(for user: DocumentReference) async throws {
        let media = db.collection("playerProfilePhotos").document(user.documentID)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                let data = try transaction.getDocument(user).data() ?? [:]
                let current = try transaction.getDocument(media).data()
                let uploads = Self.profilePhotoFields(data)
                if current?["avatarURL"] as? String != uploads["avatarURL"]
                    || current?["bannerURL"] as? String != uploads["bannerURL"] {
                    transaction.setData(uploads, forDocument: media)
                }
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    private nonisolated static func profilePhotoFields(_ data: [String: Any]) -> [String: String] {
        let avatar = data["avatarURL"] as? String
        let banner = data["bannerURL"] as? String
        return [
            "avatarURL": CloudinaryService.imageURL(avatar) == nil ? "" : (avatar ?? ""),
            "bannerURL": CloudinaryService.imageURL(banner) == nil ? "" : (banner ?? "")
        ]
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
        let media = db.collection("playerProfilePhotos").document(uid)
        let changesPhoto = avatarURL != nil || bannerURL != nil
        let isPrivate = profile.isPrivate
        _ = try await db.runTransaction { [fields] transaction, errorPointer in
            do {
                let shared = try transaction.getDocument(card).data()
                if changesPhoto {
                    let previous = try transaction.getDocument(user).data() ?? [:]
                    let photos = Self.profilePhotoFields(previous.merging(fields) { _, new in new })
                    transaction.setData(photos, forDocument: media)
                }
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

    // Start, renew or end the foreground presence lease for the authenticated account.
    // Store a manual choice separately; a heartbeat must never reset a manual timer.
    func updateActivitySession(userID: String, sessionID: String, startedAt: Date,
                               start: Bool, active: Bool) async throws {
        guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
        let owner = db.collection("users").document(userID)
        let shared = db.collection("playerPresence").document(userID)
        let card = db.collection("spawnePlayersPublic").document(userID)
        _ = try await writePresenceWithFallback { publish in
            guard Auth.auth().currentUser?.uid == userID else { throw CancellationError() }
            _ = try await db.runTransaction { transaction, errorPointer in
                do {
                    let lease = Timestamp(date: active ? Date().addingTimeInterval(65) : Date())
                    let data = try transaction.getDocument(owner).data() ?? [:]
                    if start {
                        // An older in-flight request must not overwrite a newer foreground session.
                        if let later = (data["statusSessionStartedAt"] as? Timestamp)?.dateValue(),
                           later > startedAt { return nil }
                    } else {
                        guard data["statusSessionID"] as? String == sessionID else { return nil }
                    }
                    let existing = PlayerPresence(profile: data)
                    let manualExpiry: Any = existing.automatic
                        ? NSNull() as Any
                        : (existing.expiresAt.map { Timestamp(date: $0) as Any } ?? NSNull())
                    let fields: [String: Any] = [
                        "status": existing.chosenStatus.rawValue,
                        "statusMessage": existing.message,
                        "statusVisibility": existing.visibility.rawValue,
                        "statusExpiresAt": manualExpiry,
                        "statusSessionExpiresAt": lease
                    ]
                    var ownerFields = fields
                    ownerFields["statusAutomatic"] = existing.automatic
                    ownerFields["statusSessionID"] = sessionID
                    ownerFields["statusSessionStartedAt"] = Timestamp(date: startedAt)
                    let publicCard = try transaction.getDocument(card).data()
                    transaction.setData(ownerFields, forDocument: owner, merge: true)
                    if publish { transaction.setData(fields, forDocument: shared) }
                    Self.clearPublicActivity(on: card, current: publicCard, in: transaction)
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        }
    }

    func saveActivityStatus(
        _ selection: PlayerActivityStatus,
        message: String,
        visibility: ActivityVisibility,
        durationMinutes: Int,
        automatic: Bool = false
    ) async throws -> Bool {
        let uid = try await AuthService.shared.signInIfNeeded()
        let session = ActivityPresenceController.shared.foregroundSession(for: uid)
        let minutes = !automatic && [30, 60, 240].contains(durationMinutes) ? durationMinutes : 0
        let expiresAt = minutes == 0 ? nil : Date().addingTimeInterval(Double(minutes) * 60)
        let owner = db.collection("users").document(uid)
        let shared = db.collection("playerPresence").document(uid)
        let card = db.collection("spawnePlayersPublic").document(uid)
        let prefs: [String: Any] = [
            "status": (automatic ? PlayerActivityStatus.online : selection).rawValue,
            "statusMessage": String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)),
            "statusVisibility": visibility.rawValue,
            "statusExpiresAt": expiresAt.map { Timestamp(date: $0) as Any } ?? NSNull()
        ]
        return try await writePresenceWithFallback { publish in
            guard Auth.auth().currentUser?.uid == uid else { throw CancellationError() }
            _ = try await db.runTransaction { transaction, errorPointer in
                do {
                    let data = try transaction.getDocument(owner).data() ?? [:]
                    let publicCard = try transaction.getDocument(card).data()
                    let newerSession = (data["statusSessionStartedAt"] as? Timestamp)?.dateValue()
                    let renewSession = session.map { (newerSession ?? .distantPast) <= $0.startedAt } ?? false
                    var fields = prefs
                    fields["statusSessionExpiresAt"] = renewSession
                        ? Timestamp(date: Date().addingTimeInterval(65))
                        : data["statusSessionExpiresAt"] as? Timestamp ?? Timestamp(date: Date())
                    var ownerFields = fields
                    if renewSession, let session {
                        ownerFields["statusSessionID"] = session.id
                        ownerFields["statusSessionStartedAt"] = Timestamp(date: session.startedAt)
                    }
                    ownerFields["statusAutomatic"] = automatic
                    ownerFields["statusDurationMinutes"] = minutes
                    ownerFields["statusUpdatedAt"] = FieldValue.serverTimestamp()
                    transaction.setData(ownerFields, forDocument: owner, merge: true)
                    if publish { transaction.setData(fields, forDocument: shared) }
                    Self.clearPublicActivity(on: card, current: publicCard, in: transaction)
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        }
    }

    private func writePresenceWithFallback(
        _ write: (Bool) async throws -> Void
    ) async throws -> Bool {
        do {
            try await write(true)
            return true
        } catch let error as NSError where error.domain == FirestoreErrorDomain
            && error.code == FirestoreErrorCode.Code.permissionDenied.rawValue {
            // Until the shared rule is deployed, retain the owner's settings and session.
            try await write(false)
            return false
        }
    }

    private nonisolated static func clearPublicActivity(
        on card: DocumentReference, current: [String: Any]?, in transaction: Transaction
    ) {
        guard let current,
              current["activity"] as? String != "" || current["isPlaying"] as? Bool != false else { return }
        transaction.updateData(["activity": "", "isPlaying": false], forDocument: card)
    }

    func observeTournaments() -> AsyncThrowingStream<[TournamentModel], Error> {
        AsyncThrowingStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let listener = db.collection("tournaments").addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                let events = snapshot.documents.compactMap {
                    TournamentModel(id: $0.documentID, data: $0.data())
                }.sorted { left, right in
                    let leftDate = left.scheduledAt ?? .distantFuture
                    let rightDate = right.scheduledAt ?? .distantFuture
                    if leftDate != rightDate { return leftDate < rightDate }
                    return left.title.localizedStandardCompare(right.title) == .orderedAscending
                }
                continuation.yield(events)
            }
            continuation.onTermination = { _ in listener.remove() }
        }
    }

    func createTournament(
        title: String,
        game: String,
        mode: String,
        scheduledAt: Date,
        prize: String,
        maxTeams: Int,
        bracketNotes: String,
        coverURL: String?
    ) async throws -> TournamentModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        guard try await AuthService.shared.tournamentAccess().canHost else { throw TournamentError.hostRequired }
        guard (1...80).contains(title.count), (1...60).contains(game.count),
              (2...160).contains(maxTeams) else {
            throw TournamentError.invalidTitle
        }
        let document = db.collection("tournaments").document()
        var data: [String: Any] = [
            "title": title,
            "gameTitle": game,
            "mode": mode,
            "scheduleText": TournamentModel.scheduleLabel(for: scheduledAt),
            "scheduledAt": Timestamp(date: scheduledAt),
            "prizeOrXP": prize,
            "maxTeams": maxTeams,
            "bracketNotes": bracketNotes,
            "registeredUserIds": [String](),
            "status": "Upcoming",
            "createdBy": uid
        ]
        if let coverURL { data["coverURL"] = coverURL }
        guard let tournament = TournamentModel(id: document.documentID, data: data) else {
            throw TournamentError.invalidTitle
        }
        try await document.setData(data)
        return tournament
    }

    func editTournament(_ id: String, title: String, game: String, mode: String, scheduledAt: Date,
                        prize: String, maxTeams: Int, bracketNotes: String, coverURL: String?) async throws -> TournamentModel {
        let uid = try await AuthService.shared.signInIfNeeded()
        let access = try await AuthService.shared.tournamentAccess()
        guard access.canHost || access.isAdmin else { throw TournamentError.hostRequired }
        guard (1...80).contains(title.count), (1...60).contains(game.count),
              (2...160).contains(maxTeams) else {
            throw TournamentError.invalidTitle
        }
        let document = db.collection("tournaments").document(id)
        let fields: [String: Any] = [
            "title": title, "gameTitle": game, "mode": mode,
            "scheduleText": TournamentModel.scheduleLabel(for: scheduledAt), "scheduledAt": Timestamp(date: scheduledAt),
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
                var updates = fields
                if let coverURL {
                    guard access.canHost, event.createdBy == uid else { throw TournamentError.hostRequired }
                    updates["coverURL"] = coverURL.isEmpty ? FieldValue.delete() : coverURL as Any
                }
                transaction.updateData(updates, forDocument: document)
                var saved = data.merging(fields) { _, new in new }
                if let coverURL { saved["coverURL"] = coverURL.isEmpty ? nil : coverURL }
                return TournamentModel(id: id, data: saved)
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
        guard let saved = result as? TournamentModel else { throw TournamentError.missing }
        return saved
    }

    func deleteTournament(_ id: String) async throws {
        let uid = try await AuthService.shared.signInIfNeeded()
        let access = try await AuthService.shared.tournamentAccess()
        let document = db.collection("tournaments").document(id)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                guard let data = try transaction.getDocument(document).data(),
                      let event = TournamentModel(id: id, data: data) else { return nil }
                guard access.isAdmin || (access.canHost && event.createdBy == uid) else {
                    throw TournamentError.hostRequired
                }
                guard event.canDelete else { throw TournamentError.deleteWithEntries }
                transaction.deleteDocument(document)
                return nil
            } catch {
                errorPointer?.pointee = error as NSError
                return nil
            }
        }
    }

    func setTournamentStatus(_ status: TournamentStatus, tournamentID: String) async throws {
        let uid = try await AuthService.shared.signInIfNeeded()
        let access = try await AuthService.shared.tournamentAccess()
        let document = db.collection("tournaments").document(tournamentID)
        _ = try await db.runTransaction { transaction, errorPointer in
            do {
                guard let data = try transaction.getDocument(document).data(),
                      let event = TournamentModel(id: tournamentID, data: data) else {
                    throw TournamentError.missing
                }
                guard access.isAdmin || (status == .cancelled && access.canHost && event.createdBy == uid) else {
                    throw TournamentError.adminRequired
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
    case closeFirst, invalidScore, invalidBracket, bracketLocked, capacityBelowEntries, deleteWithEntries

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
        case .deleteWithEntries: "This tournament has entries or a bracket. Cancel it to keep its history."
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


// App-wide presence lifecycle. The short lease expires even if iOS kills the process.
@MainActor
final class ActivityPresenceController {
    static let shared = ActivityPresenceController()

    private struct Session {
        let uid: String
        let id: String
        let startedAt: Date
    }

    private var current: Session?
    private var heartbeat: Task<Void, Never>?

    func foregroundSession(for uid: String) -> (id: String, startedAt: Date)? {
        guard UIApplication.shared.applicationState == .active else { return nil }
        enterForeground()
        guard let current, current.uid == uid else { return nil }
        return (current.id, current.startedAt)
    }

    func enterForeground() {
        guard let uid = Auth.auth().currentUser?.uid else { return }
        guard current?.uid != uid else { return }
        leaveForeground()
        let session = Session(uid: uid, id: UUID().uuidString, startedAt: Date())
        current = session
        heartbeat = Task {
            var start = true
            while !Task.isCancelled, current?.id == session.id,
                  Auth.auth().currentUser?.uid == session.uid {
                do {
                    try await ProfileAndTournamentService.shared.updateActivitySession(
                        userID: session.uid, sessionID: session.id, startedAt: session.startedAt,
                        start: start, active: true
                    )
                    start = false
                } catch {
                    print("Presence update failed: \(error.localizedDescription)")
                }
                do { try await Task.sleep(for: .seconds(start ? 5 : 20)) }
                catch { break }
            }
        }
    }

    func prepareForSignOut() async {
        leaveForeground()
        // Give the final write a moment; do not prevent logout if the network is unavailable.
        try? await Task.sleep(for: .seconds(1))
    }

    func leaveForeground() {
        guard let session = current else { return }
        let pending = heartbeat
        current = nil
        heartbeat = nil
        pending?.cancel()

        // Allow a brief best-effort write after the app moves to the background.
        let app = UIApplication.shared
        var backgroundTask = UIBackgroundTaskIdentifier.invalid
        backgroundTask = app.beginBackgroundTask(withName: "Spawne presence") {
            if backgroundTask != .invalid {
                app.endBackgroundTask(backgroundTask)
                backgroundTask = .invalid
            }
        }
        Task { @MainActor in
            defer {
                if backgroundTask != .invalid {
                    app.endBackgroundTask(backgroundTask)
                    backgroundTask = .invalid
                }
            }
            // Prevent a late foreground claim racing ahead of the final offline write.
            await pending?.value
            do {
                try await ProfileAndTournamentService.shared.updateActivitySession(
                    userID: session.uid, sessionID: session.id, startedAt: session.startedAt,
                    start: false, active: false
                )
            } catch {
                print("Presence close failed; the lease will expire.")
            }
        }
    }
}
