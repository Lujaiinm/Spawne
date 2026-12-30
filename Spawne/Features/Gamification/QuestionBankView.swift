import SwiftUI

/// Admin only: downloads questions from the Open Trivia DB API and publishes them for the
/// coming days. The security rules refuse these writes from any other account.
struct QuestionBankView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = DropStore.shared
    @StateObject private var bank = QuestionBankStore()
    @State private var days = 90

    private let choices = [7, 30, 90]

    var body: some View {
        ZStack {
            PTBackground()

            VStack(spacing: 0) {
                PTIconHeader(icon: "tray.and.arrow.down", tint: PT.highlight,
                             caption: "Admin tools", title: "Question bank") {
                    dismiss()
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        statusCard
                        importCard

                        Text("Questions come from Open Trivia DB (opentdb.com) and are shared under CC BY-SA 4.0. Answers are saved separately and stay hidden from players until they finish the day.")
                            .font(.system(size: 11))
                            .foregroundColor(PT.textSecondary)
                    }
                    .padding(20)
                    .padding(.bottom, 100)
                }
            }
        }
        .task { await bank.load() }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var statusCard: some View {
        let ready = bank.daysInARow(from: store.today)
        let lastDate = GamificationRules.date(forDay: store.today + max(ready - 1, 0))
            .formatted(.dateTime.day().month(.wide).year())

        return VStack(alignment: .leading, spacing: 6) {
            Text("API QUESTIONS READY")
                .font(.system(size: 9, weight: .bold))
                .tracking(1.4)
                .foregroundColor(PT.textSecondary)
            if bank.isLoaded {
                Text("\(ready) \(ready == 1 ? "day" : "days")")
                    .font(.system(size: 32, weight: .bold))
                    .foregroundColor(PT.text)
                    .contentTransition(.numericText())
                Text(ready > 0
                     ? "\(ready * GamificationRules.questionsPerDrop) questions, until \(lastDate)."
                     : "Today uses the built-in questions. Import some to switch to the API.")
                    .font(.system(size: 12))
                    .foregroundColor(PT.textSecondary)
            } else if bank.errorMessage == nil {
                ProgressView().tint(PT.accent)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .ptCard(radius: 20)
    }

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Import from the API")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(PT.text)

            Picker("Days to add", selection: $days) {
                ForEach(choices, id: \.self) { Text("\($0) days").tag($0) }
            }
            .pickerStyle(.segmented)
            .disabled(bank.isWorking)

            Text("\(days * GamificationRules.questionsPerDrop) new questions. They fill the next days that have none, and repeats are skipped.")
                .font(.system(size: 11))
                .foregroundColor(PT.textSecondary)

            switch bank.phase {
            case .idle:
                EmptyView()
            case .downloading(let found, let needed):
                ProgressView(value: Double(min(found, needed)), total: Double(max(needed, 1))) {
                    Text("Downloading \(found) of \(needed)… The API allows one request every 5 seconds.")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
                .tint(PT.accent)
            case .publishing:
                HStack(spacing: 8) {
                    ProgressView().tint(PT.accent)
                    Text("Publishing questions and answer keys…")
                        .font(.system(size: 11))
                        .foregroundColor(PT.textSecondary)
                }
            }

            if let message = bank.message {
                Label(message, systemImage: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(PT.success)
            }
            if let error = bank.errorMessage {
                Text(error)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(PT.danger)
            }

            PTPrimaryButton(title: bank.isWorking ? "Importing…" : "Import \(days) days") {
                Task { await bank.importDays(days) }
            }
            .disabled(bank.isWorking)
            .opacity(bank.isWorking ? 0.55 : 1)
        }
        .padding(16)
        .ptCard(radius: 20)
    }
}

#Preview {
    NavigationStack { QuestionBankView() }
}
