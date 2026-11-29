// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// A strength bar with its label under a new password.
struct PasswordStrengthBar: View {
    let strength: PasswordStrength
    let isEmpty: Bool

    @Environment(\.inkColors) private var colors

    private var tint: Color {
        switch strength {
        case .veryWeak, .weak: colors.danger
        case .fair: colors.warning
        case .good, .strong: colors.success
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            HStack(spacing: Tokens.Spacing.s1) {
                ForEach(0..<4, id: \.self) { i in
                    Capsule()
                        .fill(!isEmpty && i < max(strength.rawValue, 1) ? tint : colors.outline)
                        .frame(height: 4)
                }
            }
            if !isEmpty {
                Text(verbatim: strength.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: isEmpty ? "" : strength.title))
        .accessibilityIdentifier("encryption.strength")
    }
}

/// The new-password fields with the strength bar and the checks shared by
/// choosing, changing and recovering a password.
struct NewPasswordFields: View {
    @Binding var password: String
    @Binding var repeated: String
    let strength: PasswordStrength
    var newLabel = EL.tr("Password")
    var repeatLabel = EL.tr("Repeat password")

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTextField(Text(verbatim: newLabel), text: $password, kind: .password, leftToRight: true)
            .textContentType(.newPassword)
            .accessibilityIdentifier("encryption.password")
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            PasswordStrengthBar(strength: strength, isEmpty: password.isEmpty)
            if !password.isEmpty && !strength.isEnough {
                Text(verbatim: EL.tr("Choose a longer password, or a few unrelated words."))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        InkTextField(Text(verbatim: repeatLabel), text: $repeated, kind: .password, leftToRight: true)
            .textContentType(.newPassword)
            .accessibilityIdentifier("encryption.repeat")
        if !repeated.isEmpty && repeated != password {
            Text(verbatim: EL.tr("The passwords don't match."))
                .font(.caption)
                .foregroundStyle(colors.danger)
        }
    }

    static func isReady(_ password: String, _ repeated: String, _ strength: PasswordStrength) -> Bool {
        !password.isEmpty && password == repeated && strength.isEnough
    }
}

/// "Choose a password": the first password of the library, from the item
/// menu (button "Encrypt") or from the settings (button "Save").
struct PasswordSetupView: View {
    let backend: EncryptionBackend
    /// "Encrypt" when it came from the menu, "Save" from the settings.
    let actionTitle: String
    let busyTitle: String
    /// Called with the recovery code, if one was made.
    let onDone: (String?) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var password = ""
    @State private var repeated = ""
    @State private var makeRecoveryCode = false
    @State private var isBusy = false
    @State private var error: String?

    private var strength: PasswordStrength { PasswordStrength(score: backend.passwordStrength(password)) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NewPasswordFields(password: $password, repeated: $repeated, strength: strength)
                } header: {
                    Text(verbatim: EL.tr("One password protects all your encrypted notes in this library."))
                        .textCase(nil)
                }
                Section {
                    InkToggle(EL.tr("Make a recovery code"), isOn: $makeRecoveryCode)
                        .accessibilityIdentifier("encryption.recoveryToggle")
                } footer: {
                    Text(verbatim: EL.tr("If you forget your password, the recovery code is the only way back in."))
                }
                Section {
                    Label {
                        Text(verbatim: EL.tr("If you forget this password, your encrypted notes can't be opened. Not by you, and not by us."))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                    }
                    .foregroundStyle(colors.warning)
                    .font(.subheadline)
                    if let error {
                        Text(verbatim: error).foregroundStyle(colors.danger).font(.footnote)
                    }
                }
            }
            .navigationTitle(Text(verbatim: EL.tr("Choose a password")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(EL.tr("Cancel"), action: onCancel).disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: save) {
                        if isBusy {
                            HStack(spacing: Tokens.Spacing.s2) {
                                ProgressView()
                                Text(verbatim: busyTitle)
                            }
                        } else {
                            Text(verbatim: actionTitle)
                        }
                    }
                    .disabled(!NewPasswordFields.isReady(password, repeated, strength) || isBusy)
                    .accessibilityIdentifier("encryption.save")
                }
            }
        }
        .interactiveDismissDisabled(isBusy)
    }

    private func save() {
        isBusy = true
        error = nil
        let backend = backend, password = password, recovery = makeRecoveryCode
        Task {
            do {
                let code = try await Task.detached { try backend.setUpEncryption(password: password, recoveryCode: recovery) }.value
                onDone(code)
            } catch {
                self.error = EncryptionFailure(error).message
            }
            isBusy = false
        }
    }
}

/// "Your recovery code" for encrypted notes, shown once after it was made.
struct EncryptionRecoveryCodeView: View {
    let code: String
    let onDone: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var copied = false

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "key.fill")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 64, height: 64)
                .background(Circle().fill(colors.accentContainer))
            Text(verbatim: EL.tr("Your recovery code"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Text(verbatim: code)
                .font(.system(.title2, design: .monospaced).weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .padding(Tokens.Spacing.s4)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                .accessibilityIdentifier("encryption.recoveryCode")
            Text(verbatim: EL.tr("Write it down or keep it in a password manager. Anyone who has it can open your encrypted notes."))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
            HStack(spacing: Tokens.Spacing.s3) {
                InkButton(variant: .secondary) {
                    UIPasteboard.general.string = code
                    copied = true
                } label: {
                    Label(copied ? EL.tr("Copied") : EL.tr("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                }
                InkButton(variant: .primary, action: onDone) {
                    Text(verbatim: EL.tr("Done"))
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                }
                .tint(colors.accent)
                .accessibilityIdentifier("encryption.recoveryDone")
            }
        }
        .padding(Tokens.Spacing.s8)
        .frame(maxWidth: 480)
        .interactiveDismissDisabled()
    }
}

/// "Forgot your password?": the recovery code and a new password.
struct RecoverPasswordView: View {
    let backend: EncryptionBackend
    let onDone: () -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var code = ""
    @State private var password = ""
    @State private var repeated = ""
    @State private var isBusy = false
    @State private var error: String?

    private var strength: PasswordStrength { PasswordStrength(score: backend.passwordStrength(password)) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkTextField(Text(verbatim: EL.tr("Recovery code")), text: $code, leftToRight: true)
                        .font(.system(.body, design: .monospaced))
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("encryption.code")
                }
                Section {
                    NewPasswordFields(
                        password: $password, repeated: $repeated, strength: strength,
                        newLabel: EL.tr("New password"), repeatLabel: EL.tr("Repeat new password")
                    )
                    if let error {
                        Text(verbatim: error).foregroundStyle(colors.danger).font(.footnote)
                    }
                }
            }
            .navigationTitle(Text(verbatim: EL.tr("Forgot your password?")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(EL.tr("Cancel"), action: onCancel).disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(isBusy ? EL.tr("Unlocking…") : EL.tr("Unlock and set password"), action: recover)
                        .disabled(code.isEmpty || !NewPasswordFields.isReady(password, repeated, strength) || isBusy)
                }
            }
        }
    }

    private func recover() {
        isBusy = true
        error = nil
        let backend = backend, code = code, password = password
        Task {
            do {
                try await Task.detached { try backend.recoverEncryption(code: code, newPassword: password) }.value
                onDone()
            } catch {
                let failure = EncryptionFailure(error)
                self.error = failure == .wrongPassword ? EL.tr("That recovery code doesn't fit. Check it and try again.") : failure.message
            }
            isBusy = false
        }
    }
}

/// "Change password".
struct ChangePasswordView: View {
    let backend: EncryptionBackend
    let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var current = ""
    @State private var password = ""
    @State private var repeated = ""
    @State private var isBusy = false
    @State private var error: String?

    private var strength: PasswordStrength { PasswordStrength(score: backend.passwordStrength(password)) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkTextField(Text(verbatim: EL.tr("Current password")), text: $current, kind: .password, leftToRight: true)
                        .textContentType(.password)
                }
                Section {
                    NewPasswordFields(
                        password: $password, repeated: $repeated, strength: strength,
                        newLabel: EL.tr("New password"), repeatLabel: EL.tr("Repeat new password")
                    )
                    if let error {
                        Text(verbatim: error).foregroundStyle(colors.danger).font(.footnote)
                    }
                }
            }
            .navigationTitle(Text(verbatim: EL.tr("Change password")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(EL.tr("Cancel")) { dismiss() }.disabled(isBusy)
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(isBusy ? EL.tr("Saving…") : EL.tr("Change"), action: change)
                        .disabled(current.isEmpty || !NewPasswordFields.isReady(password, repeated, strength) || isBusy)
                }
            }
        }
    }

    private func change() {
        isBusy = true
        error = nil
        let backend = backend, current = current, password = password
        Task {
            do {
                try await Task.detached { try backend.changeEncryptionPassword(old: current, new: password) }.value
                onDone()
                dismiss()
            } catch {
                self.error = EncryptionFailure(error).message
            }
            isBusy = false
        }
    }
}
