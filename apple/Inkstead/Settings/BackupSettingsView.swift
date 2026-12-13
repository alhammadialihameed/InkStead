// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UniformTypeIdentifiers

/// Settings › Backup (SYN-19, SYN-22): back up the library to Nextcloud
/// (Login Flow v2), another WebDAV server or a folder (iCloud Drive or one
/// picked in Files), by hand or on a schedule, and restore a backup as a new
/// library. The app password stays in the Keychain. With "Encrypt backup"
/// on, backups are encrypted with the password for encrypted notes (chosen
/// here first when there is none yet). Scheduled backups run in a background
/// task while the iPad charges (BackupScheduler).
struct BackupSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var config = BackupConfig()
    @State private var isConnecting = false
    @State private var message: String?
    @State private var confirmsDisconnect = false
    @State private var sheet: Sheet?
    @State private var picksFolder = false
    @State private var showsStorage = false
    /// Export the whole library (flow 8, export-library): the library's exporter.
    @State private var exchange = ExchangeController()

    /// Choosing the password for encrypted notes, then its recovery code.
    private enum Sheet: Identifiable {
        case setUp, code(String)

        var id: String {
            switch self {
            case .setUp: "setUp"
            case .code: "code"
            }
        }
    }

    private var scheduler: BackupScheduler { .shared }

    var body: some View {
        List {
            Group {
            if config.isSetUp {
                serverSection
                scheduleSection
                encryptSection
                if config.isFolder { folderSection }
                restoreSection
                storageSection
                exportSection
                disconnectSection
                // Flow 8: the core's default is a backup every day; encryption
                // stays as it is, so no backup becomes readable by accident.
                Section {
                } footer: {
                    RestoreDefaultsButton(group: .backup) { setFrequency(.daily) }
                }
            } else {
                noBackupSection
                introSection
                WebDavSignInForm(confirmTitle: "Connect", isBusy: isConnecting, error: message, onSignedIn: connect)
                folderSection
                storageSection
                exportSection
            }
            }
            // Lumen (LumenFlags.extras, board `backup`): every row on the raised surface over the grouped canvas.
            .lumenExtrasRows()
        }
        .lumenExtrasList()
        .background { ExchangeHost(controller: exchange) }
        .fileImporter(isPresented: $picksFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { choosePicked(url) }
        }
        // The group's name and its large title, as the other groups.
        .navigationTitle(Text(verbatim: SettingsGroup.backup.title))
        .onAppear(perform: reload)
        .onChange(of: scheduler.revision) { reload() }
        .onChange(of: store.revision) { reload() }
        // The Dialog element, destructive: Cancel first.
        .inkAlert(
            config.isFolder ? Text("Stop backing up to this folder?") : Text("Disconnect from the server?"),
            isPresented: $confirmsDisconnect,
            message: config.isFolder ? Text("The backups in it stay.") : Text("The backups on it stay."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(config.isFolder ? Text("Stop backing up") : Text("Disconnect"), role: .destructive, action: disconnect),
            ]
        )
        .sheet(isPresented: $showsStorage) {
            StorageSheet()
                .environment(store)
                .inkThemed()
        }
        .sheet(item: $sheet) { sheet in
            if let backend = store.backend {
                switch sheet {
                case .setUp:
                    PasswordSetupView(backend: backend, actionTitle: EL.tr("Save"), busyTitle: EL.tr("Saving…")) { code in
                        store.refreshEncryption()
                        setEncrypt(true)
                        self.sheet = code.map { .code($0) }
                    } onCancel: {
                        self.sheet = nil
                    }
                case .code(let code):
                    EncryptionRecoveryCodeView(code: code) {
                        self.sheet = nil
                        store.refreshEncryption()
                    }
                }
            }
        }
    }

    private func reload() {
        config = store.backend?.backupConfig() ?? BackupConfig()
    }

    // MARK: Not set up

    private var introSection: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Label {
                    Text("Back up to your own server")
                        .font(.headline)
                } icon: {
                    Image(systemName: "archivebox")
                        .foregroundStyle(colors.accent)
                }
                Text("Back up this library to your own WebDAV server or Nextcloud. Each backup is one .zip with your notes and their history.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .padding(.vertical, Tokens.Spacing.s2)
        }
    }

    private func connect(_ credentials: WebDavCredentials) {
        guard !isConnecting, let backend = store.backend else { return }
        isConnecting = true
        message = nil
        let box = UncheckedSendable(backend)
        Task {
            let result: Result<BackupConfig, Error> = await Task.detached(priority: .userInitiated) {
                Result { try box.value.connectBackup(url: credentials.url, user: credentials.user, password: credentials.password) }
            }.value
            isConnecting = false
            switch result {
            case .success(let connected):
                BackupPassword.set(credentials.password, for: connected)
                BackupFolder.forget()
                config = connected
                BackupScheduler.shared.scheduleProcessing()
            case .failure(let error):
                message = error.userMessage
            }
        }
    }

    // MARK: A folder

    private var folderSection: some View {
        Section {
            if let iCloud = BackupFolder.iCloudDrive {
                InkButton(variant: .quiet) {
                    chooseFolder(iCloud, label: "iCloud Drive", picked: nil)
                } label: {
                    Label("iCloud Drive", systemImage: "icloud")
                }
                .accessibilityIdentifier("backup.folder.iCloud")
            }
            InkButton(variant: .quiet) {
                picksFolder = true
            } label: {
                Label(config.isFolder ? "Choose another folder" : "Choose a folder", systemImage: "folder")
            }
            .accessibilityIdentifier("backup.folder.choose")
        } header: {
            Text("Back up to a folder")
        } footer: {
            Text("Backups go right into the folder: one in iCloud Drive, or any folder Files offers. Keeps the last 7 daily, 4 weekly and 12 monthly backups.")
        }
    }

    private func choosePicked(_ url: URL) {
        do {
            try BackupFolder.remember(url)
        } catch {
            message = error.userMessage
            return
        }
        chooseFolder(url, label: BackupFolder.label(for: url), picked: url)
    }

    private func chooseFolder(_ url: URL, label: String, picked: URL?) {
        guard let backend = store.backend else { return }
        let scoped = picked?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { picked?.stopAccessingSecurityScopedResource() } }
        do {
            if picked == nil { BackupFolder.forget() }
            let old = config
            let chosen = try backend.chooseBackupFolder(path: url.path(percentEncoded: false), label: label)
            if !old.isFolder { BackupPassword.set(nil, for: old) }
            config = chosen
            message = nil
            BackupScheduler.shared.scheduleProcessing()
        } catch {
            message = error.userMessage
        }
    }

    // MARK: Set up

    private var serverSection: some View {
        Section {
            Label {
                Text(verbatim: config.summary)
                    .environment(\.layoutDirection, config.isFolder ? layoutDirection : .leftToRight)
            } icon: {
                Image(systemName: config.isFolder ? "folder" : "server.rack")
            }
            .accessibilityIdentifier("backup.server")
            InkButton(variant: .quiet) {
                Task { message = await scheduler.backUp() }
            } label: {
                HStack {
                    Text(scheduler.isRunning ? "Backing up…" : "Back up now")
                    Spacer()
                    if scheduler.isRunning { ProgressView() }
                }
            }
            .disabled(scheduler.isRunning)
            .accessibilityIdentifier("backup.now")
        } header: {
            config.isFolder ? Text("Backup location") : Text("Server")
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                TimelineView(.periodic(from: ShellClock.start, by: 30)) { context in
                    if let last = config.lastBackup {
                        Text(verbatim: L10n.tr("Last backup: \(SyncTime.relative(last, now: context.date))"))
                    } else {
                        Text("No backup yet")
                    }
                }
                .accessibilityIdentifier("backup.last")
                if let text = message ?? (config.lastError.isEmpty ? nil : config.lastError) {
                    Text(verbatim: text)
                        .foregroundStyle(colors.danger)
                        .accessibilityIdentifier("backup.error")
                }
            }
        }
    }

    private var scheduleSection: some View {
        Section {
            InkPicker(selection: Binding(get: { config.frequency }, set: setFrequency)) {
                ForEach(BackupFrequency.allCases) { frequency in
                    Text(verbatim: frequency.title).tag(frequency)
                }
            } label: {
                Label("Automatic backup", systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("backup.schedule")
        } footer: {
            Text("Keeps the last 7 daily, 4 weekly and 12 monthly backups.")
        }
    }

    private func setFrequency(_ frequency: BackupFrequency) {
        guard let backend = store.backend else { return }
        do {
            try backend.setBackupFrequency(frequency)
            config.frequency = frequency
            BackupScheduler.shared.scheduleProcessing()
        } catch {
            message = error.userMessage
        }
    }

    private var encryptSection: some View {
        Section {
            InkToggle(isOn: Binding(get: { config.encrypt }, set: setEncrypt)) {
                Label("Encrypt backup", systemImage: "lock")
            }
            .accessibilityIdentifier("backup.encrypt")
        } footer: {
            if store.encryption.isSetUp {
                Text("Backups are encrypted with the password for your encrypted notes. Restoring one asks for it, or for the recovery code. Backups made before stay as they are.")
            } else {
                Text("Backups are encrypted with the password for encrypted notes. You choose it when you turn this on.")
            }
        }
    }

    private func setEncrypt(_ on: Bool) {
        guard let backend = store.backend else { return }
        if on && !store.encryption.isSetUp {
            sheet = .setUp
            return
        }
        do {
            try backend.setBackupEncryption(on)
            config.encrypt = on
            message = nil
        } catch {
            message = error.userMessage
        }
    }

    private var restoreSection: some View {
        Section {
            NavigationLink {
                BackupRestoreView(config: config).settingsDone()
            } label: {
                Label("Restore from a backup", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90")
            }
            .accessibilityIdentifier("backup.restore")
        } header: {
            Text("Restore")
        }
    }

    private var disconnectSection: some View {
        Section {
            // A folder is stopped, a server disconnected (flow 8, backup-stop).
            InkButton(config.isFolder ? Text("Stop backing up to this folder…") : Text("Disconnect"),
                      variant: .quietDanger, role: .destructive) { confirmsDisconnect = true }
                .accessibilityIdentifier("backup.disconnect")
        }
    }

    /// Flow 8 (set-backup-off): sync is not a backup.
    private var noBackupSection: some View {
        Section {
            Label {
                Text("No backup yet. Sync is not a backup: a page erased here is erased everywhere.")
                    .font(.subheadline)
            } icon: {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(colors.warning)
            }
            .accessibilityIdentifier("backup.none")
        }
    }

    /// Flow 8 (export-library): the whole library in one .zip, with each
    /// note's history, to the share sheet.
    private var storageSection: some View {
        Section {
            InkTapArea(inList: true) {
                showsStorage = true
            } label: {
                HStack {
                    SettingLabel(
                        Text("Free up space"),
                        detail: Text("Inspect Inkstead's cache and largest items")
                    )
                    Spacer(minLength: Tokens.Spacing.s3)
                    Image(systemName: "internaldrive")
                        .foregroundStyle(colors.onSurfaceMuted)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("backup.freeUpSpace")
        } header: {
            Text("Storage")
        }
    }

    @ViewBuilder private var exportSection: some View {
        if store.backend is ExchangeBackend {
            Section {
                InkTapArea(inList: true) {
                    exchange.export("", as: .zip, withHistory: true, store: store)
                } label: {
                    HStack {
                        SettingLabel(Text("Export the whole library"), detail: Text("One .zip with your notes and their history"))
                        Spacer(minLength: Tokens.Spacing.s3)
                        Image(systemName: "square.and.arrow.up")
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("backup.export")
                InkTapArea(inList: true) {
                    guard AppLockController.shared.allowsSensitiveUI else { return }
                    exchange.showingEncryptedExport = true
                } label: {
                    HStack {
                        SettingLabel(
                            Text("Export as an encrypted .zip.age"),
                            detail: Text("Protected with a password you choose")
                        )
                        Spacer(minLength: Tokens.Spacing.s3)
                        Image(systemName: "lock.doc")
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityHidden(true)
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("backup.exportEncrypted")
            } header: {
                SettingsSectionHeader("Export")
            }
        }
    }

    private func disconnect() {
        guard let backend = store.backend else { return }
        do {
            try backend.disconnectBackup()
            BackupPassword.set(nil, for: config)
            BackupFolder.forget()
            message = nil
            reload()
        } catch {
            message = error.userMessage
        }
    }
}

/// The backups on the server, newest first; one opens as a new library.
struct BackupRestoreView: View {
    let config: BackupConfig

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var items: [BackupItem]?
    @State private var message: String?
    @State private var chosen: BackupItem?
    @State private var needsPassword: BackupItem?
    @State private var isRestoring = false

    var body: some View {
        List {
            Group {
            if let items {
                if items.isEmpty {
                    (config.isFolder ? Text("No backups in this folder yet.") : Text("No backups on this server yet."))
                        .foregroundStyle(colors.onSurfaceMuted)
                } else {
                    Section {
                        ForEach(items) { item in
                            InkTapArea(inList: true) { chosen = item } label: { row(item) }
                                .disabled(isRestoring)
                        }
                    } footer: {
                        Text("A backup opens as a new library. Sync is off in it until you turn it on.")
                    }
                }
            } else if message == nil {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
            }
            if let message {
                Text(verbatim: message)
                    .foregroundStyle(colors.danger)
                    .accessibilityIdentifier("backup.restoreError")
            }
            }
            .lumenExtrasRows()
        }
        .lumenExtrasList()
        .navigationTitle(Text("Restore"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .overlay {
            if isRestoring {
                ProgressView { Text("Restoring…") }
                    .padding(Tokens.Spacing.s4)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            }
        }
        .inkAlert(
            Text("Restore this backup?"),
            isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            message: DeviceName.isPad
                ? Text("It opens as a new library. The library on this iPad is kept aside, as when joining another library.")
                : Text("It opens as a new library. The library on this iPhone is kept aside, as when joining another library."),
            actions: restoreActions(chosen)
        )
        .sheet(item: $needsPassword) { item in
            BackupPasswordView(config: config, item: item) { backupPassword in
                needsPassword = nil
                restore(item, backupPassword: backupPassword)
            } onCancel: {
                needsPassword = nil
            }
        }
    }

    private func row(_ item: BackupItem) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if LumenExtras.isOn {
                // The board's backup tile; whether it is encrypted is still said, as before.
                LumenSettingsTile(item.encrypted ? "lock.doc" : "archivebox", hue: .brown)
                    .accessibilityLabel(item.encrypted ? Text("Encrypted") : Text(verbatim: ""))
            } else {
                Image(systemName: item.encrypted ? "lock.doc" : "doc.zipper")
                    .foregroundStyle(colors.accent)
                    .accessibilityLabel(item.encrypted ? Text("Encrypted") : Text(verbatim: ""))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.created.formatted(.dateTime.day().month(.wide).year().hour().minute().locale(AppSettings.shared.locale)))
                    .foregroundStyle(colors.onSurface)
                Text(verbatim: "\(item.library) · \(item.size.formatted(.byteCount(style: .file).locale(AppSettings.shared.locale)))")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            Spacer()
        }
        .accessibilityIdentifier("backup.item")
    }

    /// The Dialog's actions, made while it shows: the backup is taken then, because closing the dialog clears `chosen`
    /// before an action runs.
    private func restoreActions(_ item: BackupItem?) -> [InkAlertAction] {
        [
            InkAlertAction(Text("Cancel"), role: .cancel),
            InkAlertAction(Text("Restore")) {
                guard let item else { return }
                if item.encrypted {
                    // A sheet asked for while the dialog is still closing is dropped.
                    Task {
                        try? await Task.sleep(for: .milliseconds(400))
                        needsPassword = item
                    }
                } else {
                    restore(item, backupPassword: nil)
                }
            },
        ]
    }

    private func load() async {
        guard let backend = store.backend else { return }
        guard let password = BackupPassword.password(for: config) else {
            message = L10n.tr("Enter the app password again.")
            return
        }
        let box = UncheckedSendable(backend)
        let config = config
        let result: Result<[BackupItem], Error> = await Task.detached(priority: .userInitiated) {
            Result { try BackupFolder.withAccess(config) { try box.value.listBackups(password: password) } }
        }.value
        switch result {
        case .success(let list):
            items = list
            message = nil
        case .failure(let error):
            message = error.userMessage
        }
    }

    private func restore(_ item: BackupItem, backupPassword: String?) {
        guard let password = BackupPassword.password(for: config) else { return }
        isRestoring = true
        let config = config
        Task {
            do {
                try await LibrarySwitch.run(
                    .backup(config: config, password: password, name: item.name, backupPassword: backupPassword), store: store)
                // The restored library is new to the core: it gets the same server or folder.
                if let backend = store.backend {
                    let box = UncheckedSendable(backend)
                    _ = await Task.detached(priority: .utility) {
                        if config.isFolder {
                            try? BackupFolder.withAccess(config) {
                                _ = try box.value.chooseBackupFolder(path: config.folder, label: config.folderLabel)
                            }
                        } else {
                            _ = try? box.value.connectBackup(url: config.url, user: config.user, password: password)
                        }
                    }.value
                }
                isRestoring = false
                dismiss()
            } catch {
                isRestoring = false
                message = error.userMessage
            }
        }
    }
}

/// Asks for the password of an encrypted backup (the password for encrypted
/// notes of the library it came from, or its recovery code) and checks it
/// before the library is switched.
struct BackupPasswordView: View {
    let config: BackupConfig
    let item: BackupItem
    let onDone: (String) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors
    /// The lock's circle, growing with the text.
    @ScaledMetric(relativeTo: .title2) private var badge: CGFloat = 56
    @State private var password = ""
    @State private var isChecking = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: Tokens.Spacing.s3) {
                        if LumenExtras.isOn {
                            // Lumen (board `bpw`): the backup's tile instead of the lock in a circle.
                            LumenSettingsTile("archivebox", hue: .brown)
                                .scaleEffect(badge / 30)
                                .frame(width: badge, height: badge)
                                .accessibilityHidden(true)
                        } else {
                            Image(systemName: "lock.fill")
                                .font(.title2)
                                .foregroundStyle(colors.accent)
                                .frame(width: badge, height: badge)
                                .background(Circle().fill(colors.accentContainer))
                        }
                        Text("This backup is encrypted")
                            .font(.headline)
                        Text("Enter the password for encrypted notes of the library it came from, or its recovery code.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.Spacing.s2)
                }
                Section {
                    InkTextField(Text("Password"), text: $password, kind: .password, leftToRight: true)
                        .textContentType(.password)
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit(check)
                        .accessibilityIdentifier("backup.backupPassword")
                } footer: {
                    if let error {
                        Text(verbatim: error)
                            .foregroundStyle(colors.danger)
                            .accessibilityIdentifier("backup.passwordError")
                    }
                }
            }
            .lumenExtrasList()
            .navigationTitle(Text("Encrypted backup"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel", action: onCancel).disabled(isChecking)
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: check) {
                        if isChecking {
                            HStack(spacing: Tokens.Spacing.s2) {
                                ProgressView()
                                Text("Checking…")
                            }
                        } else {
                            Text("Restore")
                        }
                    }
                    .disabled(password.isEmpty || isChecking)
                    .accessibilityIdentifier("backup.passwordRestore")
                }
            }
            .onAppear { focused = true }
        }
        .interactiveDismissDisabled(isChecking)
    }

    private func check() {
        guard !password.isEmpty, !isChecking, let appPassword = BackupPassword.password(for: config) else { return }
        isChecking = true
        error = nil
        let (config, name, secret) = (config, item.name, password)
        Task {
            let result: Result<Void, Error> = await Task.detached(priority: .userInitiated) {
                Result { try CoreBridge.checkBackupPassword(config, password: appPassword, name: name, backupPassword: secret) }
            }.value
            isChecking = false
            switch result {
            case .success:
                onDone(secret)
            case .failure(let failure):
                error = EncryptionFailure(failure).message
                password = ""
                focused = true
            }
        }
    }
}

#Preview {
    NavigationStack {
        BackupSettingsView()
    }
    .environment(LibraryStore(backend: StubLibraryBackend.shared))
    .inkThemed()
}
