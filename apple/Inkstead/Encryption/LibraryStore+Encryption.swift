// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Something to do with an item once the library is unlocked or the
/// person confirmed.
enum EncryptionAction: Identifiable, Equatable {
    case open(LibraryEntry)
    case encrypt(LibraryEntry)
    case decrypt(LibraryEntry)

    var id: String {
        switch self {
        case .open(let e): "open:\(e.path)"
        case .encrypt(let e): "encrypt:\(e.path)"
        case .decrypt(let e): "decrypt:\(e.path)"
        }
    }

    var entry: LibraryEntry {
        switch self {
        case .open(let e), .encrypt(let e), .decrypt(let e): e
        }
    }
}

/// The password screens the library shows.
enum EncryptionPrompt: Identifiable, Equatable {
    /// Choose the library's password, then go on.
    case setUp(then: EncryptionAction?)
    case unlock(then: EncryptionAction?)
    /// The recovery code and a new password.
    case recover(then: EncryptionAction?)
    /// A recovery code that was just made, shown once.
    case recoveryCode(String, then: EncryptionAction?)

    var id: String {
        switch self {
        case .setUp: "setUp"
        case .unlock: "unlock"
        case .recover: "recover"
        case .recoveryCode: "recoveryCode"
        }
    }
}

/// Which encryption entries the item menu offers for an item.
enum EncryptionMenu: Equatable {
    case none, encrypt, decrypt

    static func entry(for item: LibraryEntry) -> EncryptionMenu {
        switch item.kind {
        case .note where item.path.lowercased().hasSuffix(".md") || item.encrypted:
            item.encrypted ? .decrypt : .encrypt
        case .notebook:
            item.encrypted ? .decrypt : .encrypt
        case .folder where !item.path.isEmpty:
            item.encrypted ? .decrypt : .encrypt
        default:
            .none
        }
    }
}

extension LibraryStore {
    func refreshEncryption() {
        guard let backend else { return }
        let wasUnlocked = encryption.isUnlocked
        encryption = backend.encryptionInfo()
        if wasUnlocked && !encryption.isUnlocked {
            // An encrypted note or notebook can't stay on screen once locked.
            if case .note(let path, _) = presented, path.lowercased().hasSuffix(".md.age") {
                closePresented()
            } else if case .notebook = presented, let path = presentedPath,
                      encryption.encryptedNotebooks.contains(path) {
                closePresented()
            }
            show(EL.tr("Encrypted notes locked"))
        }
        changed()
    }

    /// Called every 30 seconds while the app is in front, and when it comes
    /// or goes; the core decides whether the auto-lock time has passed.
    func lockEncryptionIfIdle(inBackground: Bool) {
        guard let backend, encryption.isUnlocked else { return }
        _ = try? backend.lockEncryptionIfIdle(inBackground: inBackground)
    }

    func lockEncryptionNow() {
        try? backend?.lockEncryption()
    }

    /// "Encrypt…" in the item menu.
    func requestEncrypt(_ entry: LibraryEntry) {
        guard let backend else { return }
        let info = backend.encryptionInfo()
        if !info.isSetUp {
            encryptionPrompt = .setUp(then: .encrypt(entry))
        } else if !info.isUnlocked {
            encryptionPrompt = .unlock(then: .encrypt(entry))
        } else if entry.kind == .folder || entry.kind == .notebook {
            encryptionConfirm = .encrypt(entry)
        } else {
            perform(.encrypt(entry))
        }
    }

    /// "Remove encryption" in the item menu.
    func requestDecrypt(_ entry: LibraryEntry) {
        guard let backend else { return }
        if !backend.encryptionInfo().isUnlocked {
            encryptionPrompt = .unlock(then: .decrypt(entry))
        } else {
            encryptionConfirm = .decrypt(entry)
        }
    }

    /// Goes on with what waited for a password.
    func continueEncryption(_ action: EncryptionAction?) {
        refreshEncryption()
        guard let action else { return }
        switch action {
        case .open(let entry):
            open(path: entry.path)
        case .encrypt(let entry) where entry.kind == .folder || entry.kind == .notebook:
            encryptionConfirm = action
        case .encrypt:
            perform(action)
        case .decrypt:
            encryptionConfirm = action
        }
    }

    /// Encrypts or decrypts off the main thread, then reports.
    func perform(_ action: EncryptionAction) {
        guard let backend else { return }
        let entry = action.entry
        Task {
            do {
                switch action {
                case .encrypt:
                    _ = try await Task.detached { try backend.encrypt(entry.path) }.value
                    show(EL.tr("Encrypted"))
                case .decrypt:
                    _ = try await Task.detached { try backend.decrypt(entry.path) }.value
                    show(EL.tr("Encryption removed"))
                case .open:
                    break
                }
            } catch {
                let failure = EncryptionFailure(error)
                if failure == .locked {
                    encryptionPrompt = .unlock(then: action)
                } else {
                    errorMessage = failure.message
                }
            }
            refreshEncryption()
        }
    }
}

/// The library's password screens and confirmations.
private struct EncryptionPrompts: ViewModifier {
    @Bindable var store: LibraryStore

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        content
            .sheet(item: $store.encryptionPrompt) { prompt in
                Group {
                    if let backend = store.backend {
                        sheet(prompt, backend: backend)
                    }
                }
                .inkThemed()
            }
            .alert(
                Text(verbatim: confirmTitle),
                isPresented: Binding(get: { store.encryptionConfirm != nil }, set: { if !$0 { store.encryptionConfirm = nil } }),
                presenting: store.encryptionConfirm
            ) { action in
                if case .decrypt = action {
                    Button(EL.tr("Remove encryption"), role: .destructive) { store.perform(action) }
                } else {
                    Button(EL.tr("Encrypt")) { store.perform(action) }
                }
                Button(EL.tr("Cancel"), role: .cancel) {}
            } message: { action in
                Text(verbatim: confirmMessage(action))
            }
    }

    private var confirmTitle: String {
        switch store.encryptionConfirm {
        case .decrypt: EL.tr("Remove encryption?")
        case .encrypt(let entry) where entry.kind == .notebook: EL.tr("Encrypt this notebook?")
        default: EL.tr("Encrypt this folder?")
        }
    }

    private func confirmMessage(_ action: EncryptionAction) -> String {
        switch action {
        case .decrypt(let entry) where entry.kind == .folder:
            EL.tr("The notes in this folder are stored as plain text again.")
        case .decrypt(let entry) where entry.kind == .notebook:
            EL.tr("The notebook is stored without encryption again.")
        case .decrypt:
            EL.tr("The note is stored as plain text again.")
        case .encrypt(let entry) where entry.kind == .notebook:
            EL.tr("Its pages, images and recordings are encrypted.")
        default:
            EL.tr("Its notes and notebooks, and those you add later, are encrypted. PDFs and other files stay as they are.")
        }
    }

    @ViewBuilder
    private func sheet(_ prompt: EncryptionPrompt, backend: LibraryBackend) -> some View {
        switch prompt {
        case .setUp(let then):
            PasswordSetupView(
                backend: backend,
                actionTitle: then == nil ? EL.tr("Save") : EL.tr("Encrypt"),
                busyTitle: then == nil ? EL.tr("Saving…") : EL.tr("Encrypting…")
            ) { code in
                if let code {
                    store.encryptionPrompt = .recoveryCode(code, then: then)
                } else {
                    store.encryptionPrompt = nil
                    store.continueEncryption(then)
                }
            } onCancel: {
                store.encryptionPrompt = nil
            }
        case .recoveryCode(let code, let then):
            EncryptionRecoveryCodeView(code: code) {
                store.encryptionPrompt = nil
                store.continueEncryption(then)
            }
        case .unlock(let then):
            EncryptionUnlockScreen(backend: backend, hasRecoveryCode: store.encryption.hasRecoveryCode) {
                store.encryptionPrompt = nil
                store.continueEncryption(then)
            } onForgot: {
                store.encryptionPrompt = .recover(then: then)
            } onCancel: {
                store.encryptionPrompt = nil
            }
        case .recover(let then):
            RecoverPasswordView(backend: backend) {
                store.encryptionPrompt = nil
                store.continueEncryption(then)
            } onCancel: {
                store.encryptionPrompt = nil
            }
        }
    }
}

/// The lock screen for encrypted notes. With Face ID turned on for this
/// library it asks for a face first, and the password stays as the way back.
struct EncryptionUnlockScreen: View {
    let backend: EncryptionBackend
    let hasRecoveryCode: Bool
    let onUnlock: () -> Void
    let onForgot: () -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var usesBiometrics = false
    @State private var notice: String?
    @State private var asked = false

    var body: some View {
        let backend = backend
        LockScreen(
            title: EL.tr("Encrypted notes are locked"),
            message: EL.tr("Enter your password to open them."),
            unlock: { password in
                try await Task.detached { try backend.unlockEncryption(password: password) }.value
                await MainActor.run { onUnlock() }
            },
            failure: { EncryptionFailure($0).message },
            onCancel: onCancel
        ) {
            if usesBiometrics {
                Button {
                    Task { await unlockWithBiometrics() }
                } label: {
                    Label(EL.tr("Use \(BiometricKey.name)"), systemImage: BiometricKey.kind == .touchID ? "touchid" : "faceid")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .accessibilityIdentifier("lock.biometric")
            }
            if let notice {
                Text(verbatim: notice)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
            }
            if hasRecoveryCode {
                Button(EL.tr("Forgot your password?"), action: onForgot)
                    .font(.subheadline)
                    .foregroundStyle(colors.accent)
                    .accessibilityIdentifier("lock.forgot")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .task {
            usesBiometrics = BiometricKey.kind != nil && BiometricKey.isEnabled(libraryID: backend.encryptionLibraryID)
            // Ask once when the screen opens; the button asks again.
            if usesBiometrics && !asked {
                asked = true
                await unlockWithBiometrics()
            }
        }
    }

    private func unlockWithBiometrics() async {
        let backend = backend
        switch await BiometricKey.read(libraryID: backend.encryptionLibraryID, reason: EL.tr("Unlock encrypted notes")) {
        case .key(let key):
            do {
                try await Task.detached { try backend.unlockEncryption(key: key) }.value
                onUnlock()
            } catch {
                // The key no longer fits this library (it was set up again).
                BiometricKey.remove(libraryID: backend.encryptionLibraryID)
                usesBiometrics = false
                notice = EL.tr("\(BiometricKey.name) can no longer open your encrypted notes. Enter your password.")
            }
        case .cancelled:
            break
        case .invalidated:
            usesBiometrics = false
            notice = EL.tr("\(BiometricKey.name) can no longer open your encrypted notes. Enter your password.")
        }
    }
}

extension View {
    func encryptionPrompts(_ store: LibraryStore) -> some View {
        modifier(EncryptionPrompts(store: store))
    }
}
