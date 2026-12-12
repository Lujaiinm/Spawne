//
//  AuthService.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//
import FirebaseAuth

enum AuthService {
    static func signInIfNeeded() async throws {
        let auth = Auth.auth()

        if auth.currentUser == nil {
            _ = try await auth.signInAnonymously()
        }
    }
}
