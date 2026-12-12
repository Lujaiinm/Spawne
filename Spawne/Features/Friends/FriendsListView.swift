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

    private typealias Player = FriendPlayer
    @StateObject private var social = FriendsService()
    @State private var search = ""
    @State private var filter = Filter.friends
    @State private var feedback: String?
    @State private var sharingCard = false

    private var friends: [Player] {
        social.players.filter { social.connections[$0.id] == .friend }
    }

    private var requests: [Player] {
        social.players.filter { social.connections[$0.id] == .incoming }
    }

    private var discoveries: [Player] {
        social.players.filter {
            social.connections[$0.id] == nil || social.connections[$0.id] == .outgoing
        }
    }

    private var sentRequests: Set<String> {
        Set(social.connections.filter { $0.value == .outgoing }.keys)
    }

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

                if filter == .discover && !social.hasSharedCard {
                    Button("Share my player card") {
                        sharingCard = true
                        Task {
                            defer { sharingCard = false }
                            do {
                                try await social.sharePlayerCard()
                                feedback = "Other signed-in players can now find your name and gamertag."
                            } catch {
                                feedback = error.localizedDescription
                            }
                        }
                    }
                    .disabled(sharingCard)
                    Text("Share your name and gamertag before sending friend requests.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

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
        .onAppear { social.start() }
        .onDisappear { social.stop() }
        .onChange(of: social.errorMessage) { message in
            if let message {
                feedback = message
                social.errorMessage = nil
            }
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
                    Task { await social.change(.remove, for: player) }
                }
            } label: {
                Image(systemName: "person.fill.xmark")
                    .foregroundStyle(.pink)
                    .frame(minWidth: 34, minHeight: 44)
            }
            .accessibilityLabel("Manage \(player.name)")

        case .requests:
            Button("Accept") {
                Task { await social.change(.accept, for: player) }
            }
            .buttonStyle(.bordered)
            .tint(accent)

        case .discover:
            Button(sentRequests.contains(player.id) ? "Sent" : "Add") {
                Task { await social.change(.send, for: player) }
            }
            .buttonStyle(.bordered)
            .tint(accent)
            .disabled(!social.hasSharedCard || sentRequests.contains(player.id))
        }
    }
}
