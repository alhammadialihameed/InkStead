// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Backup (SYN-19, SYN-22): back up the library to a WebDAV
/// server or Nextcloud, by hand or on a schedule, and restore a backup as a
/// new library. The app password stays in the Keychain.
struct BackupSettingsView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var config = BackupConfig()
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var isConnecting = false
    @State private var message: String?
    @State private var confirmsDisconnect = false
    @FocusState private var focus: Field?

    private enum Field { case address, user, password }

    private var scheduler: BackupScheduler { .shared }

    var body: some View {
        List {
            if config.isSetUp {
                serverSection
                scheduleSection
                restoreSection
                disconnectSection
            } else {
                introSection
                formSection
            }
        }
        .navigationTitle(Text("Backup"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: reload)
        .onChange(of: scheduler.revision) { reload() }
        .onChange(of: store.revision) { reload() }
        .confirmationDialog(
            Text("Disconnect from the server?"),
            isPresented: $confirmsDisconnect,
            titleVisibility: .visible
        ) {
            Button("Disconnect", role: .destructive, action: disconnect)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The backups on it stay.")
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

    private var formSection: some View {
        Section {
            TextField(text: $address, prompt: Text(verbatim: "https://cloud.example.org")) {
                Text("Server address")
            }
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .environment(\.layoutDirection, .leftToRight)
            .focused($focus, equals: .address)
            .submitLabel(.next)
            .onSubmit { focus = .user }
            .accessibilityIdentifier("backup.address")
            TextField(text: $user, prompt: Text("User name")) {
                Text("User name")
            }
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focus, equals: .user)
            .submitLabel(.next)
            .onSubmit { focus = .password }
            .accessibilityIdentifier("backup.user")
            SecureField(text: $password, prompt: Text("App password")) {
                Text("App password")
            }
            .textContentType(.password)
            .focused($focus, equals: .password)
            .submitLabel(.go)
            .onSubmit(connect)
            .accessibilityIdentifier("backup.password")
            Button(action: connect) {
                HStack {
                    Text("Connect")
                    Spacer()
                    if isConnecting { ProgressView() }
                }
            }
            .disabled(!canConnect)
            .accessibilityIdentifier("backup.connect")
        } header: {
            Text("WebDAV or Nextcloud")
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                if let message {
                    Text(verbatim: message)
                        .foregroundStyle(colors.danger)
                        .accessibilityIdentifier("backup.error")
                }
                Text("On Nextcloud, make an app password under Settings › Security. It stays in the Keychain on this iPad.")
            }
        }
    }

    private var canConnect: Bool {
        !isConnecting && !address.trimmingCharacters(in: .whitespaces).isEmpty
            && !user.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }

    private func connect() {
        guard canConnect, let backend = store.backend else { return }
        focus = nil
        isConnecting = true
        message = nil
        let (url, name, secret) = (address, user, password)
        let box = UncheckedSendable(backend)
        Task {
            let result: Result<BackupConfig, Error> = await Task.detached(priority: .userInitiated) {
                Result { try box.value.connectBackup(url: url, user: name, password: secret) }
            }.value
            isConnecting = false
            switch result {
            case .success(let connected):
                BackupPassword.set(secret, for: connected)
                password = ""
                config = connected
                BackupScheduler.shared.scheduleProcessing()
            case .failure(let error):
                message = error.userMessage
            }
        }
    }

    // MARK: Set up

    private var serverSection: some View {
        Section {
            Label {
                Text(verbatim: config.summary)
                    .environment(\.layoutDirection, .leftToRight)
            } icon: {
                Image(systemName: "server.rack")
            }
            .accessibilityIdentifier("backup.server")
            Button {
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
            Text("Server")
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                TimelineView(.periodic(from: .now, by: 30)) { context in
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
            Picker(selection: Binding(get: { config.frequency }, set: setFrequency)) {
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

    private var restoreSection: some View {
        Section {
            NavigationLink {
                BackupRestoreView(config: config)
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
            Button("Disconnect", role: .destructive) { confirmsDisconnect = true }
                .accessibilityIdentifier("backup.disconnect")
        }
    }

    private func disconnect() {
        guard let backend = store.backend else { return }
        do {
            try backend.disconnectBackup()
            BackupPassword.set(nil, for: config)
            address = config.url
            user = config.user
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
    @State private var isRestoring = false

    var body: some View {
        List {
            if let items {
                if items.isEmpty {
                    Text("No backups on this server yet.")
                        .foregroundStyle(colors.onSurfaceMuted)
                } else {
                    Section {
                        ForEach(items) { item in
                            Button { chosen = item } label: { row(item) }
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
        .confirmationDialog(
            Text("Restore this backup?"),
            isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
            titleVisibility: .visible,
            presenting: chosen
        ) { item in
            Button("Restore") { restore(item) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It opens as a new library. The library on this iPad is kept aside, as when joining another library.")
        }
    }

    private func row(_ item: BackupItem) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "doc.zipper")
                .foregroundStyle(colors.accent)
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

    private func load() async {
        guard let backend = store.backend else { return }
        guard let password = BackupPassword.password(for: config) else {
            message = L10n.tr("Enter the app password again.")
            return
        }
        let box = UncheckedSendable(backend)
        let result: Result<[BackupItem], Error> = await Task.detached(priority: .userInitiated) {
            Result { try box.value.listBackups(password: password) }
        }.value
        switch result {
        case .success(let list):
            items = list
            message = nil
        case .failure(let error):
            message = error.userMessage
        }
    }

    private func restore(_ item: BackupItem) {
        guard let password = BackupPassword.password(for: config) else { return }
        isRestoring = true
        let config = config
        Task {
            do {
                try await LibrarySwitch.run(.backup(config: config, password: password, name: item.name), store: store)
                // The restored library is new to the core: it gets the same server.
                if let backend = store.backend {
                    let box = UncheckedSendable(backend)
                    _ = await Task.detached(priority: .utility) {
                        try? box.value.connectBackup(url: config.url, user: config.user, password: password)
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

#Preview {
    NavigationStack {
        BackupSettingsView()
    }
    .environment(LibraryStore(backend: StubLibraryBackend.shared))
    .inkThemed()
}
