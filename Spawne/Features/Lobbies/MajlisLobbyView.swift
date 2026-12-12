//
//  MajlisLobbyView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted by Aesha Janahi on Dec 3
//

import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct MajlisLobbyView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Member {
        let name: String
        let status: String
    }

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

    private let background = Color(red: 0.035, green: 0.035, blue: 0.05)
    private let card = Color(red: 0.075, green: 0.075, blue: 0.10)
    private let violet = Color(red: 0.69, green: 0.57, blue: 1)
    private let accent = Color(red: 0.43, green: 0.66, blue: 1)

    private var room: MajlisDestination { rooms[selectedRoom] }
    private var members: [String: MajlisMember] {
        snapshots.first { $0.id == room.rawValue }?.members ?? [:]
    }
    private var me: MajlisMember? { uid.flatMap { members[$0] } }
    private var isJoined: Bool { me != nil }
    private var isMuted: Bool { me?.isMuted == true }
    private var handRaised: Bool { me?.handRaised == true }
    private var seatedMembers: [Member] {
        members.keys.sorted().compactMap { id in
            guard let member = members[id] else { return nil }
            var labels: [String] = []
            if member.isMuted { labels.append("Muted") }
            if member.handRaised { labels.append("Hand raised") }
            return Member(name: id == uid ? "You" : member.name,
                          status: labels.isEmpty ? "In room" : labels.joined(separator: " · "))
        }
    }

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
                draft = ""
                stopChat()
                busy = false
                loaded = false
                guard id != nil else {
                    feedback = "Open Social to sign in, then return to Majlis."
                    return
                }
                feedback = nil
                roomListener = service.listenToRooms { result in
                    Task { @MainActor in
                        guard token == session else { return }
                        switch result {
                        case .success(let rooms):
                            snapshots = rooms
                            if let leavingRoomID, let uid,
                               rooms.first(where: { $0.id == leavingRoomID })?.members[uid] == nil {
                                self.leavingRoomID = nil
                            }
                            loaded = true
                            updateChat()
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
        if let authListener { Auth.auth().removeStateDidChangeListener(authListener) }
        authListener = nil
        roomListener?.remove()
        roomListener = nil
        session = UUID()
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
        let next = loaded && isJoined && leavingRoomID != room.rawValue ? room.rawValue : nil
        guard next != chatRoomID else { return }
        stopChat()
        guard let next else { return }
        chatRoomID = next
        let token = chatSession
        chatListener = service.listenToMessages(in: room) { result in
            Task { @MainActor in
                guard chatSession == token, isJoined, room.rawValue == next else { return }
                switch result {
                case .success(let latest): messages = latest
                case .failure(let error):
                    messages = []
                    feedback = error.localizedDescription
                }
            }
        }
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
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                roomCard
                controls.disabled(!loaded || busy)
                if let feedback { Text(feedback).font(.footnote).foregroundStyle(.secondary) }

                Text("Explore rooms").font(.headline).padding(.top, 12)
                ForEach(rooms.indices, id: \.self) { index in
                    roomRow(index)
                }

                roomChat
            }
            .padding(16)
            .frame(maxWidth: 580)
            .frame(maxWidth: .infinity)
        }
        .onAppear { startListening() }
        .onDisappear { stopListening() }
        .scrollDismissesKeyboard(.interactively)
        .background(background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: {
                Image(systemName: "arrow.left")
                    .frame(width: 42, height: 42)
                    .background(card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to Play")

            VStack(alignment: .leading, spacing: 4) {
                Text("COMMUNITY VOICE ROOMS")
                    .font(.caption2.bold()).tracking(1.5).foregroundStyle(.secondary)
                Text("Majlis").font(.title2.bold())
            }
        }
    }

    private var roomCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("LIVE MAJLIS")
                .font(.caption2.bold()).tracking(1)
                .foregroundStyle(violet)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(violet.opacity(0.14), in: Capsule())

            Text(room.name).font(.title.bold())
            Text("\(members.count)/6 seated · \(room.subtitle)").font(.caption).foregroundStyle(.secondary)
            Text("A relaxed space to talk games, culture, and tonight’s matches.")
                .font(.footnote).foregroundStyle(.secondary)

            VStack(spacing: 10) {
                seatRow(0..<3)

                Capsule()
                    .fill(violet.opacity(0.19))
                    .overlay { Capsule().strokeBorder(violet.opacity(0.32)) }
                    .overlay {
                        Text("MAJLIS TABLE")
                            .font(.caption2.bold()).tracking(2).foregroundStyle(violet)
                    }
                    .frame(height: 38)
                    .accessibilityHidden(true)

                seatRow(3..<6)
            }
            .padding(.top, 5)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [violet.opacity(0.18), card],
                           startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 23)
        )
        .overlay { RoundedRectangle(cornerRadius: 23).strokeBorder(violet.opacity(0.20)) }
    }

    private func seatRow(_ indices: Range<Int>) -> some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(indices, id: \.self) { index in
                let member = seatedMembers.indices.contains(index) ? seatedMembers[index] : nil

                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(violet.opacity(member == nil ? 0.08 : 0.23))
                        if let member {
                            Text(String(member.name.prefix(1))).font(.subheadline.bold())
                        } else {
                            Image(systemName: "plus").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 36, height: 36)
                    .overlay(alignment: .bottomTrailing) {
                        if member?.status.contains("Hand raised") == true {
                            Circle().fill(accent).frame(width: 9, height: 9)
                        }
                    }

                    Text(member?.name ?? "Empty seat").font(.caption2.bold())
                    Text(member?.status ?? "Available")
                        .font(.caption2).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            control(isMuted ? "Unmute" : "Mute", icon: isMuted ? "mic.slash" : "mic", color: accent) {
                let destination = room
                let enabled = !isMuted
                perform { try await service.setControl(.isMuted, enabled: enabled, in: destination) }
            }
            .disabled(!isJoined)
            .opacity(isJoined ? 1 : 0.45)

            control(handRaised ? "Lower hand" : "Raise hand", icon: "hand.raised", color: violet) {
                let destination = room
                let enabled = !handRaised
                perform { try await service.setControl(.handRaised, enabled: enabled, in: destination) }
            }
            .disabled(!isJoined)
            .opacity(isJoined ? 1 : 0.45)

            control(isJoined ? "Leave" : "Join",
                    icon: isJoined ? "rectangle.portrait.and.arrow.right" : "person.badge.plus",
                    color: isJoined ? .pink : accent) {
                let destination = room
                if isJoined {
                    perform {
                        let token = session
                        leavingRoomID = destination.rawValue
                        stopChat()
                        do {
                            try await service.leave(destination)
                        } catch {
                            if session == token {
                                leavingRoomID = nil
                                updateChat()
                            }
                            throw error
                        }
                    }
                } else {
                    let name = Auth.auth().currentUser?.displayName ?? ""
                    perform { try await service.join(destination, playerName: name) }
                }
            }
        }
    }

    private func control(
        _ name: String, icon: String, color: Color, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon).font(.headline)
                Text(name).font(.caption2.bold())
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 62)
            .background(card, in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
    }

    private func roomRow(_ index: Int) -> some View {
        Button {
            if selectedRoom != index {
                selectedRoom = index
                draft = ""
                updateChat()
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "mic").foregroundStyle(violet)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rooms[index].name).font(.subheadline.bold())
                    Text(rooms[index].subtitle).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                if snapshots.contains(where: { snapshot in
                    snapshot.id == rooms[index].rawValue && uid.map { snapshot.members[$0] != nil } == true
                }) {
                    Text("JOINED").font(.caption2.bold()).foregroundStyle(violet)
                } else if selectedRoom == index {
                    Text("SELECTED")
                        .font(.caption2.bold()).foregroundStyle(violet)
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(13)
            .background(selectedRoom == index ? violet.opacity(0.13) : card,
                        in: RoundedRectangle(cornerRadius: 15))
        }
        .buttonStyle(.plain)
    }

    private var roomChat: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Room chat").font(.headline)
            Text("Welcome to \(room.name)!")
                .font(.footnote)

            ForEach(messages) { message in
                HStack(alignment: .top, spacing: 6) {
                    Text(message.senderID == uid ? "You" : message.senderName)
                        .font(.footnote.bold()).foregroundStyle(accent)
                    Text(message.text).font(.footnote)
                }
            }

            HStack {
                TextField(isJoined ? "Write a message" : "Join to send a message", text: $draft)
                    .font(.subheadline)
                    .disabled(!isJoined)
                    .submitLabel(.send)
                    .onSubmit(sendMessage)

                Button(action: sendMessage) {
                    Image(systemName: "paperplane.fill")
                }
                .tint(accent)
                .disabled(!isJoined || !loaded || busy || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Send message")
            }
            .padding(10)
            .background(background, in: RoundedRectangle(cornerRadius: 10))
        }
        .padding(14)
        .background(card, in: RoundedRectangle(cornerRadius: 15))
    }

    private func sendMessage() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard loaded, isJoined, !busy, !text.isEmpty else { return }
        let destination = room
        let token = chatSession
        if pendingText != text {
            pendingText = text
            pendingID = UUID().uuidString
        }
        let id = pendingID
        perform {
            try await service.sendMessage(text, id: id, in: destination)
            guard chatSession == token else { return }
            pendingText = nil
            if draft.trimmingCharacters(in: .whitespacesAndNewlines) == text {
                draft = ""
            }
        }
    }
}
