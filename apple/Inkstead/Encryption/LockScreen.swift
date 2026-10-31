// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// A lock screen: a lock in a circle, a title, a message and a password
/// field. Encrypted notes use it now (SYN-23); the app lock (M9, UI-26) is
/// meant to reuse it with its own texts and unlock call.
struct LockScreen<Footer: View>: View {
    let title: String
    let message: String
    /// Checks the password; throws to show `failure`. Runs off the main thread.
    let unlock: @Sendable (String) async throws -> Void
    var failure: (Error) -> String = { $0.userMessage }
    var onCancel: (() -> Void)?
    @ViewBuilder var footer: () -> Footer

    @Environment(\.inkColors) private var colors
    @State private var password = ""
    @State private var isBusy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "lock.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(colors.accentContainer))
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: message)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            SecureField(EL.tr("Password"), text: $password)
                .textContentType(.password)
                .focused($focused)
                .submitLabel(.go)
                .onSubmit(submit)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(height: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
                .overlay(
                    RoundedRectangle(cornerRadius: Tokens.Radius.m)
                        .strokeBorder(error == nil ? colors.outline : colors.danger, lineWidth: 1)
                )
                .accessibilityIdentifier("lock.password")
            if let error {
                Text(verbatim: error)
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("lock.error")
            }
            Button(action: submit) {
                HStack(spacing: Tokens.Spacing.s2) {
                    if isBusy { ProgressView().tint(colors.onAccent) }
                    Text(verbatim: isBusy ? EL.tr("Unlocking…") : EL.tr("Unlock"))
                }
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            }
            .buttonStyle(.borderedProminent)
            .tint(colors.accent)
            .disabled(password.isEmpty || isBusy)
            .accessibilityIdentifier("lock.unlock")
            footer()
            if let onCancel {
                Button(EL.tr("Cancel"), action: onCancel)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(Tokens.Spacing.s8)
        .frame(maxWidth: 400)
        .onAppear { focused = true }
    }

    private func submit() {
        guard !password.isEmpty, !isBusy else { return }
        isBusy = true
        error = nil
        let typed = password
        Task {
            do {
                try await unlock(typed)
            } catch {
                self.error = failure(error)
                password = ""
                focused = true
            }
            isBusy = false
        }
    }
}

extension LockScreen where Footer == EmptyView {
    init(
        title: String, message: String, unlock: @escaping @Sendable (String) async throws -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        self.init(title: title, message: message, unlock: unlock, onCancel: onCancel) { EmptyView() }
    }
}
