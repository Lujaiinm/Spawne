import SwiftUI

struct MajlisUnlockView: View {
    let items: [MajlisTreasure]
    let onContinue: () -> Void
    let onCollect: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.75).ignoresSafeArea()
            VStack(spacing: 13) {
                Text("✦ NEW TREASURE ✦")
                    .font(.caption.bold()).tracking(2).foregroundStyle(MajlisPalette.gold)
                if let first = items.first {
                    MajlisItemArt(item: first).frame(width: 120, height: 120)
                        .scaleEffect(shown || reduceMotion ? 1 : 0.65)
                        .shadow(color: MajlisPalette.gold.opacity(0.45), radius: 20)
                    Text(first.title).font(.title2.bold()).foregroundStyle(MajlisPalette.cream)
                    Text(first.rarity).font(.caption.bold()).foregroundStyle(first.color)
                    if items.count > 1 {
                        Text("Also unlocked: \(items.dropFirst().map(\.title).joined(separator: ", "))")
                            .font(.caption).foregroundStyle(MajlisPalette.muted).multilineTextAlignment(.center)
                    }
                }
                Text("Added to your Majlis treasures!")
                    .font(.subheadline).foregroundStyle(MajlisPalette.muted)
                    .multilineTextAlignment(.center)
                Button(action: onCollect) {
                    Text("View treasures").font(.subheadline.bold())
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(MajlisPalette.background)
                        .background(MajlisPalette.gold, in: RoundedRectangle(cornerRadius: 12))
                }.buttonStyle(.plain)
                Button("Continue", action: onContinue)
                    .font(.subheadline.bold()).foregroundStyle(MajlisPalette.cream)
                    .frame(minHeight: 44)
            }
            .padding(24)
            .frame(maxWidth: 310)
            .background(MajlisPalette.card, in: RoundedRectangle(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(MajlisPalette.gold, lineWidth: 1.5) }
            .padding(20)
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.65)) { shown = true }
        }
    }
}
