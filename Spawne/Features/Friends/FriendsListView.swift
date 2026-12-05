//
//  FriendsListView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted by Aesha Janahi on Dec 3

import SwiftUI

struct FriendsListView: View {
    private let onJoin: ((String) -> Void)?
    private let onMessage: ((String) -> Void)?

    init(
        onJoin: ((String) -> Void)? = nil,
        onMessage: ((String) -> Void)? = nil
    ) {
        self.onJoin = onJoin
        self.onMessage = onMessage
    }

    private enum Filter: String, CaseIterable {
        case friends = "Friends"
        case requests = "Requests"
        case discover = "Discover"
    }

    private struct Player: Identifiable {
        let name: String
        let handle: String
        let activity: String
        var isPlaying = false

        var id: String { handle }
    }

    @State private var search = ""
    @State private var filter = Filter.friends
    @State private var feedback: String?
    @State private var sentRequests: Set<String> = []

    @State private var friends = [
        Player(name: "Zayed", handle: "@zayed.exe", activity: "Valorant · Competitive", isPlaying: true),
        Player(name: "Maya", handle: "@mayaplays", activity: "Overwatch 2 · Quick play", isPlaying: true),
        Player(name: "Omar", handle: "@omarr", activity: "Online · 2m ago"),
        Player(name: "Sara", handle: "@sara.gg", activity: "In menus"),
        Player(name: "Lina", handle: "@linax", activity: "Online")
    ]

    @State private var requests = [
        Player(name: "Hamad", handle: "@hamadplays", activity: "8 mutual friends"),
        Player(name: "Reem", handle: "@reem.gg", activity: "5 mutual friends"),
        Player(name: "Ali", handle: "@aliace", activity: "3 mutual friends")
    ]

    private let discoveries = [
        Player(name: "Khalid", handle: "@khalidfps", activity: "Valorant"),
        Player(name: "Dana", handle: "@danapixel", activity: "Fortnite"),
        Player(name: "Yusuf", handle: "@yusufrl", activity: "Rocket League")
    ]

    private let background = Color(red: 0.035, green: 0.035, blue: 0.05)
    private let card = Color(red: 0.075, green: 0.075, blue: 0.10)
    private let accent = Color(red: 0.43, green: 0.66, blue: 1)

    private var results: [Player] {
        let players: [Player]
        switch filter {
        case .friends: players = friends
        case .requests: players = requests
        case .discover: players = discoveries
        }

        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return players.filter {
            query.isEmpty ||
            "\($0.name) \($0.handle)".localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("FRIENDS & ACTIVITY")
                        .font(.caption2.bold()).tracking(1.5)
                        .foregroundStyle(.secondary)
                    Text("Your circle").font(.title2.bold())
                }

                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search players or gamertags", text: $search)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                .padding(13)
                .background(card, in: RoundedRectangle(cornerRadius: 14))

                Picker("Social filter", selection: $filter) {
                    Text("Friends \(friends.count)").tag(Filter.friends)
                    Text("Requests \(requests.count)").tag(Filter.requests)
                    Text("Discover").tag(Filter.discover)
                }
                .pickerStyle(.segmented)

                if results.isEmpty {
                    Text(search.isEmpty ? "Nobody to show yet." : "No matching players.")
                        .foregroundStyle(.secondary)
                } else if filter == .friends {
                    section("Playing now", players: results.filter(\.isPlaying))
                    section("Online", players: results.filter { !$0.isPlaying })
                } else {
                    ForEach(results) { player in
                        playerRow(player)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.colorScheme, .dark)
        .alert("Social", isPresented: Binding(
            get: { feedback != nil },
            set: { if !$0 { feedback = nil } }
        )) {
            Button("OK", role: .cancel) { feedback = nil }
        } message: {
            Text(feedback ?? "")
        }
    }

    @ViewBuilder
    private func section(_ title: String, players: [Player]) -> some View {
        if !players.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.headline).padding(.bottom, 4)
                ForEach(players) { player in
                    playerRow(player)
                }
            }
            .padding(.top, 8)
        }
    }

    private func playerRow(_ player: Player) -> some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(accent.opacity(0.15))
                    .overlay { Text(String(player.name.prefix(1))).font(.subheadline.bold()) }
                    .frame(width: 42, height: 42)

                if filter == .friends {
                    Circle().fill(accent).frame(width: 9, height: 9)
                        .overlay { Circle().strokeBorder(card, lineWidth: 1.5) }
                }
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(player.name).font(.subheadline.bold())
                Text("\(player.handle) · \(player.activity)")
                    .font(.caption2).foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)
            actions(for: player)
        }
        .padding(12)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.white.opacity(0.08)) }
    }

    @ViewBuilder
    private func actions(for player: Player) -> some View {
        switch filter {
        case .friends:
            if player.isPlaying {
                Button("Join") {
                    if let onJoin {
                        onJoin(player.handle)
                    } else {
                        feedback = "Selected \(player.name)’s squad."
                    }
                }
                .buttonStyle(.bordered)
                .tint(accent)
            } else {
                Button {
                    if let onMessage {
                        onMessage(player.handle)
                    } else {
                        feedback = "Selected \(player.name) for chat."
                    }
                } label: {
                    Image(systemName: "bubble.left")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .accessibilityLabel("Message \(player.name)")
            }

            Menu {
                Button("Remove friend", role: .destructive) {
                    friends.removeAll { $0.id == player.id }
                }
            } label: {
                Image(systemName: "person.fill.xmark")
                    .foregroundStyle(.pink)
                    .frame(minWidth: 34, minHeight: 44)
            }
            .accessibilityLabel("Manage \(player.name)")

        case .requests:
            Button("Accept") {
                friends.append(Player(name: player.name, handle: player.handle, activity: "Online"))
                requests.removeAll { $0.id == player.id }
            }
            .buttonStyle(.bordered)
            .tint(accent)

        case .discover:
            Button(sentRequests.contains(player.id) ? "Sent" : "Add") {
                sentRequests.insert(player.id)
            }
            .buttonStyle(.bordered)
            .tint(accent)
            .disabled(sentRequests.contains(player.id))
        }
    }
}
