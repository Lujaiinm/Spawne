//
//  GameLibraryService.swift
//  Spawne
//
//  Created by Guest User on 26/12/2026.
//

import Foundation
import FirebaseFirestore
import FirebaseAuth

final class GameLibraryService {

    static let shared = GameLibraryService()

    private let database = Firestore.firestore()

    private init() {}

    // MARK: Add a game to the personal library

    func addGame(
        _ game: RAWGGame,
        collection: String = "library",
        playStatus: String = "Not started"
    ) async throws {

        let uid = try await AuthService.shared.signInIfNeeded()

        let documentId = "\(uid)_rawg_\(game.id)"

        let reference = database
            .collection("games")
            .document(documentId)

        let initials = game.name
            .split(separator: " ")
            .prefix(3)
            .compactMap { $0.first }
            .map { String($0) }
            .joined()
            .uppercased()

        let data: [String: Any] = [
            "userId": uid,
            "rawgId": game.id,
            "name": game.name,
            "initials": initials,
            "imageURL": game.background_image ?? "",
            "genre": game.genres?.first?.name ?? "",
            "rating": game.rating ?? 0,
            "released": game.released ?? "",
            "platforms": game.platforms?.map {
                $0.platform.name
            } ?? [],
            "status": "",
            "collection": collection,
            "playStatus": collection == "wishlist" ? "" : playStatus,
            "hours": 0,
            "favorite": false,
            "createdAt": FieldValue.serverTimestamp()
        ]

        try await database.runTransaction { transaction, errorPointer in

            do {
                let document = try transaction.getDocument(reference)

                if !document.exists {
                    transaction.setData(data, forDocument: reference)
                }

            } catch let error as NSError {
                errorPointer?.pointee = error
            }

            return nil
        }
    }

    // MARK: Remove a game from the personal library
    
    func moveGame(
        documentId: String,
        collection: String,
        playStatus: String = "Not started"
    ) async throws {

        let uid = try await AuthService.shared.signInIfNeeded()

        let reference = database
            .collection("games")
            .document(documentId)

        let document = try await reference.getDocument()

        guard document.data()?["userId"] as? String == uid else {
            throw GameLibraryError.unauthorized
        }

        try await reference.updateData([
            "collection": collection,
            "playStatus": collection == "wishlist" ? "" : playStatus,
            "favorite": false,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }
    func fetchWishlistVisibility() async throws -> String {

        let uid = try await AuthService.shared.signInIfNeeded()

        let document = try await database
            .collection("users")
            .document(uid)
            .getDocument()

        let visibility = document.data()?["wishlistVisibility"] as? String

        return ["private", "friends", "followers"]
            .contains(visibility ?? "") ? visibility! : "private"
    }

    func updateWishlistVisibility(_ visibility: String) async throws {

        guard ["private", "friends", "followers"].contains(visibility) else {
            throw GameLibraryError.unauthorized
        }

        let uid = try await AuthService.shared.signInIfNeeded()

        try await database
            .collection("users")
            .document(uid)
            .setData([
                "wishlistVisibility": visibility
            ], merge: true)
    }
    
    func updatePlayStatus(
        documentId: String,
        playStatus: String
    ) async throws {

        let uid = try await AuthService.shared.signInIfNeeded()

        let reference = database
            .collection("games")
            .document(documentId)

        let document = try await reference.getDocument()

        guard document.data()?["userId"] as? String == uid,
              (document.data()?["collection"] as? String ?? "library") == "library"
        else {
            throw GameLibraryError.unauthorized
        }

        try await reference.updateData([
            "playStatus": playStatus,
            "updatedAt": FieldValue.serverTimestamp()
        ])
    }
    
    
    func removeGame(documentId: String) async throws {

        let uid = try await AuthService.shared.signInIfNeeded()

        let reference = database
            .collection("games")
            .document(documentId)

        let document = try await reference.getDocument()

        guard document.data()?["userId"] as? String == uid else {
            throw GameLibraryError.unauthorized
        }

        try await reference.delete()
    }

    // MARK: Retrieve games already added by the user

    func fetchAddedGameIDs() async throws -> Set<Int> {
        let uid = try await AuthService.shared.signInIfNeeded()

        let snapshot = try await database
            .collection("games")
            .whereField("userId", isEqualTo: uid)
            .getDocuments(source: .server)

        let ids = snapshot.documents.compactMap { document -> Int? in
            let data = document.data()

            if let id = data["rawgId"] as? Int {
                return id
            }

            if let id = data["rawgId"] as? String {
                return Int(id)
            }

            let prefix = "\(uid)_rawg_"

            if document.documentID.hasPrefix(prefix) {
                return Int(document.documentID.dropFirst(prefix.count))
            }

            return nil
        }

        print("Already added RAWG games: \(ids)")

        return Set(ids)
    }
}

enum GameLibraryError: LocalizedError {

    case unauthorized

    var errorDescription: String? {
        switch self {
        case .unauthorized:
            return "You cannot modify another user's game library."
        }
    }
}
