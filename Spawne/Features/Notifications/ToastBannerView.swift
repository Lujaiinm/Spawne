import SwiftUI

enum ToastStyle {
    case message
    case invite
    case success
    case warning
    case reward

    var icon: String {
        if self == .message {
            return "bubble.left.fill"
        } else if self == .invite {
            return "gamecontroller.fill"
        } else if self == .success {
            return "checkmark.circle.fill"
        } else if self == .warning {
            return "exclamationmark.triangle.fill"
        } else {
            return "star.fill"
        }
    }

    var tint: Color {
        if self == .message {
            return ChatPalette.accentText
        } else if self == .invite {
            return ChatPalette.blue
        } else if self == .success {
            return ChatPalette.blue
        } else if self == .warning {
            return Color.orange
        } else {
            return Color.yellow
        }
    }
}

struct ToastData: Identifiable, Equatable {
    let id = UUID()
    var style: ToastStyle
    var title: String
    var message: String
    var chatId: String? = nil
    var notificationID: String? = nil

    static func == (lhs: ToastData, rhs: ToastData) -> Bool {
        return lhs.id == rhs.id
    }
}

struct ToastBannerView: View {
    var data: ToastData

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(data.style.tint.opacity(0.2))
                .frame(width: 42, height: 42)
                .overlay(
                    Image(systemName: data.style.icon)
                        .font(.system(size: 18))
                        .foregroundColor(data.style.tint)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(data.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(PT.text)
                Text(data.message)
                    .font(.system(size: 14))
                    .foregroundColor(ChatPalette.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(ChatPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(data.style.tint.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 6)
    }
}

struct ToastModifier: ViewModifier {
    @Binding var toast: ToastData?
    var duration: Double
    var onTap: ((ToastData) -> Void)? = nil

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let current = toast {
                    ToastBannerView(data: current)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .onTapGesture {
                            let tapped = current
                            toast = nil
                            onTap?(tapped)
                        }
                        .gesture(
                            DragGesture(minimumDistance: 10)
                                .onEnded { value in
                                    if value.translation.height < -10 {
                                        toast = nil
                                    }
                                }
                        )
                        .zIndex(100)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: toast)
            .onChange(of: toast) { _, newValue in
                if let shown = newValue {
                    let shownID = shown.id
                    DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                        if let now = toast {
                            if now.id == shownID {
                                toast = nil
                            }
                        }
                    }
                }
            }
    }
}

extension View {
    func toast(_ toast: Binding<ToastData?>, duration: Double = 3.0, onTap: ((ToastData) -> Void)? = nil) -> some View {
        modifier(ToastModifier(toast: toast, duration: duration, onTap: onTap))
    }
}

#Preview {
    ToastBannerView(data: ToastData(style: .message, title: "Zara", message: "Wanna squad up for the Warzone tourney?"))
        .padding()
        .background(ChatPalette.background)
        .preferredColorScheme(.dark)
}
