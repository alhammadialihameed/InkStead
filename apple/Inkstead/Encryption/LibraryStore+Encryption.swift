// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Something to do with an item once the library is unlocked or the
/// person confirmed.
enum EncryptionAction: Identifiable, Equatable {
    case open(LibraryEntry)
    case encrypt(LibraryEntry)
    case decrypt(LibraryEntry)
    /// M9: lock a notebook, and remove its lock (PAG-25).
    case lock(LibraryEntry)
    case removeLock(LibraryEntry)

    var id: String {
        switch self {
        case .open(let e): "open:\(e.path)"
        case .encrypt(let e): "encrypt:\(e.path)"
        case .decrypt(let e): "decrypt:\(e.path)"
        case .lock(let e): "lock:\(e.path)"
        case .removeLock(let e): "removeLock:\(e.path)"
        }
    }

    var entry: LibraryEntry {
        switch self {
        case .open(let e), .encrypt(let e), .decrypt(let e), .lock(let e), .removeLock(let e): e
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

/// Which lock entry the item menu offers (M9): "Lock notebook" or "Remove lock".
enum NotebookLockMenu: Equatable {
    case none, lock, removeLock

    static func entry(for item: LibraryEntry) -> NotebookLockMenu {
        guard item.kind == .notebook else { return .none }
        return item.locked ? .removeLock : .lock
    }
}

/// Which encryption entries the item menu offers for an item.
enum EncryptionMenu: Equatable {
    case none, encrypt, decrypt

    static func entry(for item: LibraryEntry) -> EncryptionMenu {
        switch item.kind {
        case .note where item.path.lowercased().hasSuffix(".md") || item.encrypted:
            item.encrypted ? .decrypt : .encrypt
        case .notebook where item.locked:
            // A locked notebook loses its encryption with its lock.
            .none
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
    /// A tab's title: "Locked notebook" while the core hides the title of
    /// that locked notebook (PAG-25).
    func tabTitle(_ tab: OpenTab) -> String {
        _ = revision
        let isNotebook = if case .notebook = tab.item { true } else { false }
        let locked = isNotebook && encryption.lockedNotebooks.contains(tab.path)
        let entry = locked ? try? backend?.item(tab.path) : nil
        return Self.tabTitle(tab.title, lockedNotebook: locked, titleHidden: entry.map(\.titleHidden))
    }

    /// Only a locked notebook hides its title, as the core decides (`titleHidden`); encrypted notes and password
    /// PDFs show the file name. A locked notebook that can't be read says "Locked notebook": a title never shows
    /// because a check failed.
    static func tabTitle(_ title: String, lockedNotebook: Bool, titleHidden: Bool?) -> String {
        guard lockedNotebook else { return title }
        return titleHidden == false ? title : EL.tr("Locked notebook")
    }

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
        } else if case .notebook = presented, let path = presentedPath,
                  encryption.lockedNotebooks.contains(path), backend.notebookAccess(path) != .open {
            // M9: its lock came back ("Lock now", or not used for a while).
            closePresented()
            show(EL.tr("Notebook locked"))
        }
        changed()
    }

    /// Called every 30 seconds while the app is in front, and when it comes
    /// or goes; the core decides whether the auto-lock time has passed.
    func lockEncryptionIfIdle(inBackground: Bool) {
        // A failed lock can leave sealed edits in memory. The core retries
        // their persistence on each idle check, even while locked.
        guard let backend else { return }
        do {
            if try backend.lockEncryptionIfIdle(inBackground: inBackground) { refreshEncryption() }
        } catch {
            // The core can still drop the keys after a save fails.
            refreshEncryption()
            errorMessage = EncryptionFailure(error).message
        }
    }

    func lockEncryptionNow() {
        guard let backend else { return }
        do {
            try backend.lockEncryption()
            refreshEncryption()
            if encryption.isSetUp && !encryption.isUnlocked {
                Announcer.say(AL.tr("Encrypted notes locked"), important: true)
            }
        } catch {
            refreshEncryption()
            errorMessage = EncryptionFailure(error).message
        }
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

    /// Asks for Face ID or the passcode, then opens a locked notebook (M9).
    func authenticateThenOpen(
        _ entry: LibraryEntry, line: Int?, from origin: String?, pageID: String?, searchBoxes: [CGRect]
    ) {
        guard let backend else { return }
        Task {
            // The system's sheet shows the reason before anyone is checked: no hidden title in it.
            let name = encryption.showLockedTitles ? entry.name : EL.tr("Locked notebook")
            guard await SystemAuth.check(reason: EL.tr("Open “\(name)”")) else { return }
            do {
                try backend.grantNotebook(entry.path)
            } catch {
                encryptionPrompt = .unlock(then: .open(entry))
                return
            }
            changed()
            open(entry, line: line, from: origin, pageID: pageID, searchBoxes: searchBoxes)
        }
    }

    /// "Lock notebook" in the item menu.
    func requestLock(_ entry: LibraryEntry) {
        guard let backend else { return }
        let info = backend.encryptionInfo()
        if !info.isSetUp {
            encryptionPrompt = .setUp(then: .lock(entry))
        } else if !info.isUnlocked {
            encryptionPrompt = .unlock(then: .lock(entry))
        } else {
            encryptionConfirm = .lock(entry)
        }
    }

    /// "Remove lock" in the item menu: Face ID or the passcode first.
    func requestRemoveLock(_ entry: LibraryEntry) {
        guard let backend else { return }
        switch backend.notebookAccess(entry.path) {
        case .unlock:
            encryptionPrompt = .unlock(then: .removeLock(entry))
        case .authenticate:
            Task {
                guard await SystemAuth.check(reason: EL.tr("Remove the lock of “\(entry.name)”")) else { return }
                try? backend.grantNotebook(entry.path)
                encryptionConfirm = .removeLock(entry)
            }
        case .open:
            encryptionConfirm = .removeLock(entry)
        }
    }

    /// "Lock now" in a locked notebook: it closes, and asks again next time.
    func lockNotebooksNow() {
        try? backend?.lockNotebooks()
        Announcer.say(AL.tr("Notebook locked"), important: true)
    }

    /// Goes on with what waited for a password.
    func continueEncryption(_ action: EncryptionAction?) {
        refreshEncryption()
        guard let action else { return }
        switch action {
        case .open(let entry):
            // The password was just typed: a locked notebook doesn't ask again.
            if entry.locked { try? backend?.grantNotebook(entry.path) }
            open(path: entry.path)
        case .lock:
            encryptionConfirm = action
        case .removeLock(let entry):
            try? backend?.grantNotebook(entry.path)
            encryptionConfirm = action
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
                case .lock:
                    _ = try await Task.detached { try backend.lockNotebook(entry.path) }.value
                    show(EL.tr("Notebook locked"))
                case .removeLock:
                    _ = try await Task.detached { try backend.removeNotebookLock(entry.path) }.value
                    show(EL.tr("Lock removed"))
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

/// Which of the password-screen hosts presents: the shell, or the screen covering it (the open items). A sheet
/// can't be presented under a full-screen cover, so the shell's host asked in vain while an item was open, and a
/// locked tab showed only its Unlock button (train 5, `locked`).
enum EncryptionPromptHost {
    static func presents(isCovering: Bool, coveringScreens: Int) -> Bool {
        isCovering == (coveringScreens > 0)
    }
}

/// The library's password screens and confirmations.
private struct EncryptionPrompts: ViewModifier {
    @Bindable var store: LibraryStore
    let isCovering: Bool

    @Environment(\.inkColors) private var colors

    private var isOnTop: Bool {
        EncryptionPromptHost.presents(isCovering: isCovering, coveringScreens: store.coveringScreens)
    }

    private var prompt: Binding<EncryptionPrompt?> {
        Binding(get: { isOnTop ? store.encryptionPrompt : nil }, set: { store.encryptionPrompt = $0 })
    }

    private var confirms: Bool { isOnTop && store.encryptionConfirm != nil }

    func body(content: Content) -> some View {
        content
            // `-extras.unlockPreview` (Debug builds only, TestSwitches): the encrypted notes' lock screen once at start,
            // for the review pictures of LumenFlags.extras. It opens nothing: without the password nothing unlocks.
            .task {
                if TestSwitches.has("-extras.unlockPreview"), store.encryptionPrompt == nil {
                    store.encryptionPrompt = .unlock(then: nil)
                }
            }
            .sheet(item: prompt) { prompt in
                Group {
                    if let backend = store.backend {
                        sheet(prompt, backend: backend)
                    }
                }
                .inkThemed()
            }
            .inkAlert(
                Text(verbatim: confirmTitle),
                isPresented: Binding(get: { confirms }, set: { if !$0 { store.encryptionConfirm = nil } }),
                message: store.encryptionConfirm.map { Text(verbatim: confirmMessage($0)) },
                actions: store.encryptionConfirm.map(confirmActions) ?? []
            )
    }

    private var confirmTitle: String {
        switch store.encryptionConfirm {
        case .decrypt: EL.tr("Remove encryption?")
        case .lock: EL.tr("Lock this notebook?")
        case .removeLock: EL.tr("Remove the lock?")
        case .encrypt(let entry) where entry.kind == .notebook: EL.tr("Encrypt this notebook?")
        default: EL.tr("Encrypt this folder?")
        }
    }

    /// Cancel and the action. The dialog clears `encryptionConfirm` (its isPresented) before an action runs, so each
    /// action keeps the one it was drawn for.
    private func confirmActions(_ action: EncryptionAction) -> [InkAlertAction] {
        let perform: () -> Void = { store.perform(action) }
        let confirm: InkAlertAction = switch action {
        case .decrypt: InkAlertAction(Text(verbatim: EL.tr("Remove encryption")), role: .destructive, action: perform)
        case .lock: InkAlertAction(Text(verbatim: EL.tr("Lock")), action: perform)
        case .removeLock: InkAlertAction(Text(verbatim: EL.tr("Remove lock")), role: .destructive, action: perform)
        default: InkAlertAction(Text(verbatim: EL.tr("Encrypt")), action: perform)
        }
        return [InkAlertAction(Text(verbatim: EL.tr("Cancel")), role: .cancel), confirm]
    }

    private func confirmMessage(_ action: EncryptionAction) -> String {
        switch action {
        case .lock:
            EL.tr("It is encrypted, and opening it asks for \(BiometricKey.name) or your passcode each time, also on your other devices. If you forget the password and have no recovery code, it can't be opened.")
        case .removeLock:
            EL.tr("The notebook is stored as plain files again.")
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
                InkButton(variant: .quiet) {
                    Task { await unlockWithBiometrics() }
                } label: {
                    Label(EL.tr("Use \(BiometricKey.name)"), systemImage: BiometricKey.kind == .touchID ? "touchid" : "faceid")
                }
                .accessibilityIdentifier("lock.biometric")
            }
            if let notice {
                Text(verbatim: notice)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(.center)
            }
            if hasRecoveryCode {
                InkButton(EL.tr("Forgot your password?"), variant: .quiet, action: onForgot)
                    .accessibilityIdentifier("lock.forgot")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Lumen (LumenFlags.extras, board `unlock`): the grouped canvas behind the lock tile and the field.
        .background {
            if LumenExtras.isOn {
                // The focused field shortens the content when the keyboard appears.
                colors.surfaceGrouped.ignoresSafeArea()
            } else {
                colors.surface
            }
        }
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
    /// `isCovering` for a cover over the shell (the open items); only the screen on top asks.
    func encryptionPrompts(_ store: LibraryStore, isCovering: Bool = false) -> some View {
        modifier(EncryptionPrompts(store: store, isCovering: isCovering))
    }
}
