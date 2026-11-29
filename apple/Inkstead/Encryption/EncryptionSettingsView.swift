// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Encrypted notes (SYN-23): the password, auto-lock and the
/// recovery code. It presents its own sheets, since the library's prompts
/// can't show over the settings sheet.
struct EncryptionSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    private enum Sheet: Identifiable {
        case setUp, unlock, recover, change, code(String)

        var id: String {
            switch self {
            case .setUp: "setUp"
            case .unlock: "unlock"
            case .recover: "recover"
            case .change: "change"
            case .code: "code"
            }
        }
    }

    @State private var sheet: Sheet?
    @State private var biometricsOn = false
    @State private var confirmsRemoveCode = false
    /// The notebook or folder whose encryption is about to go.
    @State private var removing: String?
    /// Flow 8 (enc-settings-off): notebooks and folders to encrypt right away.
    @State private var candidates: [LibraryEntry] = []
    /// The one asked about ("Encrypt this notebook?"), then the one that waits for the password.
    @State private var confirming: LibraryEntry?
    @State private var encryptAfterSetUp: LibraryEntry?
    @State private var error: String?

    private var info: EncryptionInfo { store.encryption }

    var body: some View {
        List {
            if !info.isSetUp {
                Section {
                    Text(verbatim: DeviceName.isPad
                        ? EL.tr("Encrypt notes, notebooks or folders with a password. They stay unreadable on this iPad, in backups and in cloud folders until you unlock them. PDFs and other files can't be encrypted yet.")
                        : EL.tr("Encrypt notes, notebooks or folders with a password. They stay unreadable on this iPhone, in backups and in cloud folders until you unlock them. PDFs and other files can't be encrypted yet."))
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                    // Flow 8 (enc-settings-off): the page's one action, prominent.
                    InkButton(EL.tr("Choose a password"), systemImage: "lock", variant: .primary) { sheet = .setUp }
                        .fixedSize()
                        .accessibilityIdentifier("encryption.choose")
                }
                if !candidates.isEmpty {
                    Section {
                        ForEach(candidates) { entry in
                            InkTapArea(inList: true) { confirming = entry } label: {
                                HStack {
                                    Label(entry.shownName, systemImage: entry.kind == .folder ? "folder" : "book.closed")
                                        .foregroundStyle(colors.onSurface)
                                    Spacer(minLength: Tokens.Spacing.s2)
                                    Image(systemName: "chevron.forward")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(colors.onSurfaceMuted)
                                        .accessibilityHidden(true)
                                }
                                .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("encryption.encryptNow")
                        }
                    } header: {
                        Text(verbatim: EL.tr("Or encrypt one now"))
                    } footer: {
                        Text(verbatim: EL.tr("Later, Encrypt is also in each notebook's and folder's menu."))
                    }
                }
            } else {
                Section(EL.tr("Status")) {
                    HStack {
                        Label(
                            info.isUnlocked ? EL.tr("Unlocked") : EL.tr("Locked"),
                            systemImage: info.isUnlocked ? "lock.open" : "lock.fill"
                        )
                        Spacer()
                        if info.isUnlocked {
                            InkButton(EL.tr("Lock now"), variant: .quiet) { store.lockEncryptionNow() }
                                .accessibilityIdentifier("encryption.lockNow")
                        } else {
                            InkButton(EL.tr("Unlock"), variant: .quiet) { sheet = .unlock }
                                .accessibilityIdentifier("encryption.unlock")
                        }
                    }
                }
                Section {
                    InkPicker(EL.tr("Lock after"), selection: Binding(
                        get: { AutoLock(rawValue: info.autoLockMinutes) ?? .fiveMinutes },
                        set: { choice in
                            run { try store.backend?.setEncryptionAutoLock(minutes: choice.rawValue) }
                        }
                    )) {
                        ForEach(AutoLock.allCases) { Text(verbatim: $0.title).tag($0) }
                    }
                    .accessibilityIdentifier("encryption.autoLock")
                    InkButton(EL.tr("Change password"), variant: .quiet) { sheet = .change }
                } footer: {
                    Text(verbatim: EL.tr("Encrypted notes lock again when you haven't used them for this long."))
                }
                Section {
                    InkToggle(EL.tr("Show titles of locked notebooks"), isOn: Binding(
                        get: { info.showLockedTitles },
                        set: { on in run { try store.backend?.setShowLockedTitles(on) } }
                    ))
                    .accessibilityIdentifier("encryption.showLockedTitles")
                } footer: {
                    Text(verbatim: EL.tr("Off: a locked notebook shows as “Locked notebook” in the library, Recent, search, tabs and the graph until it is opened. This applies on all your devices."))
                }
                if BiometricKey.kind != nil {
                    Section {
                        InkToggle(EL.tr("Unlock with \(BiometricKey.name)"), isOn: Binding(
                            get: { biometricsOn },
                            set: { on in Task { await setBiometrics(on) } }
                        ))
                        .disabled(!info.isUnlocked && !biometricsOn)
                        .accessibilityIdentifier("encryption.biometric")
                    } footer: {
                        Text(verbatim: info.isUnlocked || biometricsOn
                            ? EL.tr("Your password is still needed after a new face or fingerprint is added.")
                            : EL.tr("Unlock first to turn this on."))
                    }
                }
                Section {
                    HStack {
                        Text(verbatim: EL.tr("Recovery code"))
                        Spacer()
                        Text(verbatim: info.hasRecoveryCode ? EL.tr("On") : EL.tr("Off"))
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    InkButton(EL.tr("Make a new recovery code"), variant: .quiet) { newCode() }
                        .disabled(!info.isUnlocked)
                    if info.hasRecoveryCode {
                        InkButton(EL.tr("Remove recovery code"), variant: .quietDanger, role: .destructive) { confirmsRemoveCode = true }
                            .disabled(!info.isUnlocked)
                    }
                } header: {
                    Text(verbatim: EL.tr("Recovery code"))
                } footer: {
                    Text(verbatim: EL.tr("Without a recovery code, a forgotten password means the encrypted notes are lost."))
                }
                Section {
                    Text(verbatim: notesCount)
                    // Flow 8 (enc-settings, enc-remove): each notebook and
                    // folder, with Remove encryption behind a question.
                    ForEach(info.encryptedNotebooks, id: \.self) { path in
                        encryptedRow(path, folder: false)
                    }
                    ForEach(info.encryptedFolders, id: \.self) { path in
                        encryptedRow(path, folder: true)
                    }
                } header: {
                    Text(verbatim: EL.tr("Encrypted"))
                } footer: {
                    Text(verbatim: EL.tr("Other devices finish encrypting when they unlock."))
                }
            }
            if let error {
                Section { Text(verbatim: error).foregroundStyle(colors.danger) }
            }
        }
        .navigationTitle(Text(verbatim: EL.tr("Encrypted notes")))
        .onAppear {
            store.refreshEncryption()
            candidates = EncryptCandidates.pick((try? store.backend?.listFolder("", sort: SortSpec())) ?? [])
            if let id = store.backend?.encryptionLibraryID { biometricsOn = BiometricKey.isEnabled(libraryID: id) }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                if let backend = store.backend { content(sheet, backend: backend) }
            }
            .environment(store)
            .inkThemed()
        }
        .inkAlert(
            Text(verbatim: EL.tr("Remove the recovery code?")),
            isPresented: $confirmsRemoveCode,
            message: Text(verbatim: EL.tr("Without it, a forgotten password can't be recovered.")),
            actions: [
                InkAlertAction(Text(verbatim: EL.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: EL.tr("Remove recovery code")), role: .destructive) {
                    run { try store.backend?.removeEncryptionRecoveryCode() }
                },
            ]
        )
        .inkAlert(
            Text(verbatim: confirming?.kind == .folder ? EL.tr("Encrypt this folder?") : EL.tr("Encrypt this notebook?")),
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            message: Text(verbatim: (confirming?.kind == .folder
                ? EL.tr("Its notes and notebooks, and those you add later, are encrypted. PDFs and other files stay as they are.")
                : EL.tr("Its pages, images and recordings are encrypted.")) + " " + EL.tr("The first time, you choose one password for all encrypted notes.")),
            actions: [
                InkAlertAction(Text(verbatim: EL.tr("Cancel")), role: .cancel),
                // The dialog clears `confirming` before an action runs: keep the one it was drawn for.
                InkAlertAction(Text(verbatim: EL.tr("Encrypt"))) { [entry = confirming] in
                    encryptAfterSetUp = entry
                    // After the dialog has gone, so the sheet doesn't meet it on the way.
                    Task { @MainActor in sheet = .setUp }
                },
            ]
        )
        .inkAlert(
            Text(verbatim: EL.tr("Remove encryption from “\(removing.map { LibraryPath.lastComponent($0) } ?? "")”?")),
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            message: Text(verbatim: EL.tr("It is stored without encryption again: readable in Files and in backups.")),
            actions: [
                InkAlertAction(Text(verbatim: EL.tr("Cancel")), role: .cancel),
                InkAlertAction(Text(verbatim: EL.tr("Remove encryption")), role: .destructive) { [path = removing] in
                    if let path { removeEncryption(path) }
                },
            ]
        )
    }

    /// A notebook or folder that is encrypted, with Remove encryption.
    private func encryptedRow(_ path: String, folder: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Label(LibraryPath.lastComponent(path), systemImage: folder ? "folder" : "book.closed")
            Spacer(minLength: Tokens.Spacing.s2)
            InkButton(EL.tr("Remove encryption"), variant: .quietDanger, role: .destructive) { removing = path }
                .fixedSize()
                .disabled(!info.isUnlocked)
                .accessibilityIdentifier("encryption.remove")
        }
    }

    /// The core encrypts in place, as "Encrypt…" in the item's menu does.
    private func encrypt(_ entry: LibraryEntry) {
        guard let backend = store.backend else { return }
        let path = entry.path
        Task {
            do {
                _ = try await Task.detached { try backend.encrypt(path) }.value
                error = nil
                store.changed()
            } catch {
                self.error = EncryptionFailure(error).message
            }
            store.refreshEncryption()
        }
    }

    /// The core decrypts in place; the library follows on its next change.
    private func removeEncryption(_ path: String) {
        guard let backend = store.backend else { return }
        Task {
            do {
                _ = try await Task.detached { try backend.decrypt(path) }.value
                error = nil
                store.changed()
            } catch {
                self.error = EncryptionFailure(error).message
            }
            store.refreshEncryption()
        }
    }

    private var notebooksCount: String {
        let n = info.encryptedNotebooks.count
        return n == 1 ? EL.tr("1 notebook") : EL.tr("\(n) notebooks")
    }

    private var notesCount: String {
        let n = info.encryptedNotes.count
        return n == 1 ? EL.tr("1 note") : EL.tr("\(n) notes")
    }

    @ViewBuilder
    private func content(_ sheet: Sheet, backend: LibraryBackend) -> some View {
        switch sheet {
        case .setUp:
            PasswordSetupView(backend: backend, actionTitle: EL.tr("Save"), busyTitle: EL.tr("Saving…")) { code in
                store.refreshEncryption()
                // The notebook or folder chosen on this page, now that there is a password.
                if let entry = encryptAfterSetUp {
                    encryptAfterSetUp = nil
                    encrypt(entry)
                }
                self.sheet = code.map { .code($0) }
            } onCancel: {
                encryptAfterSetUp = nil
                self.sheet = nil
            }
        case .code(let code):
            EncryptionRecoveryCodeView(code: code) {
                self.sheet = nil
                store.refreshEncryption()
            }
        case .unlock:
            EncryptionUnlockScreen(backend: backend, hasRecoveryCode: info.hasRecoveryCode) {
                self.sheet = nil
                store.refreshEncryption()
            } onForgot: {
                self.sheet = .recover
            } onCancel: {
                self.sheet = nil
            }
        case .recover:
            RecoverPasswordView(backend: backend) {
                self.sheet = nil
                store.refreshEncryption()
            } onCancel: {
                self.sheet = nil
            }
        case .change:
            ChangePasswordView(backend: backend) { store.refreshEncryption() }
        }
    }

    private func newCode() {
        guard let backend = store.backend else { return }
        Task {
            do {
                let code = try await Task.detached { try backend.newEncryptionRecoveryCode() }.value
                store.refreshEncryption()
                sheet = .code(code)
            } catch {
                self.error = EncryptionFailure(error).message
            }
        }
    }

    /// Keeps the key behind Face ID, or forgets it. Turning it on needs the
    /// library unlocked, since the core gives the key out only then.
    private func setBiometrics(_ on: Bool) async {
        guard let backend = store.backend else { return }
        let id = backend.encryptionLibraryID
        if !on {
            BiometricKey.remove(libraryID: id)
            biometricsOn = false
            return
        }
        do {
            let key = try backend.encryptionKey()
            biometricsOn = await BiometricKey.save(key, libraryID: id, reason: EL.tr("Unlock encrypted notes"))
            error = biometricsOn ? nil : EL.tr("\(BiometricKey.name) could not be turned on.")
        } catch {
            self.error = EncryptionFailure(error).message
        }
    }

    private func run(_ body: () throws -> Void) {
        do {
            try body()
            error = nil
        } catch {
            self.error = EncryptionFailure(error).message
        }
        store.refreshEncryption()
    }
}

extension EncryptionInfo {
    /// The value next to the settings row.
    var summary: String {
        guard isSetUp else { return EL.tr("Not set up") }
        return isUnlocked ? EL.tr("Unlocked") : EL.tr("Locked")
    }
}

/// The notebooks and folders the setup page offers to encrypt right away
/// (flow 8, enc-settings-off): at the library's top level, not yet
/// encrypted, folders and notebooks only, at most `limit`.
enum EncryptCandidates {
    static func pick(_ entries: [LibraryEntry], limit: Int = 5) -> [LibraryEntry] {
        Array(entries.filter { ($0.kind == .notebook || $0.kind == .folder) && !$0.encrypted }.prefix(limit))
    }
}
