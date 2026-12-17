import SwiftUI

struct MajlisTreasuresView: View {
    @ObservedObject var store: MajlisTreasureService
    let onReturn: () -> Void
    @State private var selection: MajlisTreasure?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("MAJLIS HOSPITALITY").font(.caption2.bold()).tracking(1.7)
                        .foregroundStyle(MajlisPalette.gold)
                    Text("Your treasures").font(.title2.bold()).foregroundStyle(MajlisPalette.cream)
                    Text("Join, chat and share to unlock a little piece of Bahrain.")
                        .font(.footnote).foregroundStyle(MajlisPalette.muted)
                }
                Spacer(minLength: 6)
                Text("\(store.owned.count)/6")
                    .font(.headline.monospacedDigit()).foregroundStyle(MajlisPalette.gold)
                    .padding(9).background(MajlisPalette.background, in: Capsule())
            }
            ProgressView(value: Double(store.owned.count), total: 6)
                .tint(MajlisPalette.gold)
                .accessibilityLabel("Collection progress")
            if !store.ready {
                HStack(spacing: 8) {
                    ProgressView().tint(MajlisPalette.gold)
                    Text("Waiting for your saved treasures…").font(.footnote)
                }
                .foregroundStyle(MajlisPalette.muted)
            }
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(MajlisTreasure.allCases) { item in
                    tile(item)
                }
            }
            Text("Decorations are personal and appear in your own Majlis view. Sharing food sends a message to everyone in the room.")
                .font(.caption).foregroundStyle(MajlisPalette.muted)
            Button(action: onReturn) {
                Label("Back to Majlis", systemImage: "arrow.left")
                    .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(MajlisPalette.background)
                    .background(MajlisPalette.gold, in: RoundedRectangle(cornerRadius: 13))
            }
            .buttonStyle(.plain)
        }
        .padding(15)
        .background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(MajlisPalette.gold.opacity(0.25)) }
        .sheet(item: $selection) { item in
            detail(item)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func tile(_ item: MajlisTreasure) -> some View {
        let owned = store.owned.contains(item)
        let equipped = store.displayed.contains(item)
        return Button { selection = item } label: {
            VStack(alignment: .leading, spacing: 7) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 13)
                        .fill(LinearGradient(colors: [MajlisPalette.burgundy.opacity(0.65), MajlisPalette.background],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                    MajlisItemArt(item: item)
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .grayscale(owned ? 0 : 0.9).opacity(owned ? 1 : 0.38)
                    if equipped || !owned {
                        Image(systemName: equipped ? "checkmark.circle.fill" : "lock.fill")
                            .font(.caption.bold()).padding(7)
                            .foregroundStyle(equipped ? MajlisPalette.green : MajlisPalette.gold)
                    }
                }
                .frame(height: 102)
                Text(item.title).font(.subheadline.bold()).foregroundStyle(MajlisPalette.cream)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(item.rarity.uppercased()).font(.system(size: 9, weight: .bold)).tracking(0.9)
                    .foregroundStyle(item.color)
                Text(equipped ? "Equipped" : owned ? "Unlocked" : "Locked")
                    .font(.caption).foregroundStyle(equipped ? MajlisPalette.green : MajlisPalette.muted)
            }
            .padding(9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MajlisPalette.background, in: RoundedRectangle(cornerRadius: 15))
            .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(item.color.opacity(equipped ? 0.9 : 0.3)) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(item.requirement)
    }

    private func detail(_ item: MajlisTreasure) -> some View {
        let owned = store.owned.contains(item)
        let equipped = store.displayed.contains(item)
        return ScrollView {
            VStack(spacing: 13) {
                HStack {
                    Text(item.rarity.uppercased()).font(.caption.bold()).tracking(2).foregroundStyle(item.color)
                    Spacer()
                    Button { selection = nil } label: {
                        Image(systemName: "xmark.circle.fill").font(.title2).foregroundStyle(MajlisPalette.muted)
                    }.accessibilityLabel("Close treasure")
                }
                MajlisItemArt(item: item).frame(width: 120, height: 110)
                    .grayscale(owned ? 0 : 0.8).opacity(owned ? 1 : 0.45)
                Text(item.title).font(.title2.bold()).foregroundStyle(MajlisPalette.cream)
                Text(item.requirement).font(.subheadline).foregroundStyle(MajlisPalette.muted)
                    .multilineTextAlignment(.center)
                if owned {
                    Button {
                        store.toggle(item)
                    } label: {
                        Label(store.saving ? "Saving…" : equipped ? "Remove from Majlis" : "Place in Majlis",
                              systemImage: equipped ? "minus.circle" : "sparkles")
                            .font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(MajlisPalette.background)
                            .background(MajlisPalette.gold, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.ready || store.saving)
                } else {
                    Label("Complete the activity to unlock", systemImage: "lock.fill")
                        .font(.footnote.bold()).foregroundStyle(MajlisPalette.gold)
                }
                if let issue = store.issue {
                    Text(issue).font(.caption).foregroundStyle(MajlisPalette.muted)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(MajlisPalette.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}
