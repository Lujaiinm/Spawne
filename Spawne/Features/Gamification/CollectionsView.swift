//
//  CollectionsView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
//

import SwiftUI

struct CollectionsView: View {
    private struct Collectible: Identifiable {
        let name: String
        let kind: String
        let icon: String
        let unlockHint: String?

        var id: String { name }
    }

    @State private var featuredItem = "Pulse Starter"

    private let items = [
        Collectible(name: "Pulse Starter", kind: "Badge", icon: "bolt.fill", unlockHint: nil),
        Collectible(name: "Squad Signal", kind: "Badge", icon: "person.2.fill", unlockHint: nil),
        Collectible(name: "Violet Circuit", kind: "Profile frame", icon: "person.crop.square", unlockHint: nil),
        Collectible(name: "Streak Spark", kind: "Badge", icon: "flame.fill", unlockHint: "Reach a 7-day streak."),
        Collectible(name: "Arcade Glow", kind: "Profile frame", icon: "gamecontroller.fill", unlockHint: "Play five matches.")
    ]

    var body: some View {
        GamificationPage(title: "Collections", subtitle: "Browse your rewards and feature a favorite.") {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(items.filter { $0.unlockHint == nil }.count) of \(items.count) collected")
                    .font(.headline)
                    .foregroundStyle(GamificationStyle.statusAccent)
                Text("Featured reward: \(featuredItem)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .gamificationCard()

            ForEach(items) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Label(item.name, systemImage: item.icon)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    Text(item.kind)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if let hint = item.unlockHint {
                        Label("Locked", systemImage: "lock.fill")
                            .font(.subheadline.bold())
                        Text(hint)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else if featuredItem == item.name {
                        Label("Featured", systemImage: "star.fill")
                            .font(.subheadline.bold())
                            .foregroundStyle(GamificationStyle.statusAccent)
                    } else {
                        Button {
                            featuredItem = item.name
                        } label: {
                            Label("Feature reward", systemImage: "star")
                                .font(.subheadline.bold())
                                .padding(.horizontal, 12)
                                .frame(minHeight: 44)
                                .foregroundStyle(.white)
                                .background(GamificationStyle.violet, in: RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Feature \(item.name)")
                    }
                }
                .gamificationCard()
            }
        }
    }
}

#Preview("Light") {
    CollectionsView()
        .preferredColorScheme(.light)
}

#Preview("Dark") {
    CollectionsView()
        .preferredColorScheme(.dark)
}
