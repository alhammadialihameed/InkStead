// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Folder sync over WebDAV or Nextcloud (SYN-19) in "Change method": the
/// server this library syncs through, with Sign in again and Disconnect, or
/// a way to set one up. Each device writes only its own log folder in the
/// server's `Inkstead Sync` folder, so the CRDT merges what they wrote.
struct WebDavSyncSection: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var disconnecting = false

    var body: some View {
        Section {
            if store.syncInfo.transports.contains(.webDav), let account = store.backend?.webDavSyncAccount() {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: SyncTransport.webDav.symbol)
                        .foregroundStyle(colors.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WebDAV or Nextcloud")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: BackupConfig(url: account.url, user: account.user).summary)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: Tokens.Spacing.s2)
                    InkButton("Disconnect", variant: .quietDanger, role: .destructive) { disconnecting = true }
                        .accessibilityIdentifier("sync.webdav.disconnect")
                }
                .accessibilityElement(children: .contain)
                .inkAlert(
                    Text("Stop syncing through this server?"),
                    isPresented: $disconnecting,
                    message: Text("This device stops using the folder. Your other devices keep syncing through it, and your notes stay here."),
                    actions: [
                        InkAlertAction(Text("Cancel"), role: .cancel),
                        InkAlertAction(Text("Disconnect"), role: .destructive) { store.disconnectWebDav() },
                    ]
                )
                if store.backend?.webDavNeedsHttps() == true {
                    // The running sync stopped on plain http (#877): the
                    // setup again, with this address and user name to edit.
                    NavigationLink {
                        WebDavSyncSetupView(prefill: account)
                    } label: {
                        Text("Edit address")
                    }
                    .accessibilityIdentifier("sync.webdav.editAddress")
                }
                NavigationLink {
                    WebDavSyncSetupView()
                } label: {
                    Text("Sign in again")
                }
                .accessibilityIdentifier("sync.webdav.again")
            } else {
                NavigationLink {
                    WebDavSyncSetupView()
                } label: {
                    Label("Use WebDAV or Nextcloud", systemImage: SyncTransport.webDav.symbol)
                }
                .accessibilityIdentifier("sync.webdav")
            }
        } footer: {
            Text("Syncs through the Inkstead Sync folder on your own server, every few minutes. Only encrypted pieces are stored there.")
        }
    }
}

/// Turning on folder sync over WebDAV or Nextcloud, or signing in again.
struct WebDavSyncSetupView: View {
    /// The running sync's address and user name, for "Edit address" (#877).
    var prefill: (url: String, user: String)? = nil

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var isWorking = false
    @State private var recoveryCode: String?

    var body: some View {
        if let recoveryCode {
            RecoveryCodeView(mode: .firstTime(recoveryCode)) { dismiss() }
        } else {
            Form {
                WebDavSignInForm(confirmTitle: "Sync through this server", isBusy: isWorking,
                                 error: store.errorMessage, needsHttps: store.webDavSetupNeedsHttps, prefill: prefill,
                                 onSignedIn: start)
            }
            .navigationTitle(Text("WebDAV or Nextcloud"))
            .navigationBarTitleDisplayMode(.inline)
            // A refusal from an earlier visit is not this one's.
            .onAppear { store.webDavSetupNeedsHttps = false }
            // The form shows the error itself; no alert over it.
            .storeErrorAlert(store, showsAlert: false)
        }
    }

    private func start(_ credentials: WebDavCredentials) {
        isWorking = true
        store.errorMessage = nil
        Task {
            let result = await store.connectWebDav(credentials)
            isWorking = false
            switch result {
            case .done(let code):
                if let code { recoveryCode = code } else { dismiss() }
            case .cancelled, .failed:
                break
            }
        }
    }
}

/// On a new device: joins a library that syncs through a WebDAV server or
/// Nextcloud; the other device approves this one, as for a cloud.
struct JoinFromWebDavView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var flow = LibrarySwitchFlow()

    var body: some View {
        Form {
            if flow.isDone {
                LibrarySwitchDone()
            } else {
                Section {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text("Join through WebDAV or Nextcloud")
                            .font(.title3.weight(.semibold))
                        Text("Sign in to the same server your other device syncs through. The library comes over once that device approves.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .padding(.vertical, Tokens.Spacing.s1)
                }
                WebDavSignInForm(confirmTitle: "Join through this server", isBusy: flow.isRunning, error: flow.failure) { credentials in
                    flow.request(.webDav(credentials), store: store)
                }
            }
        }
        .navigationTitle(Text("WebDAV or Nextcloud"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(flow.isRunning)
        .overlay {
            if flow.isRunning {
                if let waiting = flow.waiting {
                    JoinConfirmProgress(code: waiting.confirmCode) { flow.cancelJoin() }
                } else {
                    LibrarySwitchProgress(isCancelling: flow.isCancelled) { flow.cancelJoin() }
                }
            }
        }
        .libraryReplaceConfirmation(flow: $flow, store: store)
    }
}
