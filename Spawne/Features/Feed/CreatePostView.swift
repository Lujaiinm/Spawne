import SwiftUI

struct CreatePostView: View {
    @State private var postText = ""

    private let backgroundColor = Color(
        red: 14/255,
        green: 14/255,
        blue: 20/255
    )

    private let purpleColor = Color(
        red: 108/255,
        green: 43/255,
        blue: 217/255
    )

    private let mintColor = Color(
        red: 0,
        green: 245/255,
        blue: 212/255
    )

    var body: some View {
        ZStack {
            backgroundColor
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 24) {

                HStack {
                    Text("Create Post")
                        .font(.largeTitle.bold())
                        .foregroundColor(.white)

                    Spacer()

                    Image(systemName: "sparkles")
                        .foregroundColor(mintColor)
                        .font(.title2)
                }

                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 45))
                        .foregroundColor(purpleColor)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Your Profile")
                            .font(.headline)
                            .foregroundColor(.white)

                        Text("Sharing with everyone")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("What's on your mind?")
                        .font(.headline)
                        .foregroundColor(.white)

                    TextEditor(text: $postText)
                        .scrollContentBackground(.hidden)
                        .foregroundColor(.white)
                        .frame(minHeight: 150)
                        .padding(8)
                        .background(Color.white.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }

                HStack {
                    Label("Photo", systemImage: "photo")
                    Spacer()
                    Label("Video", systemImage: "video")
                    Spacer()
                    Label("Feeling", systemImage: "face.smiling")
                }
                .font(.subheadline)
                .foregroundColor(mintColor)

                Spacer()

                Button {
                    postText = ""
                } label: {
                    Text("Post")
                        .font(.headline)
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(purpleColor)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(postText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
            }
            .padding(20)
        }
    }
}

#Preview {
    CreatePostView()
}
