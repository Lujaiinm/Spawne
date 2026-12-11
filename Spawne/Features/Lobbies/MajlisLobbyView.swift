//
//  MajlisLobbyView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted by Aesha Janahi on Dec 3
//

import SwiftUI

struct MajlisLobbyView: View {
    @Environment(\.dismiss) private var dismiss

    private struct Member {
        let name: String
        let status: String
    }

    private struct Room {
        let name: String
        let subtitle: String
        let members: [Member]
    }

    private struct Message: Identifiable {
        let id = UUID()
        let author: String
        let text: String
    }

    private let rooms = [
        Room(name: "Gaming Majlis", subtitle: "8 speaking · Arabic + English", members: [
            Member(name: "Zayed", status: "Speaking"),
            Member(name: "Maya", status: "Listening"),
            Member(name: "Omar", status: "Muted"),
            Member(name: "Sara", status: "Listening")
        ]),
        Room(name: "Late Night Queue", subtitle: "5 speaking · Chill games", members: [
            Member(name: "Lina", status: "Speaking"),
            Member(name: "Omar", status: "Listening"),
            Member(name: "Hamad", status: "Muted")
        ]),
        Room(name: "Bahrain Players", subtitle: "12 speaking · Local community", members: [
            Member(name: "Sara", status: "Speaking"),
            Member(name: "Lina", status: "Listening"),
            Member(name: "Maya", status: "Listening")
        ])
    ]

    @State private var selectedRoom = 0
    @State private var isJoined = true
    @State private var isMuted = false
    @State private var handRaised = false
    @State private var draft = ""
    @State private var sentMessages: [Int: [Message]] = [:]

    private let background = Color(red: 0.035, green: 0.035, blue: 0.05)
    private let card = Color(red: 0.075, green: 0.075, blue: 0.10)
    private let violet = Color(red: 0.69, green: 0.57, blue: 1)
    private let accent = Color(red: 0.43, green: 0.66, blue: 1)

    private var room: Room { rooms[selectedRoom] }

    private var seatedMembers: [Member] {
        var members = room.members
        if isJoined {
            let status = isMuted ? "Muted" : (handRaised ? "Hand raised" : "Listening")
            members.append(Member(name: "You", status: status))
        }
        return members
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                roomCard
                controls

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
            Text(room.subtitle).font(.caption).foregroundStyle(.secondary)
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
                        if member?.status == "Speaking" {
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
                isMuted.toggle()
            }
            .disabled(!isJoined)
            .opacity(isJoined ? 1 : 0.45)

            control(handRaised ? "Lower hand" : "Raise hand", icon: "hand.raised", color: violet) {
                handRaised.toggle()
            }
            .disabled(!isJoined)
            .opacity(isJoined ? 1 : 0.45)

            control(isJoined ? "Leave" : "Join",
                    icon: isJoined ? "rectangle.portrait.and.arrow.right" : "person.badge.plus",
                    color: isJoined ? .pink : accent) {
                isJoined.toggle()
                isMuted = false
                handRaised = false
                draft = ""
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
                isJoined = true
                isMuted = false
                handRaised = false
                draft = ""
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "mic").foregroundStyle(violet)
                VStack(alignment: .leading, spacing: 4) {
                    Text(rooms[index].name).font(.subheadline.bold())
                    Text(rooms[index].subtitle).font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()
                if selectedRoom == index {
                    Text(isJoined ? "JOINED" : "SELECTED")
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
            Text("\(room.members.first?.name ?? "Host"): Welcome to \(room.name)!")
                .font(.footnote)

            ForEach(sentMessages[selectedRoom, default: []]) { message in
                HStack(alignment: .top, spacing: 6) {
                    Text(message.author).font(.footnote.bold()).foregroundStyle(accent)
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
                .disabled(!isJoined || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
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
        guard isJoined, !text.isEmpty else { return }

        sentMessages[selectedRoom, default: []].append(Message(author: "You", text: text))
        draft = ""
    }
}
