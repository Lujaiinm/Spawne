// Sprint 3 – Majlis hospitality and cultural treasures.
// Replaces only the existing Feature 5 MajlisLobbyView.
import SwiftUI
import Foundation
import FirebaseAuth
import FirebaseFirestore

struct MajlisLobbyView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var treasures = MajlisTreasureService()
    private let service = MajlisService()
    private let rooms = MajlisDestination.allCases
    @State private var selectedRoom = 0
    @State private var snapshots: [MajlisRoom] = []
    @State private var uid: String?
    @State private var authListener: AuthStateDidChangeListenerHandle?
    @State private var roomListener: ListenerRegistration?
    @State private var session = UUID()
    @State private var busy = false
    @State private var loaded = false
    @State private var feedback: String?
    @State private var draft = ""
    @State private var messages: [MajlisChatMessage] = []
    @State private var chatListener: ListenerRegistration?
    @State private var chatRoomID: String?
    @State private var leavingRoomID: String?
    @State private var chatSession = UUID()
    @State private var pendingText: String?
    @State private var pendingID = UUID().uuidString
    @State private var showTreasures = false

    private var room: MajlisDestination { rooms[selectedRoom] }
    private var members: [String: MajlisMember] {
        snapshots.first { $0.id == room.rawValue }?.members ?? [:]
    }
    private var me: MajlisMember? { uid.flatMap { members[$0] } }
    private var isJoined: Bool { me != nil && leavingRoomID != room.rawValue }
    private var isMuted: Bool { me?.isMuted == true }
    private var handRaised: Bool { me?.handRaised == true }
    private var canJoin: Bool { loaded && !busy && !isJoined && leavingRoomID != room.rawValue && members.count < 6 }
    private var canShare: Bool { loaded && isJoined && !busy && treasures.ready }
    private var seatedMembers: [MajlisSeat] {
        members.keys.sorted().compactMap { id in
            guard let member = members[id] else { return nil }
            return MajlisSeat(id: id, name: id == uid ? "You" : member.name,
                              isMuted: member.isMuted, handRaised: member.handRaised, isMe: id == uid)
        }
    }

    // Keep Sprint 2 room/chat listeners and authentication boundaries.
    private func startListening() {
        guard authListener == nil else { return }
        authListener = Auth.auth().addStateDidChangeListener { _, user in
            let id = user?.uid
            Task { @MainActor in
                guard authListener != nil, Auth.auth().currentUser?.uid == id else { return }
                roomListener?.remove()
                session = UUID()
                let token = session
                uid = id
                snapshots = []
                leavingRoomID = nil
                stopChat()
                busy = false
                loaded = false
                treasures.stop()
                guard let id else {
                    feedback = "Open Social to sign in, then return to Majlis."
                    return
                }
                feedback = nil
                treasures.start(for: id)
                roomListener = service.listenToRooms { result in
                    Task { @MainActor in
                        guard token == session, Auth.auth().currentUser?.uid == id else { return }
                        switch result {
                        case .success(let rooms):
                            snapshots = rooms
                            if let leavingRoomID,
                               rooms.first(where: { $0.id == leavingRoomID })?.members[id] == nil {
                                self.leavingRoomID = nil
                            }
                            loaded = true
                            updateChat()
                            syncVisits()
                        case .failure(let error):
                            loaded = false
                            stopChat()
                            feedback = error.localizedDescription
                        }
                    }
                }
            }
        }
    }

    private func stopListening() {
        stopChat()
        treasures.stop()
        if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
        authListener = nil
        roomListener?.remove()
        roomListener = nil
        session = UUID()
        uid = nil
        snapshots = []
        loaded = false
    }

    private func stopChat() {
        chatSession = UUID()
        chatListener?.remove()
        chatListener = nil
        chatRoomID = nil
        messages = []
        pendingText = nil
        draft = ""
    }

    private func updateChat() {
        let next = loaded && isJoined ? room.rawValue : nil
        guard next != chatRoomID else { return }
        stopChat()
        guard let next else { return }
        chatRoomID = next
        let token = chatSession
        chatListener = service.listenToMessages(in: room) { result in
            Task { @MainActor in
                guard chatSession == token, isJoined, room.rawValue == next else { return }
                switch result {
                case .success(let latest):
                    messages = latest
                    syncMessages()
                case .failure(let error):
                    messages = []
                    feedback = error.localizedDescription
                }
            }
        }
    }

    // Reconcile existing evidence if a listener loads later or a previous award write failed.
    private func syncVisits() {
        guard loaded, let uid, Auth.auth().currentUser?.uid == uid else { return }
        for destination in rooms where destination.rawValue != leavingRoomID {
            if snapshots.first(where: { $0.id == destination.rawValue })?.members[uid] != nil {
                treasures.recordVisit(destination)
            }
        }
    }

    private func syncMessages() {
        guard loaded, isJoined, chatRoomID == room.rawValue, let uid,
              Auth.auth().currentUser?.uid == uid else { return }
        let own = messages.filter { $0.senderID == uid }
        if let message = own.first {
            treasures.recordMessage(room: room, id: message.id, text: message.text)
        }
        if let reaction = own.last(where: { $0.text == MajlisTreasure.samboosa.hospitalityText ||
                                           $0.text == MajlisTreasure.dallah.hospitalityText }) {
            treasures.recordMessage(room: room, id: reaction.id, text: reaction.text)
        }
    }

    private func retryTreasures() {
        treasures.issue = nil
        if !treasures.ready, let uid {
            treasures.stop()
            treasures.start(for: uid)
        }
        syncVisits()
        syncMessages()
    }

    private func perform(_ action: @escaping @MainActor () async throws -> Void) {
        guard loaded, !busy, let uid, Auth.auth().currentUser?.uid == uid else { return }
        let token = session
        busy = true
        feedback = nil
        Task { @MainActor in
            defer { if session == token { busy = false } }
            do { try await action() }
            catch { if session == token { feedback = error.localizedDescription } }
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    header.id("majlis-top")
                    tabs
                    if showTreasures {
                        MajlisTreasuresView(store: treasures) { showTreasures = false }
                    } else {
                        roomCard
                        controls.disabled(!loaded || busy)
                        hospitalityBar
                        roomChat
                        Text("Explore rooms").font(.headline).padding(.top, 4)
                        ForEach(rooms.indices, id: \.self) { index in roomRow(index) }
                    }
                    if let feedback {
                        Text(feedback).font(.footnote).foregroundStyle(MajlisPalette.cream)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(MajlisPalette.burgundy, in: RoundedRectangle(cornerRadius: 10))
                    }
                    if let issue = treasures.issue {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("Treasures: \(issue)").font(.footnote)
                            Button("Retry treasure sync", action: retryTreasures)
                                .font(.footnote.bold()).foregroundStyle(MajlisPalette.gold)
                                .frame(minHeight: 44)
                        }
                        .foregroundStyle(MajlisPalette.cream).padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(16)
                .frame(maxWidth: 580)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: showTreasures) { _, _ in proxy.scrollTo("majlis-top", anchor: .top) }
        }
        .overlay {
            if !treasures.newUnlocks.isEmpty {
                MajlisUnlockView(items: treasures.newUnlocks) {
                    treasures.newUnlocks = []
                } onCollect: {
                    treasures.newUnlocks = []
                    showTreasures = true
                }
            }
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
        .onChange(of: treasures.ready) { _, ready in
            if ready { syncVisits(); syncMessages() }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(MajlisPalette.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(MajlisPalette.cream)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "arrow.left")
                    .frame(width: 44, height: 44)
                    .background(MajlisPalette.card, in: Circle())
                    .overlay { Circle().strokeBorder(MajlisPalette.gold.opacity(0.35)) }
            }
            .buttonStyle(.plain).accessibilityLabel("Back to Play")
            VStack(alignment: .leading, spacing: 4) {
                Text("COMMUNITY ROOMS").font(.system(size: 9, weight: .bold)).tracking(1.5)
                    .foregroundStyle(MajlisPalette.gold)
                Text("Majlis").font(.title2.bold())
            }
            Spacer()
            Button { showTreasures = true } label: {
                HStack(spacing: 5) {
                    Image(systemName: "gift.fill")
                    Text("\(treasures.owned.count)/6").monospacedDigit()
                }
                .font(.caption.bold()).foregroundStyle(MajlisPalette.gold)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(MajlisPalette.card, in: Capsule())
            }
            .buttonStyle(.plain).accessibilityLabel("Open Majlis treasures")
        }
    }

    private var tabs: some View {
        HStack(spacing: 6) {
            tab("Majlis", icon: "house.fill", selected: !showTreasures) { showTreasures = false }
            tab("Treasures", icon: "gift", selected: showTreasures) { showTreasures = true }
        }
        .padding(4).background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 14))
    }

    private func tab(_ title: String, icon: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.subheadline.bold())
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(selected ? MajlisPalette.background : MajlisPalette.muted)
                .background(selected ? MajlisPalette.gold : Color.clear, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private var roomCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(isJoined ? "JOINED" : "LIVE MAJLIS", systemImage: "circle.fill")
                    .font(.caption2.bold()).tracking(0.8).foregroundStyle(MajlisPalette.green)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(MajlisPalette.green.opacity(0.12), in: Capsule())
                Spacer()
                Text("\(members.count)/6 seated").font(.caption.bold()).foregroundStyle(MajlisPalette.gold)
            }
            Text(room.name).font(.title2.bold())
            Text(room.subtitle + " · A space to relax with friends")
                .font(.caption).foregroundStyle(MajlisPalette.muted)
            MajlisDecorationView(seats: seatedMembers, equipped: treasures.displayed,
                                 canJoin: canJoin, canShare: canShare,
                                 onJoin: joinRoom, onShare: share)
            Button { showTreasures = true } label: {
                Label("Decorate my Majlis", systemImage: "sparkles")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(MajlisPalette.gold)
                    .background(MajlisPalette.burgundy.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(MajlisPalette.gold.opacity(0.35)) }
            }.buttonStyle(.plain)
            Text("Your decorations are visible to you. Room chat is shared.")
                .font(.caption2).foregroundStyle(MajlisPalette.muted)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(MajlisPalette.gold.opacity(0.32)) }
    }

    private func joinRoom() {
        guard canJoin else { return }
        let destination = room
        let name = Auth.auth().currentUser?.displayName ?? ""
        let token = session
        perform {
            try await service.join(destination, playerName: name)
            if session == token { treasures.recordVisit(destination) }
        }
    }

    private func leaveRoom() {
        let destination = room
        perform {
            let token = session
            leavingRoomID = destination.rawValue
            stopChat()
            do { try await service.leave(destination) }
            catch {
                if session == token { leavingRoomID = nil; updateChat() }
                throw error
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            control(isMuted ? "Unmute" : "Mute", icon: isMuted ? "mic.slash" : "mic", color: MajlisPalette.gold) {
                let destination = room
                let enabled = !isMuted
                perform { try await service.setControl(.isMuted, enabled: enabled, in: destination) }
            }.disabled(!isJoined).opacity(isJoined ? 1 : 0.45)
            control(handRaised ? "Lower hand" : "Raise hand", icon: "hand.raised", color: MajlisPalette.gold) {
                let destination = room
                let enabled = !handRaised
                perform { try await service.setControl(.handRaised, enabled: enabled, in: destination) }
            }.disabled(!isJoined).opacity(isJoined ? 1 : 0.45)
            control(isJoined ? "Leave" : "Join", icon: isJoined ? "rectangle.portrait.and.arrow.right" : "person.badge.plus",
                    color: isJoined ? .pink : MajlisPalette.green) {
                if isJoined { leaveRoom() } else { joinRoom() }
            }.disabled(!isJoined && !canJoin)
        }
    }

    private func control(_ name: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.headline)
                Text(name).font(.caption2.bold())
            }
            .foregroundStyle(color).frame(maxWidth: .infinity, minHeight: 62)
            .background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain)
    }

    private var hospitalityBar: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("Hospitality").font(.headline)
            HStack(spacing: 8) {
                hospitalityButton(.samboosa, title: "Share samboosa")
                hospitalityButton(.dallah, title: "Serve gahwa")
            }
            Text(isJoined ? "Unlock these treasures to share them with the room." : "Join a room to share hospitality.")
                .font(.caption2).foregroundStyle(MajlisPalette.muted)
        }
        .padding(12).background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 15))
    }

    private func hospitalityButton(_ item: MajlisTreasure, title: String) -> some View {
        let owned = treasures.owned.contains(item)
        return Button { share(item) } label: {
            HStack(spacing: 4) {
                MajlisItemArt(item: item).frame(width: 27, height: 30)
                Text(title).font(.caption.bold()).lineLimit(1).minimumScaleFactor(0.75)
                if !owned { Image(systemName: "lock.fill").font(.system(size: 9)) }
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(MajlisPalette.gold)
            .background(MajlisPalette.background, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain).disabled(!canShare || !owned).opacity(canShare && owned ? 1 : 0.45)
    }

    private func share(_ item: MajlisTreasure) {
        guard canShare, treasures.owned.contains(item), let text = item.hospitalityText else { return }
        let destination = room
        let id = UUID().uuidString
        let token = session
        perform {
            try await service.sendMessage(text, id: id, in: destination)
            if session == token { treasures.recordMessage(room: destination, id: id, text: text) }
        }
    }

    private func roomRow(_ index: Int) -> some View {
        Button {
            if selectedRoom != index { selectedRoom = index; draft = ""; updateChat() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "house.fill").foregroundStyle(MajlisPalette.gold)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rooms[index].name).font(.subheadline.bold())
                    Text(rooms[index].subtitle).font(.caption2).foregroundStyle(MajlisPalette.muted)
                }
                Spacer()
                if snapshots.contains(where: { snapshot in
                    snapshot.id == rooms[index].rawValue && uid.map { snapshot.members[$0] != nil } == true
                }) {
                    Text("JOINED").font(.caption2.bold()).foregroundStyle(MajlisPalette.green)
                } else if selectedRoom == index {
                    Text("SELECTED").font(.caption2.bold()).foregroundStyle(MajlisPalette.gold)
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(MajlisPalette.muted)
                }
            }
            .padding(13)
            .background(selectedRoom == index ? MajlisPalette.burgundy.opacity(0.65) : MajlisPalette.card,
                        in: RoundedRectangle(cornerRadius: 15))
        }.buttonStyle(.plain).disabled(busy)
    }

    private var roomChat: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Room chat").font(.headline)
            Text("Welcome to \(room.name)!").font(.footnote).foregroundStyle(MajlisPalette.muted)
            ForEach(messages) { message in
                HStack(alignment: .top, spacing: 6) {
                    Text(message.senderID == uid ? "You" : message.senderName)
                        .font(.footnote.bold()).foregroundStyle(MajlisPalette.gold)
                    Text(message.text).font(.footnote)
                }
            }
            HStack {
                TextField(isJoined ? "Write a message" : "Join to send a message", text: $draft)
                    .font(.subheadline).disabled(!isJoined).submitLabel(.send).onSubmit(sendMessage)
                Button(action: sendMessage) { Image(systemName: "paperplane.fill") }
                    .tint(MajlisPalette.gold)
                    .disabled(!isJoined || !loaded || busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Send message")
            }
            .padding(10).background(MajlisPalette.background, in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(14).background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 15))
    }

    private func sendMessage() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard loaded, isJoined, !busy, !text.isEmpty else { return }
        let destination = room
        let token = chatSession
        let authToken = session
        if pendingText != text { pendingText = text; pendingID = UUID().uuidString }
        let id = pendingID
        perform {
            try await service.sendMessage(text, id: id, in: destination)
            if session == authToken { treasures.recordMessage(room: destination, id: id, text: text) }
            guard chatSession == token else { return }
            pendingText = nil
            if draft.trimmingCharacters(in: .whitespacesAndNewlines) == text { draft = "" }
        }
    }
}
