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
    @State private var showsPassword = false
    @FocusState private var passwordFocus: PasswordField?
    private enum PasswordField { case secure, visible }
    @State private var registrationGamertag = ""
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        SpawneMark(size: embedded ? 52 : 64)
                        Text(mode.title)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                    }

                    if mode == .linkGuest {
                        Text("Add a login to keep your current profile, progress, and roles when you use another device.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if mode == .signIn || mode == .createAccount {
                    Picker("Account action", selection: Binding(get: { mode }, set: { changeMode($0) })) {
                        Text("Sign in").tag(Mode.signIn)
                        Text("Create account").tag(Mode.createAccount)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.large)
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Email address")
                        .font(.subheadline.weight(.semibold))
                    TextField("Email address", text: $email)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(PT.text.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))

                    if mode == .createAccount {
                        TextField("Gamertag (optional)", text: $registrationGamertag)
                            .textContentType(.username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(PT.text.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                        Text("Your gamertag is shown on your player card. Use your email to sign in and reset your password.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if mode != .resetPassword {
                        Text("Password").font(.subheadline.weight(.semibold))
                        passwordField

                        if mode == .signIn {
                            Button("Forgot password?") { changeMode(.resetPassword) }
                                .buttonStyle(.plain)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(PT.adaptive(Color(spawneHex: "CCBAFF"), light: PT.accent))
                                .frame(minHeight: 44)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }
                }
                .padding(16)
                .background(PT.text.opacity(0.05), in: RoundedRectangle(cornerRadius: 20))
                .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(PT.text.opacity(0.12)))

                if let errorMessage {
                    Text(errorMessage).font(.footnote).foregroundStyle(PT.danger)
                }
                if let successMessage {
                    Text(successMessage).font(.footnote).foregroundStyle(PT.success)
                }

                Button {
                    Task { await submit() }
                } label: {
                    Group {
                        if busy { ProgressView().tint(Color(spawneHex: "1A0D30")) }
                        else { Text(mode.buttonTitle).fontWeight(.semibold) }
                    }
                }
                .buttonStyle(SpawneAuthButtonStyle())
                .disabled(cleanEmail.isEmpty || (mode != .resetPassword && password.isEmpty))

                actions
            }
            .disabled(busy)
            .frame(maxWidth: 400)
            .padding(.horizontal, 28)
            .padding(.top, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background { SpawneAuthBackground() }
        .toolbar(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .foregroundStyle(PT.text)
        .interactiveDismissDisabled(busy)
    }

    private var passwordField: some View {
        HStack(spacing: 4) {
            Group {
                if showsPassword {
                    TextField("Password", text: $password)
                        .focused($passwordFocus, equals: .visible)
                } else {
                    SecureField("Password", text: $password)
                        .focused($passwordFocus, equals: .secure)
                }
            }
            .textContentType(mode == .signIn ? .password : .newPassword)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .padding(.leading, 14)

            Button {
                let hadFocus = passwordFocus != nil
                showsPassword.toggle()
                if hadFocus { passwordFocus = showsPassword ? .visible : .secure }
            } label: {
                Image(systemName: showsPassword ? "eye.slash" : "eye")
                    .frame(width: 44, height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(PT.text)
            .accessibilityLabel(showsPassword ? "Hide password" : "Show password")
        }
        .background(PT.text.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    @ViewBuilder
    private var actions: some View {
        switch mode {
        case .signIn:
            Button {
                Task { await run { try await AuthService.shared.continueAsGuest() } }
            } label: {
                Label("Continue as guest", systemImage: "person")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(PT.text.opacity(0.18)))
        case .resetPassword:
            if embedded {
                Button("Done") { dismiss() }.frame(minHeight: 44)
            } else {
                Button("Back to sign in") { changeMode(.signIn) }.frame(minHeight: 44)
            }
        case .createAccount:
            EmptyView()
        case .linkGuest:
            Button("Cancel") { dismiss() }
        }
    }

    private var cleanEmail: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func changeMode(_ next: Mode) {
        mode = next
        password = ""
        showsPassword = false
        passwordFocus = nil
        errorMessage = nil
        successMessage = nil
    }

    private func submit() async {
        showsPassword = false
        passwordFocus = nil
        let email = cleanEmail
        let password = password
        let providedGamertag = registrationGamertag.trimmingCharacters(in: .whitespacesAndNewlines)
        if mode == .createAccount, !providedGamertag.isEmpty, ProfileAndTournamentService.normalizedGamertag(providedGamertag) == nil {
            errorMessage = "Use 3–24 letters, numbers, or underscores for your gamertag."
            return
        }
        await run {
            switch mode {
            case .signIn:
                try await AuthService.shared.signIn(email: email, password: password)
            case .createAccount:
                try await AuthService.shared.createAccount(email: email, password: password,
                                                         gamertag: ProfileAndTournamentService.normalizedGamertag(providedGamertag))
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
