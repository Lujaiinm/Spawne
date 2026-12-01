import SwiftUI

struct SettingsView: View {
    @State private var displayName = "Nova"
    @State private var username = "@novaa"
    @State private var bio = "Gaming, good vibes & great people. Always down to play."
    @State private var selectedTheme = "Midnight"
    @State private var status = "Online"
    @State private var pushAlerts = true
    @State private var showSavedAlert = false

    private let themes = ["Default", "Midnight", "Cyber Pink", "Ocean"]
    private let statuses = ["Online", "In-Game", "Away", "Offline"]
    private let linkedAccounts = [
        ("PlayStation Network", "Nova_PS", "gamecontroller.fill"),
        ("Xbox Live", "NovaXBL", "sparkles"),
        ("Steam", "novaa_gg", "desktopcomputer")
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.055, green: 0.055, blue: 0.078).ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        // Profile Avatar & Status
                        VStack(spacing: 12) {
                            ZStack(alignment: .bottomTrailing) {
                                Circle()
                                    .fill(Color(red: 0.42, green: 0.17, blue: 0.85))
                                    .frame(width: 82, height: 82)
                                    .overlay(
                                        Text(String(displayName.prefix(1)))
                                            .font(.title.bold())
                                            .foregroundColor(.white)
                                    )

                                Image(systemName: "camera.fill")
                                    .font(.caption2.bold())
                                    .padding(6)
                                    .background(Color(red: 0.0, green: 0.96, blue: 0.83))
                                    .foregroundColor(.black)
                                    .clipShape(Circle())
                            }

                            Text(displayName)
                                .font(.title2.bold())
                                .foregroundColor(.white)

                            Text(username)
                                .font(.subheadline)
                                .foregroundColor(.gray)

                            Picker("Status", selection: $status) {
                                ForEach(statuses, id: \.self) { item in
                                    Text(item).tag(item)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        .padding()
                        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                        .cornerRadius(16)

                        // Profile Details
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Account & Profile")
                                .font(.headline)
                                .foregroundColor(.white)

                            fieldRow(title: "Display Name", text: $displayName)
                            fieldRow(title: "Username", text: $username)

                            VStack(alignment: .leading, spacing: 6) {
                                Text("Bio")
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                TextField("Bio", text: $bio, axis: .vertical)
                                    .lineLimit(2...4)
                                    .padding(10)
                                    .background(Color.black.opacity(0.3))
                                    .cornerRadius(10)
                                    .foregroundColor(.white)
                            }
                        }
                        .padding()
                        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                        .cornerRadius(16)

                        // Theme & Preferences
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Theme & Preferences")
                                .font(.headline)
                                .foregroundColor(.white)

                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(themes, id: \.self) { theme in
                                        Button {
                                            selectedTheme = theme
                                        } label: {
                                            Text(theme)
                                                .font(.caption.bold())
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(
                                                    selectedTheme == theme
                                                    ? Color(red: 0.42, green: 0.17, blue: 0.85)
                                                    : Color.black.opacity(0.3)
                                                )
                                                .foregroundColor(.white)
                                                .cornerRadius(10)
                                        }
                                    }
                                }
                            }

                            Toggle("Match & Tournament Alerts", isOn: $pushAlerts)
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .tint(Color(red: 0.0, green: 0.96, blue: 0.83))
                        }
                        .padding()
                        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                        .cornerRadius(16)

                        // Linked Platforms
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Linked Platforms")
                                .font(.headline)
                                .foregroundColor(.white)

                            ForEach(linkedAccounts, id: \.0) { platform, handle, icon in
                                HStack {
                                    Image(systemName: icon)
                                        .foregroundColor(Color(red: 0.0, green: 0.96, blue: 0.83))
                                        .frame(width: 24)
                                    Text(platform)
                                        .font(.subheadline)
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text(handle)
                                        .font(.caption)
                                        .foregroundColor(.gray)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .padding()
                        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                        .cornerRadius(16)

                        Button {
                            showSavedAlert = true
                        } label: {
                            Text("Save Changes")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color(red: 0.0, green: 0.96, blue: 0.83))
                                .foregroundColor(.black)
                                .cornerRadius(14)
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Settings")
            .alert("Saved", isPresented: $showSavedAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Your profile customization preferences are updated.")
            }
        }
    }

    private func fieldRow(title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundColor(.gray)
            TextField(title, text: text)
                .padding(10)
                .background(Color.black.opacity(0.3))
                .cornerRadius(10)
                .foregroundColor(.white)
        }
    }
}

#Preview {
    SettingsView()
        .preferredColorScheme(.dark)
}
