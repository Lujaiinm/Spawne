import SwiftUI
import UIKit

struct MajlisSeat: Identifiable {
    let id: String
    let name: String
    let isMuted: Bool
    let handRaised: Bool
    let isMe: Bool
}

// The room is drawn once, but the seats and every treasure are real SwiftUI views.
// Nothing in this view writes to Firebase or changes a teammate's feature.
struct MajlisDecorationView: View {
    let seats: [MajlisSeat]
    let equipped: Set<MajlisTreasure>
    let canJoin: Bool
    let canShare: Bool
    let onJoin: () -> Void
    let onShare: (MajlisTreasure) -> Void

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 20).fill(MajlisPalette.card)
            if UIImage(named: "majlis_room_scene") != nil {
                GeometryReader { geometry in
                    Image("majlis_room_scene")
                        .resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .clipped()
                }
                .accessibilityHidden(true)
            } else {
                LinearGradient(colors: [MajlisPalette.burgundy, MajlisPalette.background],
                               startPoint: .top, endPoint: .bottom)
            }

            VStack(spacing: 9) {
                seatRow(0..<3)
                table
                seatRow(3..<6)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 14)
        }
        .frame(height: 280)
        .frame(maxWidth: .infinity)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(MajlisPalette.gold.opacity(0.5)) }
        .accessibilityElement(children: .contain)
    }

    private var table: some View {
        let tableItems = MajlisTreasure.allCases.filter {
            equipped.contains($0) && $0 != .cushion && $0 != .lantern
        }
        return ZStack {
            Ellipse().fill(.black.opacity(0.5)).offset(y: 6)
            Ellipse().fill(LinearGradient(colors: [Color(red: 0.48, green: 0.30, blue: 0.17),
                                                    Color(red: 0.22, green: 0.11, blue: 0.08)],
                                             startPoint: .top, endPoint: .bottom))
            Ellipse().strokeBorder(MajlisPalette.gold, lineWidth: 2)
            Ellipse().strokeBorder(MajlisPalette.gold.opacity(0.35), lineWidth: 1).padding(7)
            if tableItems.isEmpty {
                VStack(spacing: 3) {
                    Image(systemName: "sparkles").font(.system(size: 15))
                    Text("MAJLIS TABLE").font(.system(size: 9, weight: .bold)).tracking(1.1)
                }
                .foregroundStyle(MajlisPalette.artworkCream)
            } else {
                HStack(spacing: 2) {
                    ForEach(tableItems) { item in
                        if item.hospitalityText != nil && canShare {
                            Button { onShare(item) } label: {
                                MajlisItemArt(item: item).frame(width: 41, height: 45)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(item.title), share with room")
                        } else {
                            MajlisItemArt(item: item).frame(width: 41, height: 45)
                                .accessibilityLabel(item.title)
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
        }
        .frame(width: 198, height: 77)
        .overlay(alignment: .trailing) {
            if equipped.contains(.lantern) {
                MajlisItemArt(item: .lantern)
                    .frame(width: 42, height: 60)
                    .shadow(color: MajlisPalette.gold.opacity(0.7), radius: 12)
                    .offset(x: 38, y: -22)
                    .accessibilityLabel("Equipped golden lantern")
            }
        }
        .overlay(alignment: .leading) {
            if equipped.contains(.bukhoor) {
                Image(systemName: "wind")
                    .font(.system(size: 18, weight: .light))
                    .foregroundStyle(MajlisPalette.artworkCream.opacity(0.7))
                    .offset(x: -25, y: -17)
                    .accessibilityHidden(true)
            }
        }
    }

    private func seatRow(_ indices: Range<Int>) -> some View {
        HStack(alignment: .top, spacing: 4) {
            ForEach(indices, id: \.self) { index in
                let member = seats.indices.contains(index) ? seats[index] : nil
                if member == nil && canJoin {
                    Button(action: onJoin) { seat(member) }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Join an available seat")
                } else {
                    seat(member)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func seat(_ member: MajlisSeat?) -> some View {
        VStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(MajlisPalette.burgundy.opacity(0.95))
                    .frame(width: 58, height: 42)
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(MajlisPalette.gold.opacity(0.7)) }
                    .rotationEffect(.degrees(-4))
                if equipped.contains(.cushion) {
                    MajlisItemArt(item: .cushion).frame(width: 58, height: 43)
                        .accessibilityHidden(true)
                }
                Circle()
                    .fill(member == nil ? MajlisPalette.background.opacity(0.92) : MajlisPalette.card)
                    .frame(width: 39, height: 39)
                    .overlay { Circle().strokeBorder(member?.isMe == true ? MajlisPalette.green : MajlisPalette.gold, lineWidth: 1.5) }
                if let member {
                    Text(String(member.name.prefix(1)).uppercased())
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(MajlisPalette.cream)
                } else {
                    Image(systemName: "plus").font(.system(size: 15, weight: .medium))
                        .foregroundStyle(MajlisPalette.gold)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let member, member.isMuted || member.handRaised {
                    Image(systemName: member.handRaised ? "hand.raised.fill" : "mic.slash.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(MajlisPalette.background)
                        .padding(4)
                        .background(MajlisPalette.gold, in: Circle())
                }
            }
            Text(member?.name ?? "Empty seat")
                .font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(MajlisPalette.cream)
            Text(member.map { m in
                m.handRaised ? (m.isMuted ? "Raised · Muted" : "Hand raised") : (m.isMuted ? "Muted" : "In room")
            } ?? "Available")
            .font(.system(size: 9)).lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(member == nil ? MajlisPalette.muted : MajlisPalette.green)
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity)
        .background(MajlisPalette.background.opacity(0.78), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
    }
}

struct MajlisItemArt: View {
    let item: MajlisTreasure
    var body: some View {
        if UIImage(named: "majlis_\(item.rawValue)") != nil {
            Image("majlis_\(item.rawValue)").resizable().scaledToFit()
        } else {
            Text(item.symbol).font(.system(size: 30)).minimumScaleFactor(0.4)
        }
    }
}
