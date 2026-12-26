//
//  AddGameSheet.swift
//  Spawne
//
//  Created by Guest User on 26/12/2026.
//

import SwiftUI

struct AddGameSheet: View {

    let game: RAWGGame
    let onAdded: () -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var collection = "library"
    @State private var playStatus = "Not started"
    @State private var isSaving = false
    @State private var errorMessage = ""

    private let playStatuses = [
        "Not started",
        "Currently playing",
        "Completed",
        "On hold",
        "Dropped"
    ]

    var body: some View {

        ScrollView {
            VStack(alignment: .leading, spacing: 20) {

                HStack(spacing: 14) {

                    AsyncImage(
                        url: URL(string: game.background_image ?? "")
                    ) { phase in
                        if let image = phase.image {
                            image
                                .resizable()
                                .scaledToFill()
                        } else {
                            Image(systemName: "gamecontroller.fill")
                                .font(.title)
                                .foregroundColor(.gray)
                        }
                    }
                    .frame(width: 90, height: 75)
                    .background(PT.card)
                    .clipped()
                    .cornerRadius(12)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(game.name)
                            .font(.headline)

                        Text("Choose where to add this game")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }

                    Spacer()
                }

                Divider()

                collectionOption(
                    title: "My Game Library",
                    subtitle: "I own or play this game.",
                    icon: "gamecontroller.fill",
                    value: "library"
                )

                collectionOption(
                    title: "My Wishlist",
                    subtitle: "I'm interested in getting this game.",
                    icon: "bookmark.fill",
                    value: "wishlist"
                )

                if collection == "library" {

                    VStack(alignment: .leading, spacing: 10) {

                        Text("Play status")
                            .font(.subheadline)
                            .fontWeight(.semibold)

                        Menu {
                            ForEach(playStatuses, id: \.self) { status in
                                Button {
                                    playStatus = status
                                } label: {
                                    if playStatus == status {
                                        Label(status, systemImage: "checkmark")
                                    } else {
                                        Text(status)
                                    }
                                }
                            }
                        } label: {
                            HStack {
                                Text(playStatus)
                                Spacer()
                                Image(systemName: "chevron.down")
                            }
                            .padding()
                            .background(PT.card)
                            .cornerRadius(12)
                        }
                    }

                } else {

                    Label(
                        "Wishlist visibility can be managed in your privacy settings.",
                        systemImage: "lock.shield"
                    )
                    .font(.caption)
                    .foregroundColor(.gray)
                }

                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(.red)
                }

                Button {
                    Task {
                        await saveGame()
                    }
                } label: {

                    HStack {
                        if isSaving {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "plus")
                        }

                        Text(
                            collection == "library"
                            ? "Add to Library"
                            : "Add to Wishlist"
                        )
                        .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(PT.accent)
                    .cornerRadius(14)
                }
                .disabled(isSaving)

                Button("Cancel") {
                    dismiss()
                }
                .frame(maxWidth: .infinity)
                .foregroundColor(.gray)
                .disabled(isSaving)
            }
            .padding(24)
        }
        .foregroundColor(.white)
        .background(PT.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(isSaving)
    }

    private func collectionOption(
        title: String,
        subtitle: String,
        icon: String,
        value: String
    ) -> some View {

        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                collection = value
            }
        } label: {

            HStack(spacing: 14) {

                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(PT.highlight)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 5) {

                    Text(title)
                        .font(.subheadline)
                        .fontWeight(.semibold)

                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                Spacer()

                Image(
                    systemName: collection == value
                    ? "checkmark.circle.fill"
                    : "circle"
                )
                .foregroundColor(
                    collection == value
                    ? PT.highlight
                    : .gray
                )
                .font(.title2)
            }
            .padding()
            .background(PT.card)
            .cornerRadius(14)
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(
                        collection == value
                        ? PT.highlight
                        : Color.clear,
                        lineWidth: 1.5
                    )
            }
        }
        .buttonStyle(.plain)
        .disabled(isSaving)
    }

    @MainActor
    private func saveGame() async {

        guard !isSaving else { return }

        isSaving = true
        errorMessage = ""

        defer {
            isSaving = false
        }

        do {
            try await GameLibraryService.shared.addGame(
                game,
                collection: collection,
                playStatus: playStatus
            )

            onAdded()
            dismiss()

        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
