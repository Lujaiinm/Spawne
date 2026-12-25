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
    @State private var loadFailed = false

    private var visiblePlayers: [ChatMember] {
        players.filter { $0.matches(query) }
    }

    var body: some View {
        NavigationStack {
            List {
                if mode.isGroup {
                    Section {
                        TextField("Group name", text: $name)
                            .textInputAutocapitalization(.words)
                            .onChange(of: name) { _, text in
                                if text.count > 80 { name = String(text.prefix(80)) }
                            }
                    } header: {
                        Text("Group details")
                    }
                }
                Section {
                    if isLoading {
                        ProgressView("Loading players")
                    } else if visiblePlayers.isEmpty && !loadFailed {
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
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected.contains(player.id) ? .isSelected : [])
                    }
                } header: {
                    Text(mode.isGroup ? "Choose 2–7 players · \(selected.count) selected" : "Choose a player")
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                    if loadFailed {
                        Button("Retry loading players") { Task { await load() } }
                    }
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
            .scrollContentBackground(.hidden)
            .background { PTBackground() }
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
        loadFailed = false
        defer { isLoading = false }
        error = nil
        do {
            let uid = try await AuthService.shared.signInIfNeeded()
            players = try await ChatService.shared.listPlayers(excluding: uid)
        } catch {
            loadFailed = true
            self.error = error.friendlyDescription(action: "load players")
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
