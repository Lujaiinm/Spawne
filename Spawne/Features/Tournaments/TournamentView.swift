import PhotosUI
import SwiftUI
import UIKit

struct TournamentView: View {
    var staffTools = false
    var initialTournamentID: String? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var tournaments: [TournamentModel] = []
    @State private var selectedID: String?
    @State private var didResolveInitialSelection = false
    @State private var uid: String?
    @State private var isLoading = true
    @State private var reloadID = 0
    @State private var loadError: String?
    @State private var isUpdating = false
    @State private var errorMessage: String?
    @State private var canHost = false
    @State private var isAdmin = false
    @State private var accessChecked = false
    @State private var showCreate = false
    @State private var editingTournament: TournamentModel?
    @State private var showBracket = false
    @State private var confirmWithdrawal = false
    @State private var confirmCancellation = false
    @State private var tournamentToDelete: TournamentModel?
    @State private var selectedMatch: BracketMatch?
    @State private var leftScore = ""
    @State private var rightScore = ""

    private var screenTitle: String {
        guard staffTools else { return "Tournaments" }
        if canHost && isAdmin { return "Host & Admin tools" }
        if canHost { return "Game Host tools" }
        if isAdmin { return "Admin tools" }
        return "Tournament tools"
    }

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
                PTHeader(caption: "Weekly tournaments", title: screenTitle) {
                    dismiss()
                }
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        if staffTools && accessChecked {
                            if canHost {
                                Label("Create tournaments and manage the ones you host.", systemImage: "flag")
                            }
                            if isAdmin {
                                Label("Manage registration, publish brackets, and record scores.", systemImage: "person.badge.key")
                            }
                            if !canHost && !isAdmin { Label("Player", systemImage: "person.crop.circle") }
                            LabeledContent("Signed in as", value: AuthService.shared.currentEmail ?? "Guest")
                                .font(.footnote)
                            if let uid {
                                Button("Copy Firebase account ID", systemImage: "doc.on.doc") {
                                    UIPasteboard.general.string = uid
                                }
                                .font(.footnote)
                                .frame(minHeight: 44)
                            }
                        }
                        if staffTools && canHost {
                            PTPrimaryButton(title: "Create tournament") { showCreate = true }
                                .disabled(isUpdating || isLoading)
                        }
                        if let loadError {
                            Text(loadError).foregroundStyle(PT.danger)
                            Button("Retry loading tournaments") { reloadID += 1 }
                        }
                        if let errorMessage {
                            Text(errorMessage).foregroundStyle(PT.danger)
                        }
                        if !tournaments.isEmpty { tournamentList }
                        if isLoading {
                            ProgressView("Loading tournaments")
                        } else if let tournament {
                            hero(tournament)
                            statTiles(tournament)
                            if staffTools && isAdmin {
                                registrationManagement(for: tournament)
                            }
                            if canManage(tournament) {
                                managementActions(for: tournament)
                            }
                            if !staffTools {
                                if tournament.status == TournamentStatus.cancelled.rawValue {
                                    Label("Tournament cancelled", systemImage: "xmark.circle")
                                } else if isRegistered {
                                    registeredCard(tournament)
                                } else if !tournament.acceptsRegistration {
                                    Label("Registration is closed", systemImage: "lock")
                                } else if tournament.registeredUserIds.count >= tournament.maxTeams {
                                    Label("Tournament is full", systemImage: "person.2")
                                } else {
                                    PTPrimaryButton(title: isUpdating ? "Registering…" : "Register") {
                                        Task { await updateRegistration(in: tournament, registered: true) }
                                    }
                                    .disabled(isUpdating)
                                }
                            }
                            bracketSection(tournament)
                            if !staffTools { howItWorks }
                        } else if loadError == nil {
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
        .task(id: reloadID) { await watchTournaments() }
        .onChange(of: selectedID) { _, _ in showBracket = false }
        .confirmationDialog("Cancel your registration?", isPresented: $confirmWithdrawal, titleVisibility: .visible) {
            Button("Withdraw", role: .destructive) {
                if let tournament { Task { await updateRegistration(in: tournament, registered: false) } }
            }
            Button("Keep registration", role: .cancel) {}
        }
        .confirmationDialog("Cancel this tournament?", isPresented: $confirmCancellation, titleVisibility: .visible) {
            Button("Cancel tournament", role: .destructive) {
                if let tournament { Task { await changeStatus(.cancelled, for: tournament) } }
            }
            Button("Keep tournament", role: .cancel) {}
        }
        .alert("Delete tournament?", isPresented: Binding(
            get: { tournamentToDelete != nil },
            set: { if !$0 { tournamentToDelete = nil } }
        ), presenting: tournamentToDelete) { event in
            Button("Delete", role: .destructive) { Task { await delete(event) } }
            Button("Keep tournament", role: .cancel) {}
        } message: { event in
            Text("“\(event.title)” will be permanently removed from Spawne.")
        }
        .sheet(item: $selectedMatch) { match in
            NavigationStack {
                Form {
                    TextField("Seed \(match.left ?? 0) score", text: $leftScore).keyboardType(.numberPad)
                    TextField("Seed \(match.right ?? 0) score", text: $rightScore).keyboardType(.numberPad)
                    Text("Enter two different scores from 0 to 99. The winner advances.")
                        .font(.footnote)
                }
                .navigationTitle("Record result")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { selectedMatch = nil } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            guard let left = Int(leftScore), let right = Int(rightScore), let tournament else { return }
                            selectedMatch = nil
                            Task { await saveBracket(tournament, score: (match.id, left, right)) }
                        }
                        .disabled(!validScores)
                    }
                }
            }
        }
        .sheet(item: $editingTournament) { event in
            CreateTournamentView(editing: event, allowsCover: canHost && event.createdBy == uid)
        }
        .sheet(isPresented: $showCreate) {
            CreateTournamentView(allowsCover: true) { created in selectedID = created.id }
        }
    }

    private func watchTournaments() async {
        isLoading = tournaments.isEmpty
        loadError = nil
        defer { if !Task.isCancelled { isLoading = false } }
        do {
            uid = try await AuthService.shared.signInIfNeeded()
            if staffTools {
                let access = try await AuthService.shared.tournamentAccess(refresh: true)
                canHost = access.canHost
                isAdmin = access.isAdmin
                accessChecked = true
            }
            for try await events in ProfileAndTournamentService.shared.observeTournaments() {
                guard !Task.isCancelled else { return }
                tournaments = events.filter { event in
                    staffTools || !event.isCancelled || event.registeredUserIds.contains(uid ?? "")
                }
                if !didResolveInitialSelection, let initialTournamentID,
                   tournaments.contains(where: { $0.id == initialTournamentID }) {
                    selectedID = initialTournamentID
                    didResolveInitialSelection = true
                }
                if !tournaments.contains(where: { $0.id == selectedID }) {
                    selectedID = tournaments.first?.id
                }
                isLoading = false
            }
        } catch {
            if !Task.isCancelled { loadError = error.localizedDescription }
        }
    }

    private var tournamentList: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Browse tournaments").font(.headline).foregroundStyle(PT.text)
            ForEach(tournaments) { event in
                Button {
                    didResolveInitialSelection = true
                    selectedID = event.id
                } label: {
                    HStack(spacing: 12) {
                        TournamentThumbnail(event: event)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.title).font(.subheadline.weight(.semibold)).foregroundStyle(PT.text)
                            Text([event.gameTitle, event.isCancelled ? "Cancelled" : event.scheduleLabel]
                                .filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(PT.textSecondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: selectedID == event.id ? "checkmark.circle.fill" : "chevron.right")
                            .foregroundStyle(selectedID == event.id ? PT.accent : PT.textSecondary)
                    }
                    .padding(12)
                    .ptCard(radius: 14)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedID == event.id ? .isSelected : [])
                .disabled(isUpdating)
            }
        }
    }

    private func canManage(_ event: TournamentModel) -> Bool {
        staffTools && (isAdmin || (canHost && event.createdBy == uid))
    }

    private func managementActions(for event: TournamentModel) -> some View {
        VStack(alignment: .leading) {
            if event.bracketEntrants.isEmpty && !event.isCancelled {
                Button("Edit tournament", systemImage: "pencil") { editingTournament = event }
                    .frame(minHeight: 44)
            }
            if event.canDelete {
                Button("Delete tournament", systemImage: "trash", role: .destructive) {
                    tournamentToDelete = event
                }
                .foregroundStyle(PT.danger)
                .frame(minHeight: 44)
            } else if !isAdmin && !event.isCancelled {
                Button("Cancel tournament", systemImage: "xmark.circle", role: .destructive) {
                    confirmCancellation = true
                }
                .foregroundStyle(PT.danger)
                .frame(minHeight: 44)
            }
        }
        .disabled(isUpdating)
    }

    private func delete(_ event: TournamentModel) async {
        guard canManage(event), !isUpdating else { return }
        isUpdating = true
        errorMessage = nil
        defer { isUpdating = false }
        do {
            try await ProfileAndTournamentService.shared.deleteTournament(event.id)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func registrationManagement(for tournament: TournamentModel) -> some View {
        Menu("Manage registration") {
            Button("Open registration") { Task { await changeStatus(.open, for: tournament) } }
                .disabled(tournament.status == TournamentStatus.open.rawValue || !tournament.bracketEntrants.isEmpty)
            Button("Close registration") { Task { await changeStatus(.closed, for: tournament) } }
                .disabled(!tournament.acceptsRegistration)
            Button("Cancel tournament", role: .destructive) { confirmCancellation = true }
        }
        .disabled(isUpdating || isLoading || tournament.status == TournamentStatus.cancelled.rawValue)
    }

    private var validScores: Bool {
        guard let left = Int(leftScore), let right = Int(rightScore) else { return false }
        return (0...99).contains(left) && (0...99).contains(right) && left != right
    }

    @ViewBuilder
    private func bracketSection(_ event: TournamentModel) -> some View {
        let matches = event.matches
        if !matches.isEmpty {
            DisclosureGroup("Tournament bracket", isExpanded: $showBracket) {
                if let winner = matches.last?.winner {
                    Label("Winner: Seed \(winner)", systemImage: "trophy")
                        .font(.headline)
                }
                if let uid, let seed = event.bracketEntrants.firstIndex(of: uid) {
                    Text("Your seed: \(seed + 1)")
                        .foregroundStyle(PT.textSecondary)
                }
                ForEach(matches) { match in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Round \(match.round)").font(.caption.weight(.semibold))
                        Text(match.left.map { "Seed \($0)" } ?? (match.round == 1 ? "Bye" : "Pending"))
                        Text(match.right.map { "Seed \($0)" } ?? (match.round == 1 ? "Bye" : "Pending"))
                        if let score = match.scores, score.count == 2 {
                            Text("Result: \(score[0])–\(score[1])").font(.subheadline.weight(.semibold))
                        } else if staffTools && isAdmin && match.readyForScore && event.status == TournamentStatus.closed.rawValue {
                            Button("Record score") {
                                leftScore = ""
                                rightScore = ""
                                selectedMatch = match
                            }
                            .frame(minHeight: 44)
                            .disabled(isUpdating)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
            }
            .padding(16)
            .ptCard(radius: 16)
        } else if staffTools && isAdmin && event.status == TournamentStatus.closed.rawValue {
            Button("Publish single-elimination bracket", systemImage: "arrow.triangle.branch") {
                Task { await saveBracket(event) }
            }
            .frame(minHeight: 44)
            .disabled(isUpdating || event.registeredUserIds.count < 2)
            if event.registeredUserIds.count < 2 {
                Text("A bracket needs at least two registered entrants.").font(.footnote)
            }
        }
        if !event.bracketNotes.isEmpty {
            Text(event.bracketNotes).font(.subheadline).foregroundStyle(PT.textSecondary)
        }
    }

    private func saveBracket(_ event: TournamentModel, score: (String, Int, Int)? = nil) async {
        guard isAdmin, !isUpdating else { return }
        isUpdating = true
        errorMessage = nil
        defer { isUpdating = false }
        do {
            _ = try await ProfileAndTournamentService.shared.updateBracket(tournamentID: event.id, score: score)
            showBracket = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func changeStatus(_ status: TournamentStatus, for tournament: TournamentModel) async {
        guard canManage(tournament), !isUpdating, !isLoading else { return }
        isUpdating = true
        errorMessage = nil
        defer { isUpdating = false }
        do {
            try await ProfileAndTournamentService.shared.setTournamentStatus(status, tournamentID: tournament.id)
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
            _ = try await ProfileAndTournamentService.shared.setRegistration(
                tournamentID: event.id, registered: registered
            )
            if !registered { showBracket = false }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // MARK: Hero
    private func hero(_ tournament: TournamentModel) -> some View {
        ZStack(alignment: .bottomLeading) {
            ProfilePhoto(url: CloudinaryService.imageURL(tournament.coverURL)?.absoluteString) {
                heroBackground(for: tournament)
            }
            .accessibilityHidden(true)
            LinearGradient(
                colors: [.clear, Color.black.opacity(0.75)],
                startPoint: .center,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(PT.theme.secondaryAccentColor).frame(width: 6, height: 6)
                    Text(tournament.acceptsRegistration
                         ? (tournament.registeredUserIds.count < tournament.maxTeams ? "REGISTRATION OPEN" : "FULL")
                         : tournament.status.uppercased())
                        .font(.system(size: 9, weight: .bold))
                        .tracking(1.0)
                        .foregroundColor(PT.theme.secondaryAccentColor)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Color.black.opacity(0.35)))
                .overlay(Capsule().stroke(PT.theme.secondaryAccentColor.opacity(0.4), lineWidth: 1))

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
    private func heroBackground(for tournament: TournamentModel) -> some View {
        if tournament.id == "gulf_clash", UIImage(named: "gulfclash_hero") != nil {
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
        VStack(spacing: 10) {
            Label(tournament.scheduleLabel, systemImage: "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(PT.text)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .ptCard(radius: 16)
            HStack(spacing: 10) {
                statTile("trophy", "Prize pool", tournament.prizeOrXP.isEmpty ? "—" : tournament.prizeOrXP)
                statTile("person.2", "Entries", "\(tournament.registeredUserIds.count) / \(tournament.maxTeams)")
            }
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
                    .foregroundColor(PT.text)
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
                        .foregroundColor(PT.text)
                    Text(tournament.title)
                        .font(.system(size: 10))
                        .foregroundColor(PT.textSecondary)
                }
                Spacer()
            }

            if tournament.bracketEntrants.isEmpty {
                Button("Cancel registration", role: .destructive) { confirmWithdrawal = true }
                    .frame(minHeight: 44)
                    .disabled(isUpdating)
            }
        }
        .padding(16)
        .ptCard(radius: 24, stroke: PT.accent.opacity(0.55), lineWidth: 1.5)
    }

    // MARK: How it works
    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How it works")
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(PT.text)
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
                    .foregroundColor(PT.text)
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

struct TournamentThumbnail: View {
    let event: TournamentModel

    var body: some View {
        ProfilePhoto(url: CloudinaryService.imageURL(event.coverURL)?.absoluteString) {
            PTIconTile(systemName: "trophy", tint: PT.accent, size: 48)
        }
        .frame(width: 48, height: 48)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }
}

private struct CreateTournamentView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var game = ""
    @State private var mode = ""
    @State private var scheduledAt = Date().addingTimeInterval(3600)
    @State private var confirmedSchedule = true
    @State private var prize = ""
    @State private var maxTeams = 32
    @State private var bracketNotes = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    @State private var selectedCover: PhotosPickerItem?
    @State private var coverData: Data?
    @State private var coverPreview: UIImage?
    @State private var uploadedCoverURL: String?
    @State private var removeCover = false
    @State private var isLoadingCover = false

    let editing: TournamentModel?
    let allowsCover: Bool
    let onCreate: (TournamentModel) -> Void

    init(editing: TournamentModel? = nil, allowsCover: Bool, onCreate: @escaping (TournamentModel) -> Void = { _ in }) {
        self.editing = editing
        self.allowsCover = allowsCover
        self.onCreate = onCreate
        if let editing {
            _title = State(initialValue: editing.title)
            _game = State(initialValue: editing.gameTitle)
            _mode = State(initialValue: editing.mode)
            if let scheduledAt = editing.scheduledAt {
                _scheduledAt = State(initialValue: scheduledAt)
            } else {
                _confirmedSchedule = State(initialValue: false)
            }
            _prize = State(initialValue: editing.prizeOrXP)
            _maxTeams = State(initialValue: editing.maxTeams)
            _bracketNotes = State(initialValue: editing.bracketNotes)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                if allowsCover { coverSection }
                Section {
                    TextField("Tournament title", text: $title)
                    TextField("Game", text: $game)
                    TextField("Mode (optional)", text: $mode)
                } header: {
                    Text("Event details")
                } footer: {
                    Text("Title and game are required. Use up to 80 characters for the title or mode, and up to 60 for the game.")
                }
                Section {
                    if !confirmedSchedule {
                        if let editing, !editing.scheduleText.isEmpty {
                            LabeledContent("Previous schedule", value: editing.scheduleText)
                        }
                        Button("Choose a start date and time") { confirmedSchedule = true }
                    } else {
                        DatePicker("Start date", selection: $scheduledAt, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                        DatePicker("Start time", selection: $scheduledAt, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.compact)
                        Text(TournamentModel.scheduleLabel(for: scheduledAt))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Schedule")
                } footer: {
                    Text("Dates and times use Bahrain time (UTC+3).")
                }
                .environment(\.timeZone, TournamentModel.scheduleTimeZone)
                Section {
                    Stepper("Capacity: \(maxTeams)", value: $maxTeams, in: max(2, editing?.registeredUserIds.count ?? 0)...160)
                    TextField("In-app reward (optional)", text: $prize)
                    TextField("Bracket notes (optional)", text: $bracketNotes, axis: .vertical)
                } header: {
                    Text("Registration")
                } footer: {
                    if prize.count > 100 || bracketNotes.count > 2000 {
                        Text("Use up to 100 characters for the reward and up to 2,000 for bracket notes.")
                            .foregroundStyle(PT.danger)
                    }
                }

                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            }
            .tint(PT.accent)
            .disabled(isSaving)
            .navigationTitle(editing == nil ? "Create tournament" : "Edit tournament")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : (editing == nil ? "Create" : "Save")) { Task { await save() } }
                        .disabled(isSaving || isLoadingCover || !canCreate)
                }
            }
            .interactiveDismissDisabled(isSaving)
            .task(id: selectedCover) { await loadCover() }
        }
    }

    private var coverSection: some View {
        Section("Cover photo") {
            if coverPreview != nil || (!removeCover && editing?.coverURL != nil) {
                Color.clear.overlay {
                    if let coverPreview {
                        Image(uiImage: coverPreview).resizable().scaledToFill()
                    } else {
                        ProfilePhoto(url: CloudinaryService.imageURL(editing?.coverURL)?.absoluteString) {
                            PTIconTile(systemName: "photo", tint: PT.accent)
                        }
                    }
                }
                .frame(height: 128)
                .clipShape(.rect(cornerRadius: 12))
                Button("Remove cover photo", role: .destructive) {
                    selectedCover = nil
                    coverData = nil
                    coverPreview = nil
                    uploadedCoverURL = nil
                    removeCover = true
                }
            }
            PhotosPicker(selection: $selectedCover, matching: .images) {
                Label(coverPreview != nil || (!removeCover && editing?.coverURL != nil)
                      ? "Change cover photo" : "Choose cover photo", systemImage: "photo")
            }
            if isLoadingCover { ProgressView("Preparing photo…") }
        }
    }

    private func loadCover() async {
        guard let item = selectedCover else {
            isLoadingCover = false
            return
        }
        isLoadingCover = true
        errorMessage = nil
        defer { if selectedCover == item { isLoadingCover = false } }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let preview = UIImage(data: data) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            guard !Task.isCancelled, selectedCover == item else { return }
            coverPreview = preview
            coverData = data
            uploadedCoverURL = nil
            removeCover = false
        } catch {
            guard !Task.isCancelled, selectedCover == item else { return }
            errorMessage = "Couldn’t open that photo. Choose another image."
        }
    }

    private var canCreate: Bool {
        (1...80).contains(title.trimmingCharacters(in: .whitespacesAndNewlines).count) &&
        (1...60).contains(game.trimmingCharacters(in: .whitespacesAndNewlines).count) &&
        mode.count <= 80 && prize.count <= 100 && bracketNotes.count <= 2000 &&
        confirmedSchedule
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let service = ProfileAndTournamentService.shared
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanGame = game.trimmingCharacters(in: .whitespacesAndNewlines)
            if let coverData, uploadedCoverURL == nil {
                uploadedCoverURL = try await CloudinaryService.shared.uploadTournamentCover(coverData)
            }
            let saved: TournamentModel
            if let editing {
                saved = try await service.editTournament(editing.id, title: cleanTitle, game: cleanGame, mode: mode,
                                                         scheduledAt: scheduledAt, prize: prize,
                                                         maxTeams: maxTeams, bracketNotes: bracketNotes,
                                                         coverURL: removeCover && editing.coverURL != nil ? "" : uploadedCoverURL)
            } else {
                saved = try await service.createTournament(title: cleanTitle, game: cleanGame, mode: mode,
                                                           scheduledAt: scheduledAt, prize: prize,
                                                           maxTeams: maxTeams, bracketNotes: bracketNotes,
                                                           coverURL: uploadedCoverURL)
            }
            onCreate(saved)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    TournamentView()
}
