import SwiftUI

private struct TournamentItem: Identifiable {
    let id = UUID()
    let title: String
    let game: String
    let schedule: String
    let prize: String
    let status: String
    let checkedIn: Bool
}

struct TournamentsView: View {
    @State private var selectedFilter = "All"
    @State private var selectedDay = "Sat"
    @State private var joinedFeatured = false

    private let filters = ["All", "Joined", "Upcoming", "Results"]
    private let days = [
        ("Mon", "1"), ("Tue", "2"), ("Wed", "1"),
        ("Thu", "2"), ("Fri", "5"), ("Sat", "6"), ("Sun", "3")
    ]
    private let myTournaments = [
        TournamentItem(title: "CoD Ranked Rush", game: "Call of Duty", schedule: "Sat 8:00 PM", prize: "$250", status: "Checked In", checkedIn: true),
        TournamentItem(title: "Apex Weekend Scrim", game: "Apex Legends", schedule: "Sun 5:00 PM", prize: "$150", status: "Registered", checkedIn: false)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color(red: 0.055, green: 0.055, blue: 0.078).ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Filter Pills
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(filters, id: \.self) { filter in
                                    Button {
                                        selectedFilter = filter
                                    } label: {
                                        Text(filter)
                                            .font(.caption.bold())
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 8)
                                            .background(
                                                selectedFilter == filter
                                                ? Color(red: 0.42, green: 0.17, blue: 0.85)
                                                : Color(red: 0.10, green: 0.11, blue: 0.16)
                                            )
                                            .foregroundColor(.white)
                                            .cornerRadius(20)
                                    }
                                }
                            }
                        }

                        // Featured Tournament Card
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label("FEATURED", systemImage: "trophy.fill")
                                    .font(.caption2.bold())
                                    .foregroundColor(Color(red: 0.0, green: 0.96, blue: 0.83))
                                Spacer()
                                Text("Sat 8:00 PM")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.black.opacity(0.35))
                                    .cornerRadius(8)
                            }

                            Text("Spawne Weekly Championship")
                                .font(.title3.bold())
                                .foregroundColor(.white)

                            HStack(spacing: 8) {
                                tagBadge("Warzone")
                                tagBadge("Squads")
                                tagBadge("64 Teams")
                            }

                            Divider().background(Color.white.opacity(0.15))

                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("$500")
                                        .font(.headline.bold())
                                        .foregroundColor(Color(red: 0.0, green: 0.96, blue: 0.83))
                                    Text("Prize Pool")
                                        .font(.caption2)
                                        .foregroundColor(.gray)
                                }
                                Spacer()
                                Button {
                                    joinedFeatured.toggle()
                                } label: {
                                    Text(joinedFeatured ? "Joined ✓" : "Join Now")
                                        .font(.subheadline.bold())
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 10)
                                        .background(
                                            joinedFeatured
                                            ? Color(red: 0.0, green: 0.96, blue: 0.83)
                                            : Color(red: 0.42, green: 0.17, blue: 0.85)
                                        )
                                        .foregroundColor(joinedFeatured ? .black : .white)
                                        .cornerRadius(12)
                                }
                            }
                        }
                        .padding()
                        .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                        .cornerRadius(16)

                        // Events Per Day Strip
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Events This Week")
                                .font(.headline)
                                .foregroundColor(.white)

                            HStack(spacing: 6) {
                                ForEach(days, id: \.0) { day, count in
                                    Button {
                                        selectedDay = day
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(day)
                                                .font(.caption2)
                                                .foregroundColor(selectedDay == day ? .black : .gray)
                                            Text(count)
                                                .font(.subheadline.bold())
                                                .foregroundColor(selectedDay == day ? .black : .white)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 10)
                                        .background(
                                            selectedDay == day
                                            ? Color(red: 0.0, green: 0.96, blue: 0.83)
                                            : Color(red: 0.10, green: 0.11, blue: 0.16)
                                        )
                                        .cornerRadius(10)
                                    }
                                }
                            }
                        }

                        // My Tournaments List
                        VStack(alignment: .leading, spacing: 10) {
                            Text("My Tournaments")
                                .font(.headline)
                                .foregroundColor(.white)

                            ForEach(myTournaments) { item in
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(item.title)
                                            .font(.subheadline.bold())
                                            .foregroundColor(.white)
                                        Text("\(item.game) • \(item.schedule) • \(item.prize)")
                                            .font(.caption)
                                            .foregroundColor(.gray)
                                    }
                                    Spacer()
                                    Text(item.status)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(
                                            item.checkedIn
                                            ? Color(red: 0.0, green: 0.96, blue: 0.83).opacity(0.2)
                                            : Color.white.opacity(0.1)
                                        )
                                        .foregroundColor(
                                            item.checkedIn
                                            ? Color(red: 0.0, green: 0.96, blue: 0.83)
                                            : .white
                                        )
                                        .cornerRadius(8)
                                }
                                .padding()
                                .background(Color(red: 0.10, green: 0.11, blue: 0.16))
                                .cornerRadius(12)
                            }
                        }
                    }
                    .padding()
                }
            }
            .navigationTitle("Tournaments")
        }
    }

    private func tagBadge(_ label: String) -> some View {
        Text(label)
            .font(.caption2)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.08))
            .foregroundColor(.white)
            .cornerRadius(8)
    }
}

#Preview {
    TournamentsView()
        .preferredColorScheme(.dark)
}
