//
//  AuthService.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import Foundation
import FirebaseAuth

@MainActor
final class AuthService {

    static let shared = AuthService()

    private init() {}

    var currentUserId: String? {
        Auth.auth().currentUser?.uid
    }

    func signInIfNeeded() async throws -> String {

        if let user = Auth.auth().currentUser {
            return user.uid
        }

        let result = try await Auth.auth().signInAnonymously()

        return result.user.uid
    }
}
