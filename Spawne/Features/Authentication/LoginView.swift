import FirebaseAuth
import SwiftUI

struct LoginView: View {
    enum Mode {
        case signIn, createAccount, resetPassword, linkGuest

        var title: String {
            switch self {
            case .signIn: "Sign in"
            case .createAccount: "Create account"
            case .resetPassword: "Reset password"
            case .linkGuest: "Add email login"
            }
        }

        var buttonTitle: String {
            self == .resetPassword ? "Send reset email" : title
        }
    }

    @Environment(\.dismiss) private var dismiss
    @State private var mode: Mode
    @State private var email: String
    @State private var password = ""
    @State private var registrationUsername = ""
    @State private var busy = false
    @State private var errorMessage: String?
    @State private var successMessage: String?
    private let embedded: Bool

    init(mode: Mode = .signIn, email: String = "", embedded: Bool = false) {
        _mode = State(initialValue: mode)
        _email = State(initialValue: email)
        self.embedded = embedded
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    SpawneMark(size: 56)

                    Text(mode.title)
                        .font(.title2.bold())

                    if mode == .linkGuest {
                        Text("Add a login to keep your current profile, progress, and roles when you use another device.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(spacing: 12) {
                    TextField(mode == .signIn ? "Email or username" : "Email address", text: $email)
                        .textContentType(mode == .signIn ? .username : .emailAddress)
                        .keyboardType(mode == .signIn ? .default : .emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                    if mode == .createAccount {
                        TextField("Username (optional)", text: $registrationUsername)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        Text("Your email lets you reset your password. You can choose or change a sign-in username later.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if mode != .resetPassword {
                        SecureField("Password", text: $password)
                            .textContentType(mode == .signIn ? .password : .newPassword)
                            .padding(14)
                            .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                    }
                }

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(.pink)
                }
                if let successMessage {
                    Text(successMessage).font(.footnote).foregroundStyle(.green)
                }

                Button {
                    Task { await submit() }
                } label: {
                    Group {
                        if busy { ProgressView().tint(.white) }
                        else { Text(mode.buttonTitle).fontWeight(.semibold) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color(red: 0.37, green: 0.20, blue: 0.73))
                .disabled(cleanEmail.isEmpty || (mode != .resetPassword && password.isEmpty))

                actions
            }
            .disabled(busy)
            .frame(maxWidth: 400)
            .padding(.horizontal, 28)
            .padding(.vertical, 40)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { SpawneAuthBackground() }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .foregroundStyle(.white)
        .interactiveDismissDisabled(busy)
    }

    @ViewBuilder
    private var actions: some View {
        switch mode {
        case .signIn:
            Button("Forgot password?") { changeMode(.resetPassword) }
            Button("Create an account") { changeMode(.createAccount) }
            Button("Continue as guest") {
                Task { await run { try await AuthService.shared.continueAsGuest() } }
            }
        case .resetPassword, .createAccount:
            if embedded {
                Button("Done") { dismiss() }
            } else {
                Button("Back to sign in") { changeMode(.signIn) }
            }
        case .linkGuest:
            Button("Cancel") { dismiss() }
        }
    }

    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func changeMode(_ next: Mode) {
        mode = next
        password = ""
        errorMessage = nil
        successMessage = nil
    }

    private func submit() async {
        let email = cleanEmail
        let password = password
        let providedUsername = registrationUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .createAccount, !providedUsername.isEmpty, UsernameService.normalized(providedUsername) == nil {
            errorMessage = "Use 3–24 letters, numbers, or underscores for your username."
            return
        }
        await run {
            switch mode {
            case .signIn:
                if email.contains("@"), !email.hasPrefix("@") {
                    try await AuthService.shared.signIn(email: email, password: password)
                } else {
                    try await UsernameService.signIn(username: email, password: password)
                }
            case .createAccount:
                try await AuthService.shared.createAccount(email: email, password: password,
                                                         username: UsernameService.normalized(providedUsername))
            case .resetPassword:
                try await AuthService.shared.resetPassword(email: email)
                successMessage = "If an account uses this email, check your inbox for a reset link."
            case .linkGuest:
                try await AuthService.shared.addGuestLogin(email: email, password: password)
                dismiss()
            }
        }
    }

    private func run(_ operation: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        successMessage = nil
        defer { busy = false }
        do {
            try await operation()
        } catch {
            let code = AuthErrorCode(rawValue: (error as NSError).code)
            if mode == .signIn, [.wrongPassword, .userNotFound, .invalidCredential].contains(code) {
                errorMessage = "Those sign-in details didn’t match. Try again or reset your password."
            } else if mode == .linkGuest, [.emailAlreadyInUse, .credentialAlreadyInUse].contains(code) {
                errorMessage = "That email already belongs to another account. Use a different email to keep this profile."
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }
}
