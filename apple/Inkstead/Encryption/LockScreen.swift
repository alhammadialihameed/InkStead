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
    @ScaledMetric(relativeTo: .title) private var tile: CGFloat = 72

    /// Lumen (LumenFlags.settings for the app lock, LumenFlags.extras for encrypted notes): the lock tile
    /// (design/elements/app-lock.json, Lock tile). Only the picture changes; the field, the check and what shows are
    /// the same.
    private var lumen: Bool { LumenFlags.shared.settings || LumenExtras.isOn }

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            if lumen {
                let shape = RoundedRectangle(cornerRadius: tile * 21 / 76, style: .continuous)
                Image(systemName: "lock.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(AppLockTokens.icon(colors))
                    .frame(width: tile, height: tile)
                    .background(shape.fill(AppLockTokens.tile(colors)))
                    .overlay(shape.strokeBorder(AppLockTokens.tileEdge(colors), lineWidth: 1))
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "lock.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(colors.accent)
                    .frame(width: 72, height: 72)
                    .background(Circle().fill(colors.accentContainer))
                    .accessibilityHidden(true)
            }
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
            // The error shows under the field as its own line ("lock.error"), so the field isn't given it twice.
            InkTextField(Text(verbatim: EL.tr("Password")), text: $password, kind: .password, leftToRight: true, focus: $focused)
                .textContentType(.password)
                .submitLabel(.go)
                .onSubmit(submit)
                .accessibilityIdentifier("lock.password")
            if let error {
                Text(verbatim: error)
                    .font(.footnote)
                    .foregroundStyle(colors.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("lock.error")
            }
            InkButton(variant: .primary, action: submit) {
                HStack(spacing: Tokens.Spacing.s2) {
                    if isBusy { ProgressView().tint(colors.onAccent) }
                    Text(verbatim: isBusy ? EL.tr("Unlocking…") : EL.tr("Unlock"))
                }
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            }
            .tint(colors.accent)
            .disabled(password.isEmpty || isBusy)
            .accessibilityIdentifier("lock.unlock")
            footer()
            if let onCancel {
                InkButton(EL.tr("Cancel"), variant: .quiet, action: onCancel)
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
