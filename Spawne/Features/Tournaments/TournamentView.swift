import SwiftUI
import UIKit

struct TournamentView: View {
    var staffTools = false
    @Environment(\.dismiss) private var dismiss
    @State private var tournaments: [TournamentModel] = []
    @State private var selectedID: String?
    @State private var uid: String?
    @State private var isLoading = false
    @State private var isUpdating = false
    @State private var errorMessage: String?
    @State private var canHost = false
    @State private var isAdmin = false
    @State private var accessChecked = false
    @State private var showCreate = false
    @State private var showBracket = false

    private var tournament: TournamentModel? {
        tournaments.first { $0.id == selectedID }
    }

    private var isRegistered: Bool {
        guard let uid else { return false }
        return tournament?.registeredUserIds.contains(uid) == true
    }

    var body: some View {
        ZStack {
            PTBackground()
            VStack(spacing: 0) {
                PTHeader(caption: "Weekly tournaments", title: staffTools ? "Host & Admin" : "Tournaments") {
                    dismiss()
                }
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if staffTools && accessChecked {
                            Label(isAdmin ? "Admin" : canHost ? "Game Host" : "Player", systemImage: "person.badge.key")
                            if !canHost && !isAdmin {
                                Text("Host and admin actions require a role assigned to your Firebase account.")
                                    .foregroundStyle(PT.textSecondary)
                                if let uid {
                                    LabeledContent("Firebase account ID", value: uid)
                                        .font(.footnote)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        if canHost {
                            Button("Create tournament") { showCreate = true }
                                .tint(PT.accent)
                                .disabled(isUpdating || isLoading)
                        }
                        if tournaments.count > 1 {
                            Picker("Tournament", selection: $selectedID) {
                                ForEach(tournaments) { event in
                                    Text(event.title).tag(Optional(event.id))
                                }
                            }
                            .tint(PT.accent)
                            .disabled(isUpdating || isLoading)
                        }
                        if let errorMessage {
                            Text(errorMessage)
                                .foregroundStyle(PT.danger)
                            Button("Reload tournaments") { Task { await loadTournaments() } }
                                .tint(PT.accent)
                                .disabled(isUpdating || isLoading)
                        }
                        if isLoading {
                            ProgressView("Loading tournaments")
                        } else if let tournament {
                            hero(tournament)
                            statTiles(tournament)
                            if staffTools && isAdmin {
                                registrationManagement(for: tournament)
                            }
                            if !staffTools && isRegistered {
                                registeredCard(tournament)
                            } else if !staffTools && tournament.acceptsRegistration,
                                      tournament.registeredUserIds.count < tournament.maxTeams {
                                PTPrimaryButton(title: isUpdating ? "Registering…" : "Register") {
                                    Task { await updateRegistration(in: tournament, registered: true) }
                                }
                                .disabled(isUpdating)
                            }
                            if !staffTools { howItWorks }
                        } else if errorMessage == nil {
                            Text("No tournaments scheduled.")
                                .foregroundStyle(PT.textSecondary)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .task { await loadTournaments() }
        .refreshable { await loadTournaments() }
        .onChange(of: selectedID) { _, _ in showBracket = false }
        .sheet(isPresented: $showCreate) {
            CreateTournamentView { created in
                tournaments.append(created)
                tournaments.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
                selectedID = created.id
            }
        }
    }

    private func loadTournaments() async {
        guard !isUpdating, !isLoading else { return }
        isLoading = true
        errorMessage = nil
        if staffTools {
            canHost = false
            isAdmin = false
            accessChecked = false
        }
        defer { isLoading = false }
        do {
            uid = try await AuthService.shared.signInIfNeeded()
            let events = try await ProfileAndTournamentService.shared.loadTournaments()
            tournaments = events
            if !events.contains(where: { $0.id == selectedID }) {
                selectedID = events.first(where: { $0.id == "gulf_clash" })?.id ?? events.first?.id
            }
            if staffTools {
                let access = try await AuthService.shared.tournamentAccess(refresh: true)
                canHost = access.canHost
                isAdmin = access.isAdmin
                accessChecked = true
            } else {
                canHost = (try? await AuthService.shared.tournamentAccess().canHost) ?? false
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func registrationManagement(for tournament: TournamentModel) -> some View {
        Menu("Manage registration") {
            Button("Open registration") { Task { await changeStatus(.open, for: tournament) } }
                .disabled(tournament.status == TournamentStatus.open.rawValue)
            Button("Close registration") { Task { await changeStatus(.closed, for: tournament) } }
                .disabled(!tournament.acceptsRegistration)
        }
        .disabled(isUpdating || isLoading)
    }

    private func changeStatus(_ status: TournamentStatus, for tournament: TournamentModel) async {
        guard isAdmin, !isUpdating, !isLoading else { return }
        isUpdating = true
        errorMessage = nil
        defer { isUpdating = false }
        do {
            try await ProfileAndTournamentService.shared.setTournamentStatus(status, tournamentID: tournament.id)
            if let index = tournaments.firstIndex(where: { $0.id == tournament.id }) {
                tournaments[index].status = status.rawValue
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func updateRegistration(in event: TournamentModel, registered: Bool) async {
        guard !isUpdating, !isLoading else { return }
        isUpdating = true
        errorMessage = nil
        defer { isUpdating = false }
        do {
            let ids = try await ProfileAndTournamentService.shared.setRegistration(
                tournamentID: event.id, registered: registered
            )
            if let index = tournaments.firstIndex(where: { $0.id == event.id }) {
                tournaments[index].registeredUserIds = ids
            }
            if !registered { showBracket = false }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Hero
    // Add your hero photo to Assets.xcassets with the name "gulfclash_hero".
    // Until then a purple gradient is shown.
    private func hero(_ tournament: TournamentModel) -> some View {
        ZStack(alignment: .bottomLeading) {
            Color.clear.overlay(heroBackground)
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(PT.accent).frame(width: 6, height: 6)
                    Text(tournament.acceptsRegistration
                         ? (tournament.registeredUserIds.count < tournament.maxTeams ? "REGISTRATION OPEN" : "FULL")
                         : tournament.status.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.0)
                        .foregroundColor(PT.accent)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.35)))
                .overlay(Capsule().stroke(PT.accent.opacity(0.4), lineWidth: 1))

                Spacer()

                Text(tournament.title)
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(.white)
                    .lineSpacing(-2)
                Text([tournament.gameTitle, tournament.mode].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.top, 8)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 274)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(PT.stroke, lineWidth: 1)
        )
    }

    @ViewBuilder
    private var heroBackground: some View {
        if UIImage(named: "gulfclash_hero") != nil {
            Image("gulfclash_hero").resizable().scaledToFill()
        } else {
            LinearGradient(
                colors: [
                    Color(red: 0.30, green: 0.12, blue: 0.62),
                    Color(red: 0.10, green: 0.05, blue: 0.25)
                ],
                startPoint: .topTrailing,
                endPoint: .bottomLeading
            )
        }
    }

    // MARK: Stat tiles
    private func statTiles(_ tournament: TournamentModel) -> some View {
        HStack(spacing: 10) {
            statTile("trophy", "Prize pool", tournament.prizeOrXP.isEmpty ? "—" : tournament.prizeOrXP)
            statTile("person.2", "Entries", "\(tournament.registeredUserIds.count) / \(tournament.maxTeams)")
            statTile("clock", "Starts", tournament.scheduleText.isEmpty ? "TBA" : tournament.scheduleText)
        }
    }

    private func statTile(_ icon: String, _ caption: String, _ value: String) -> some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .regular))
                .foregroundColor(PT.accent)
            VStack(alignment: .leading, spacing: 3) {
                Text(caption).font(.system(size: 9)).foregroundColor(PT.textSecondary)
                Text(value)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 66)
        .ptCard(radius: 16)
    }

    // MARK: Registered card
    private func registeredCard(_ tournament: TournamentModel) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(PT.accent))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Registration confirmed")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                    Text(tournament.title)
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }
                Spacer()
            }

            Rectangle().fill(PT.stroke).frame(height: 1)

            Button {
                withAnimation(.easeInOut(duration: 0.2)) { showBracket.toggle() }
            } label: {
                actionRow(
                    "arrow.triangle.branch",
                    "View bracket",
                    "Tournament details",
                    enabled: true,
                    chevron: showBracket ? "chevron.up" : "chevron.down"
                )
            }
            .buttonStyle(.plain)

            if showBracket {
                Text(tournament.bracketNotes.isEmpty ? "Bracket details will appear here when published." : tournament.bracketNotes)
                    .font(.caption)
                    .foregroundStyle(PT.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
            }

            Button {
                Task { await updateRegistration(in: tournament, registered: false) }
            } label: {
                Text(isUpdating ? "Cancelling…" : "Cancel registration")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(PT.danger)
            }
            .disabled(isUpdating)
            .padding(.bottom, 2)
        }
        .padding(16)
        .ptCard(radius: 24, stroke: PT.accent.opacity(0.55), lineWidth: 1.5)
    }

    private func actionRow(
        _ icon: String,
        _ title: String,
        _ subtitle: String,
        enabled: Bool,
        chevron: String? = nil
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(.white.opacity(0.8))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(PT.textSecondary)
            }
            Spacer()
            if let chevron {
                Image(systemName: chevron)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 56)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(0.05))
        )
        .opacity(enabled ? 1 : 0.4)
    }

    // MARK: How it works
    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(.white)
                .padding(.top, 10)

            stepRow("01", "Pick a tournament", "Check the game, start time, and available places.")
            stepRow("02", "Register", "Your place is saved when registration is confirmed.")
            stepRow("03", "Check the bracket", "Open your registered tournament for bracket details.")
        }
    }

    private func stepRow(_ number: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 14) {
            Text(number)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(Color(red: 0.62, green: 0.58, blue: 0.98))
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(red: 0.55, green: 0.50, blue: 0.98).opacity(0.16))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 11))
                    .foregroundColor(PT.textSecondary)
            }
            Spacer()
        }
        .padding(.horizontal, 14)
        .frame(height: 62)
        .ptCard(radius: 18)
    }
}

private struct CreateTournamentView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var game = ""
    @State private var mode = ""
    @State private var schedule = ""
    @State private var prize = ""
    @State private var maxTeams = 32
    @State private var bracketNotes = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    let onCreate: (TournamentModel) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Tournament title", text: $title)
                TextField("Game", text: $game)
                TextField("Mode", text: $mode)
                TextField("Schedule and time zone", text: $schedule)
                TextField("Prize", text: $prize)
                Stepper("Capacity: \(maxTeams)", value: $maxTeams, in: 2...160)
                TextField("Bracket notes", text: $bracketNotes, axis: .vertical)

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .disabled(isSaving)
            .navigationTitle("Create tournament")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Creating…" : "Create") { Task { await save() } }
                        .disabled(isSaving || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .interactiveDismissDisabled(isSaving)
        }
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let created = try await ProfileAndTournamentService.shared.createTournament(
                title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                game: game.trimmingCharacters(in: .whitespacesAndNewlines),
                mode: mode,
                schedule: schedule,
                prize: prize,
                maxTeams: maxTeams,
                bracketNotes: bracketNotes
            )
            onCreate(created)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    TournamentView()
}
