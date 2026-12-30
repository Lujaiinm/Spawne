import SwiftUI

/// A tappable choice that shows a tick as well as a colour when it is selected.
struct ChoiceButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.bold())
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? PT.highlight : PT.text.opacity(0.5))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(PT.text)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(isSelected ? PT.accent.opacity(0.35) : PT.card, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? PT.highlight : PT.stroke)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
