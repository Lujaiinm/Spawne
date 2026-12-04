//
//  FriendsListView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted by Aesha Janahi on Dec 3

import SwiftUI

struct FriendsListView: View {

    @State private var search = ""
    @State private var selectedFilter = "All"

    private let background = Color(red: 0.06, green: 0.06, blue: 0.09)
    private let card = Color(red: 0.09, green: 0.11, blue: 0.15)
    private let purple = Color(red: 0.42, green: 0.17, blue: 0.85)
    private let turquoise = Color(red: 0, green: 0.90, blue: 0.82)

    struct Friend: Identifiable {
        let id = UUID()
        let name: String
        let username: String
        let status: String
        let game: String
    }

    @State private var friends = [
        Friend(name: "Zayed", username: "@zayed",
               status: "Online", game: "Available"),
        Friend(name: "Maya", username: "@maya",
               status: "In-Game", game: "Valorant"),
        Friend(name: "Sara", username: "@sara",
               status: "Online", game: "Available"),
        Friend(name: "Omar", username: "@omar",
               status: "Away", game: "Away"),
        Friend(name: "Noor", username: "@noor",
               status: "Offline", game: "Offline")
    ]

    var filteredFriends: [Friend] {
        friends.filter { friend in
            let matchesSearch = search.isEmpty ||
                friend.name.localizedCaseInsensitiveContains(search) ||
                friend.username.localizedCaseInsensitiveContains(search)

            let matchesFilter = selectedFilter == "All" ||
                friend.status == selectedFilter

            return matchesSearch && matchesFilter
        }
    }

    var body: some View {
        ZStack {
            background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {

                    Text("Your Circle")
                        .font(.largeTitle.bold())

                    Text("Connect with your gaming friends.")
                        .font(.subheadline)
                        .foregroundStyle(.gray)

                    searchBar

                    filterBar

                    HStack {
                        Text("Friends")
                            .font(.headline)

                        Spacer()

                        Text("\(friends.count) Friends")
                            .font(.caption)
                            .foregroundStyle(.gray)
                    }

                    if filteredFriends.isEmpty {
                        Text("No friends found")
                            .foregroundStyle(.gray)
                            .frame(maxWidth: .infinity)
                            .padding(30)
                    }

                    ForEach(filteredFriends) { friend in
                        friendRow(friend)
                    }
                }
                .padding(16)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var searchBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.gray)

            TextField("Search friends", text: $search)
                .autocorrectionDisabled()

            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.gray)
                }
            }
        }
        .padding(15)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(
                    ["All", "Online", "In-Game", "Away", "Offline"],
                    id: \.self
                ) { filter in
                    Button {
                        selectedFilter = filter
                    } label: {
                        Text(filter)
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(
                                selectedFilter == filter ? purple : card
                            )
                            .clipShape(Capsule())
                            .foregroundStyle(.white)
                    }
                }
            }
        }
    }

    private func friendRow(_ friend: Friend) -> some View {
        HStack(spacing: 14) {

            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(purple.opacity(0.85))
                    .frame(width: 52, height: 52)
                    .overlay {
                        Text(String(friend.name.prefix(1)))
                            .font(.title2.bold())
                    }

                Circle()
                    .fill(statusColor(friend.status))
                    .frame(width: 13, height: 13)
                    .overlay {
                        Circle().stroke(card, lineWidth: 2)
                    }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(friend.name)
                    .font(.headline)

                Text(friend.username)
                    .font(.caption)
                    .foregroundStyle(.gray)

                Text(friend.game)
                    .font(.caption)
                    .foregroundStyle(statusColor(friend.status))
            }

            Spacer()

            Menu {
                Button(role: .destructive) {
                    friends.removeAll { $0.id == friend.id }
                } label: {
                    Label("Remove Friend", systemImage: "person.badge.minus")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title3)
                    .foregroundStyle(.gray)
                    .padding(10)
            }
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func statusColor(_ status: String) -> Color {
        switch status {
        case "Online":
            return turquoise
        case "In-Game":
            return purple
        case "Away":
            return .orange
        default:
            return .gray
        }
    }
}

#Preview {
    FriendsListView()
}
