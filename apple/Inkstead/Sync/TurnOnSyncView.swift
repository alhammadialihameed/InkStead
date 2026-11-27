// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// "Connect to your server" (flow 7, own server): the server address and the
/// name other devices will see. On success the recovery code is shown once.
struct TurnOnSyncView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var server = ""
    @State private var deviceName = SyncIdentity.deviceName
    @State private var isConnecting = false
    @State private var recoveryCode: String?
    @FocusState private var focus: Field?

    private enum Field { case server, name }

    private var serverURL: String { SyncCodes.serverURL(server) }
    private var canConnect: Bool {
        SyncCodes.isValidServerURL(serverURL) && !deviceName.trimmingCharacters(in: .whitespaces).isEmpty && !isConnecting
    }

    var body: some View {
        // The code replaces the form instead of being pushed: turning sync on
        // swaps the Sync and devices list, which removes the link to this
        // screen, and a destination pushed from here then never settles.
        if let recoveryCode {
            RecoveryCodeView(mode: .firstTime(recoveryCode)) {
                // Back to Sync and devices, which now shows the status.
                dismiss()
            }
        } else {
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("Connect to your server")
                        .font(.title3.weight(.semibold))
                    Text("Use the address of your inkstead-sync server. Your notes are encrypted before they leave this device.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(.vertical, Tokens.Spacing.s1)
            }
            Section {
                TextField(text: $server, prompt: Text(verbatim: "https://sync.example.org")) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                    Text("Server address")
                }
                .textContentType(.URL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .environment(\.layoutDirection, .leftToRight)
                .focused($focus, equals: .server)
                .submitLabel(.next)
                .onSubmit { focus = .name }
                .accessibilityIdentifier("sync.server")
            } header: {
                Text("Server address")
            } footer: {
                Text("No server yet? inkstead-sync runs in one Docker container on a computer, a NAS or a small cloud server. The self-hosting steps are in its README.")
            }
            Section {
                TextField(text: $deviceName) { // ink-native: moves focus field to field through a FocusState enum; InkTextField takes only a Bool focus
                    Text("Device name")
                }
                .textInputAutocapitalization(.words)
                .focused($focus, equals: .name)
                .submitLabel(.go)
                .onSubmit(connect)
                .accessibilityIdentifier("sync.deviceName")
            } header: {
                Text("This device's name")
            } footer: {
                Text("Your other devices show this name, for example in the device list.")
            }
            Section {
                InkButton(variant: .quiet, action: connect) {
                    HStack {
                        Text("Turn on sync")
                        Spacer()
                        if isConnecting { ProgressView() }
                    }
                }
                .disabled(!canConnect)
                .accessibilityIdentifier("sync.connect")
            } footer: {
                Text("The whole library is encrypted and sent to the server. You can keep writing while it uploads.")
            }
        }
        .navigationTitle(Text("Turn on sync"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if server.isEmpty { focus = .server } }
        // A server that can't be reached says so here, over the Settings sheet.
        .storeErrorAlert(store)
    }

    private func connect() {
        guard canConnect else { return }
        focus = nil
        isConnecting = true
        let url = serverURL
        let name = deviceName.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let code = await store.enableSync(serverURL: url, deviceName: name)
            isConnecting = false
            recoveryCode = code
        }
    }
}

/// The recovery code (SYN-08): shown once when sync is turned on, and again
/// from Settings after Face ID, Touch ID or the passcode.
struct RecoveryCodeView: View {
    enum Mode: Hashable {
        case firstTime(String)
        case reveal
    }

    let mode: Mode
    var onSaved: (() -> Void)?

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var code: String?
    @State private var copied = false
    @State private var failed = false
    /// Why the code could not be read, when the core said.
    @State private var failure: String?

    init(mode: Mode, onSaved: (() -> Void)? = nil) {
        self.mode = mode
        self.onSaved = onSaved
        if case .firstTime(let code) = mode {
            _code = State(initialValue: code)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text("Your recovery code")
                        .font(.title2.weight(.semibold))
                    Text("If you lose every device, this code is the only way back to your notes. Anyone with this code and your server address can read your notes, so keep it private, away from this device.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                }

                if let code {
                    codeCard(code)
                } else if failed {
                    ContentUnavailableView {
                        Label("The code can't be shown", systemImage: "lock")
                    } description: {
                        if let failure {
                            Text(verbatim: failure)
                        } else {
                            Text("Confirm with Face ID, Touch ID or your passcode to see it.")
                        }
                    } actions: {
                        InkButton("Try again", variant: .secondary) { Task { await reveal() } }
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                }

                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    hint("pencil.and.list.clipboard", "Write it down and keep it with your important papers.")
                    hint("key", "Or save it in your password manager.")
                    hint("exclamationmark.triangle", "Anyone with this code and your server address can read your notes.")
                }

                if case .firstTime = mode {
                    InkButton(variant: .primary) {
                        onSaved?()
                    } label: {
                        Text("I saved it")
                            .frame(maxWidth: .infinity)
                    }
                    .controlSize(.large)
                    .disabled(code == nil)
                    .accessibilityIdentifier("sync.recoverySaved")
                }
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(colors.surface)
        .navigationTitle(Text("Recovery code"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isFirstTime)
        .interactiveDismissDisabled(isFirstTime)
        .task {
            if case .reveal = mode, code == nil { await reveal() }
        }
        // Not in the app switcher's picture while the code is on screen, with or without the app lock.
        .onAppear { AppLockController.shared.sensitiveScreens += 1 }
        .onDisappear { AppLockController.shared.sensitiveScreens -= 1 }
    }

    private var isFirstTime: Bool {
        if case .firstTime = mode { return true }
        return false
    }

    private func codeCard(_ code: String) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(verbatim: code)
                .font(.system(.title3, design: .monospaced).weight(.medium))
                .foregroundStyle(colors.onSurface)
                .textSelection(.enabled)
                .lineSpacing(6)
                .fixedSize(horizontal: false, vertical: true)
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text(verbatim: code.map { String($0) }.joined(separator: " ")))
                .accessibilityIdentifier("sync.recoveryCode")
            InkButton(variant: .secondary) {
                copy(code)
            } label: {
                Label(copied ? LocalizedStringKey("Copied") : LocalizedStringKey("Copy"), systemImage: copied ? "checkmark" : "doc.on.doc")
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
    }

    private func hint(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(colors.onSurface)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(colors.onSurfaceMuted)
        }
    }

    /// Copies for this device only, and only for a few minutes: the code
    /// should not travel to other devices through the clipboard.
    private func copy(_ code: String) {
        UIPasteboard.general.setItems(
            [[UTType.plainText.identifier: code]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(120)]
        )
        withInkAnimation(Tokens.Motion.crossfade) { copied = true }
    }

    private func reveal() async {
        failed = false
        failure = nil
        // SYN-08: only after Face ID, Touch ID or the passcode. A device without a passcode can't check who is
        // holding it, so the code waits until one is set.
        guard DeviceOwner.canConfirm else {
            failure = UIDevice.current.userInterfaceIdiom == .pad
                ? L10n.tr("Set a passcode for this iPad in Settings to see the recovery code.")
                : L10n.tr("Set a passcode for this iPhone in Settings to see the recovery code.")
            failed = true
            return
        }
        guard await DeviceOwner.confirm(reason: L10n.tr("Show the recovery code")) else {
            failed = true
            return
        }
        guard let backend = store.backend else { failed = true; return }
        do {
            code = try await Task.detached(priority: .userInitiated) { try backend.recoveryCode() }.value
        } catch {
            // Shown in place of the code, where the person is looking.
            failure = error.userMessage
            failed = true
        }
    }
}
