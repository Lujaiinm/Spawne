//
//  SpawneApp.swift
//  Spawne
//
//  Created by Lujain Saleh on 28/11/2026.
//

import SwiftUI
import FirebaseCore

@main
struct SpawneApp: App {
    init() {
            FirebaseApp.configure()
        }
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
