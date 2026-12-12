import SwiftUI

enum ChatComposerMode: Identifiable {
    case direct(handle: String)
    case group

    var id: String { isGroup ? "group" : "direct" }

    var isGroup: Bool {
        if case .group = self { return true }
        return false
    }

    var title: String { isGroup ? "Create group" : "New message" }
}

struct ChatComposerView: View {
    let mode: ChatComposerMode
    let onStart: (ChatThread) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var name = ""
    @State private var players: [ChatMember] = []
    @State private var selected: Set<String> = []
    @State private var isLoading = true
    @State private var isWorking = false
    @State private var sharedCard = false
    @State private var error: String?

    private var visiblePlayers: [ChatMember] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return players.filter {
            term.isEmpty || "\($0.name) \($0.handle)".localizedCaseInsensitiveContains(term)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if mode.isGroup {
                    TextField("Group name", text: $name)
                }
                Section {
                    if isLoading {
                        ProgressView("Loading players")
                    } else if visiblePlayers.isEmpty {
                        Text(players.isEmpty
                             ? "No other player cards are available yet."
                             : "No players match this search.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(visiblePlayers) { player in
                        Button {
                            if mode.isGroup {
                                if selected.contains(player.id) {
                                    selected.remove(player.id)
                                } else if selected.count < 7 {
                                    selected.insert(player.id)
                                }
                            } else {
                                Task { await start(with: [player]) }
                            }
                        } label: {
                            HStack {
                                ChatAvatar(name: player.name, accent: player.accent, presence: nil, size: 38)
                                VStack(alignment: .leading) {
                                    Text(player.name)
                                    if !player.handle.isEmpty {
                                        Text(player.handle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                if mode.isGroup {
                                    Image(systemName: selected.contains(player.id) ? "checkmark.circle.fill" : "circle")
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text(mode.isGroup ? "Choose 2–7 players" : "Choose a player")
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                    Button("Reload players") { Task { await load() } }
                }
                Section {
                    Button(sharedCard ? "Player card shared" : "Share my player card") {
                        Task { await shareCard() }
                    }
                    .disabled(sharedCard)
                } footer: {
                    Text("Sharing your display name and gamertag lets other signed-in players find you here.")
                }
            }
            .searchable(text: $query, prompt: "Search names or gamertags")
            .disabled(isWorking)
            .navigationTitle(mode.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isWorking)
                }
                if mode.isGroup {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(isWorking ? "Creating…" : "Create") {
                            Task { await start(with: players.filter { selected.contains($0.id) }) }
                        }
                        .disabled(isWorking || selected.count < 2 || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
            .interactiveDismissDisabled(isWorking)
            .task {
                if case let .direct(handle) = mode { query = handle }
                await load()
            }
        }
    }

    private func load() async {
        isLoading = true
        defer { isLoading = false }
        error = nil
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            players = try await ChatService.shared.listPlayers(excluding: uid)
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func start(with players: [ChatMember]) async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        error = nil
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            let chat = try await ChatService.shared.startChat(
                userId: uid,
                players: players,
                groupName: mode.isGroup ? name.trimmingCharacters(in: .whitespacesAndNewlines) : nil
            )
            onStart(chat)
        } catch {
            self.error = "Unable to start chat: \(error.localizedDescription)"
        }
    }

    private func shareCard() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        error = nil
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            try await ChatService.shared.sharePlayerCard(userId: uid)
            sharedCard = true
        } catch {
            self.error = error.localizedDescription
        }
    }
}
