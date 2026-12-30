import SwiftUI

struct RecommendationRow: View {
    let title: String
    let detail: String
    let reason: String
    let icon: String
    /// Shows how full the lobby is. Other rows get an arrow.
    var lobby: PartyLobby? = nil
    var color = PT.highlight

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.14), in: .rect(cornerRadius: 12))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.footnote).foregroundStyle(PT.text.opacity(0.82))
                Text(reason).font(.footnote.bold()).foregroundStyle(color)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Group {
                if let lobby {
                    Text("\(lobby.members.count)/\(lobby.capacity)")
                        .accessibilityLabel("\(lobby.members.count) of \(lobby.capacity) players")
                } else {
                    Text("›").accessibilityHidden(true)
                }
            }
            .font(.footnote.bold())
            .foregroundStyle(color)
        }
        .foregroundStyle(PT.text)
        .padding(12)
        .ptCard(radius: 16)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
