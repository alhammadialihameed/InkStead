// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Signing in to a WebDAV server (SYN-19), for backups and for folder sync,
/// as sections of a List or Form: Nextcloud through Login Flow v2 (its own
/// page in the browser hands Inkstead an app password), or any other WebDAV
/// server with its address, user name and app password. Hands the result to
/// `onSignedIn`; the caller checks it with the core and shows `error`.
struct WebDavSignInForm: View {
    let confirmTitle: LocalizedStringKey
    let isBusy: Bool
    let error: String?
    let onSignedIn: (WebDavCredentials) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.openURL) private var openURL

    enum Mode: String, CaseIterable, Identifiable {
        case nextcloud, webDav
        var id: String { rawValue }
    }

    @State private var mode = Mode.nextcloud
    @State private var server = ""
    @State private var address = ""
    @State private var user = ""
    @State private var password = ""
    @State private var nextcloud: NextcloudSignIn?
    @State private var waiting: Task<Void, Never>?
    // One focus per field: InkTextField takes the screen's focus to move from field to field.
    @FocusState private var serverFocused: Bool
    @FocusState private var addressFocused: Bool
    @FocusState private var userFocused: Bool
    @FocusState private var passwordFocused: Bool

    var body: some View {
        Section {
            InkSegmentedControl(Text("Server"), selection: $mode, segments: [
                InkSegment(Mode.nextcloud, Text(verbatim: "Nextcloud")), InkSegment(Mode.webDav, Text("Other WebDAV")),
            ])
            .disabled(isWaiting || isBusy)
            .accessibilityIdentifier("webdav.mode")
            if mode == .nextcloud {
                nextcloudRows
            } else {
                webDavRows
            }
        } header: {
            Text("WebDAV or Nextcloud")
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                if let shown = flowError ?? error {
                    Text(verbatim: shown)
                        .foregroundStyle(colors.danger)
                        .accessibilityIdentifier("webdav.error")
                }
                if mode == .nextcloud {
                    Text("Sign in on your Nextcloud's own page. Inkstead gets an app password just for this, which you can revoke in Nextcloud's security settings.")
                } else {
                    if DeviceName.isPad {
                        Text("On Nextcloud, make an app password under Settings › Security. It stays in the Keychain on this iPad.")
                    } else {
                        Text("On Nextcloud, make an app password under Settings › Security. It stays in the Keychain on this iPhone.")
                    }
                }
            }
        }
        .onDisappear {
            waiting?.cancel()
            nextcloud?.cancel()
        }
    }

    // MARK: Nextcloud

    @ViewBuilder
    private var nextcloudRows: some View {
        if isWaiting {
            HStack(spacing: Tokens.Spacing.s3) {
                ProgressView()
                Text("Sign in and allow access in the browser. Inkstead carries on once you have.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .accessibilityIdentifier("webdav.waiting")
            InkButton("Cancel", variant: .quiet, role: .cancel, action: cancel)
                .accessibilityIdentifier("webdav.cancel")
        } else {
            InkTextField(Text("Nextcloud address"), text: $server, prompt: Text(verbatim: "cloud.example.org"), leftToRight: true,
                         focus: $serverFocused)
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.go)
            .onSubmit(startNextcloud)
            .accessibilityIdentifier("webdav.server")
            InkButton(variant: .quiet, action: startNextcloud) {
                HStack {
                    Text("Sign in with Nextcloud")
                    Spacer()
                    if isBusy || nextcloud?.phase == .starting { ProgressView() }
                }
            }
            .disabled(!NextcloudSignIn.canStart(server) || isBusy || nextcloud?.phase == .starting)
            .accessibilityIdentifier("webdav.nextcloud")
        }
    }

    private var isWaiting: Bool { nextcloud?.phase == .browser }

    private var flowError: String? {
        if case .failed(let message) = nextcloud?.phase { return message }
        return nil
    }

    private func startNextcloud() {
        guard NextcloudSignIn.canStart(server), !isBusy else { return }
        clearFocus()
        let flow = nextcloud ?? CoreBridge.nextcloudSignIn { url in
            await withCheckedContinuation { done in
                openURL(url) { done.resume(returning: $0) }
            }
        }
        nextcloud = flow
        waiting?.cancel()
        let address = server
        waiting = Task {
            await flow.start(server: address)
            await flow.waitForAccess()
            if let credentials = flow.take() {
                onSignedIn(credentials)
            }
        }
    }

    private func cancel() {
        waiting?.cancel()
        nextcloud?.cancel()
    }

    // MARK: Other WebDAV

    @ViewBuilder
    private var webDavRows: some View {
        InkTextField(Text("Server address"), text: $address, prompt: Text(verbatim: "https://cloud.example.org"), leftToRight: true,
                     focus: $addressFocused)
        .keyboardType(.URL)
        .textContentType(.URL)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.next)
        .onSubmit { userFocused = true }
        .accessibilityIdentifier("backup.address")
        InkTextField(Text("User name"), text: $user, prompt: Text("User name"), leftToRight: true, focus: $userFocused)
        .textContentType(.username)
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .submitLabel(.next)
        .onSubmit { passwordFocused = true }
        .accessibilityIdentifier("backup.user")
        InkTextField(Text("App password"), text: $password, prompt: Text("App password"), kind: .password, leftToRight: true,
                     focus: $passwordFocused)
        .textContentType(.password)
        .submitLabel(.go)
        .onSubmit(confirm)
        .accessibilityIdentifier("backup.password")
        InkButton(variant: .quiet, action: confirm) {
            HStack {
                Text(confirmTitle)
                Spacer()
                if isBusy { ProgressView() }
            }
        }
        .disabled(!canConfirm)
        .accessibilityIdentifier("backup.connect")
    }

    private var canConfirm: Bool {
        !isBusy && !address.trimmingCharacters(in: .whitespaces).isEmpty
            && !user.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty
    }

    private func clearFocus() {
        serverFocused = false
        addressFocused = false
        userFocused = false
        passwordFocused = false
    }

    private func confirm() {
        guard canConfirm else { return }
        clearFocus()
        onSignedIn(WebDavCredentials(url: address.trimmingCharacters(in: .whitespaces),
                                     user: user.trimmingCharacters(in: .whitespaces), password: password))
        password = ""
    }
}
