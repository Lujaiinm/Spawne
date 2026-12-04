//
//  MajlisLobbyView.swift
//  Spawne
//
//  Created by Lujain Saleh on 29/11/2026.
// Editted by Aesha Janahi on Dec 3

import SwiftUI

struct MajlisLobbyView: View {

    @State private var joined = false
    @State private var muted = false
    @State private var message = ""
    @State private var messages = [
        "Zayed: Anyone down to play?",
        "Maya: I'm ready!"
    ]

    private let background = Color(red: 0.06, green: 0.06, blue: 0.09)
    private let card = Color(red: 0.09, green: 0.11, blue: 0.15)
    private let purple = Color(red: 0.42, green: 0.17, blue: 0.85)
    private let turquoise = Color(red: 0, green: 0.90, blue: 0.82)

    var body: some View {
        ZStack {
            background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {

                    Text("The Majlis")
                        .font(.largeTitle.bold())

                    Text("Your virtual gaming hangout.")
                        .font(.subheadline)
                        .foregroundStyle(.gray)

                    roomInformation

                    tableCard

                    roomControls

                    membersCard

                    chatCard
                }
                .padding(16)
            }
        }
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var roomInformation: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle()
                    .fill(turquoise)
                    .frame(width: 8, height: 8)

                Text("LIVE ROOM")
                    .font(.caption.bold())
                    .foregroundStyle(turquoise)

                Spacer()

                Text(joined ? "4/6 Members" : "3/6 Members")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            Text("Late Night Majlis")
                .font(.title2.bold())

            Text("Hosted by Zayed")
                .font(.subheadline)
                .foregroundStyle(.gray)
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var tableCard: some View {
        VStack(spacing: 16) {

            HStack {
                Text("Virtual Table")
                    .font(.headline)

                Spacer()

                Text("6 Seats")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            GeometryReader { geometry in

                let centerX = geometry.size.width / 2
                let centerY = geometry.size.height / 2
                let radiusX = geometry.size.width * 0.33
                let radiusY = geometry.size.height * 0.35

                ZStack {

                    Ellipse()
                        .fill(purple.opacity(0.14))
                        .overlay {
                            Ellipse()
                                .stroke(
                                    purple.opacity(0.65),
                                    lineWidth: 2
                                )
                        }
                        .frame(
                            width: geometry.size.width * 0.55,
                            height: 125
                        )
                        .position(x: centerX, y: centerY)

                    VStack(spacing: 8) {
                        Image(systemName: "gamecontroller.fill")
                            .font(.largeTitle)
                            .foregroundStyle(purple)

                        Text("MAJLIS")
                            .font(.caption.bold())
                            .tracking(3)
                    }
                    .position(x: centerX, y: centerY)

                    ForEach(0..<6, id: \.self) { index in

                        let angle = Double(index) *
                            .pi / 3 - .pi / 2

                        seat(at: index)
                            .position(
                                x: centerX + radiusX * CGFloat(cos(angle)),
                                y: centerY + radiusY * CGFloat(sin(angle))
                            )
                    }
                }
            }
            .frame(height: 270)
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    private func seat(at index: Int) -> some View {

        let names = ["Zayed", "Maya", "Sara"]

        let occupied = index < 3 ||
            (index == 3 && joined)

        let name = index < 3 ? names[index] :
            (index == 3 && joined ? "You" : "Empty")

        return VStack(spacing: 5) {

            ZStack(alignment: .bottomTrailing) {
                Circle()
                    .fill(
                        occupied ? purple :
                            Color.white.opacity(0.06)
                    )
                    .frame(width: 48, height: 48)
                    .overlay {
                        if occupied {
                            Text(String(name.prefix(1)))
                                .font(.title3.bold())
                        } else {
                            Image(systemName: "plus")
                                .foregroundStyle(.gray)
                        }
                    }
                    .overlay {
                        Circle()
                            .stroke(
                                occupied ? turquoise :
                                    Color.gray.opacity(0.35),
                                style: StrokeStyle(
                                    lineWidth: 1.5,
                                    dash: occupied ? [] : [4]
                                )
                            )
                    }

                if occupied {
                    Circle()
                        .fill(turquoise)
                        .frame(width: 11, height: 11)
                }
            }

            Text(name)
                .font(.caption2)
                .foregroundStyle(
                    occupied ? Color.white : Color.gray
                )
        }
    }

    private var roomControls: some View {
        HStack(spacing: 12) {

            Button {
                muted.toggle()
            } label: {
                Image(systemName: muted ? "mic.slash.fill" : "mic.fill")
                    .font(.title3)
                    .foregroundStyle(muted ? .red : turquoise)
                    .frame(width: 52, height: 52)
                    .background(card)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            .disabled(!joined)
            .opacity(joined ? 1 : 0.5)

            Button {
                joined.toggle()

                if !joined {
                    muted = false
                }
            } label: {
                HStack {
                    Image(systemName: joined ?
                          "rectangle.portrait.and.arrow.right" :
                          "person.badge.plus")

                    Text(joined ? "Leave Room" : "Join Majlis")
                        .fontWeight(.semibold)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(joined ? Color.red.opacity(0.8) : purple)
                .clipShape(RoundedRectangle(cornerRadius: 14))
            }
        }
    }

    private var membersCard: some View {
        VStack(alignment: .leading, spacing: 16) {

            Text("Room Members")
                .font(.headline)

            memberRow("Zayed", role: "Host")
            Divider()

            memberRow("Maya", role: "Member")
            Divider()

            memberRow("Sara", role: "Member")

            if joined {
                Divider()
                memberRow("You", role: "Member")
            }
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func memberRow(_ name: String,
                           role: String) -> some View {

        HStack(spacing: 12) {

            Circle()
                .fill(purple)
                .frame(width: 38, height: 38)
                .overlay {
                    Text(String(name.prefix(1)))
                        .font(.headline)
                }

            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                    .font(.subheadline.bold())

                Text(role)
                    .font(.caption)
                    .foregroundStyle(.gray)
            }

            Spacer()

            Image(systemName:
                    name == "You" && muted ?
                  "mic.slash.fill" : "mic.fill")
                .foregroundStyle(
                    name == "You" && muted ?
                    Color.red : turquoise
                )
        }
    }

    private var chatCard: some View {
        VStack(alignment: .leading, spacing: 14) {

            Text("Room Chat")
                .font(.headline)

            ForEach(messages.indices, id: \.self) { index in
                Text(messages[index])
                    .font(.subheadline)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(background)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            HStack {
                TextField(
                    joined ? "Type a message..." : "Join to chat",
                    text: $message
                )
                .disabled(!joined)

                Button {
                    let trimmed = message.trimmingCharacters(
                        in: .whitespacesAndNewlines
                    )

                    if !trimmed.isEmpty {
                        messages.append("You: \(trimmed)")
                        message = ""
                    }
                } label: {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(turquoise)
                }
                .disabled(!joined || message.isEmpty)
            }
            .padding(14)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(16)
        .background(card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

#Preview {
    MajlisLobbyView()
}
