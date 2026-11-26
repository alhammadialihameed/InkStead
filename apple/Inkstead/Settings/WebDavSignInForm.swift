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
    @FocusState private var focus: Field?

    private enum Field { case server, address, user, password }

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
                    Text("On Nextcloud, make an app password under Settings › Security. It stays in the Keychain on this iPad.")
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
            TextField(text: $server, prompt: Text(verbatim: "cloud.example.org")) {
                Text("Nextcloud address")
            }
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .environment(\.layoutDirection, .leftToRight)
            .focused($focus, equals: .server)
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
        focus = nil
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

    private func confirm() {
        guard canConfirm else { return }
        focus = nil
        onSignedIn(WebDavCredentials(url: address.trimmingCharacters(in: .whitespaces),
                                     user: user.trimmingCharacters(in: .whitespaces), password: password))
        password = ""
    }
}
