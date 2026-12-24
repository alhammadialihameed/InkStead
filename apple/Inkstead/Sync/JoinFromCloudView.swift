// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Joining a library that syncs through the person's own cloud (SYN-29), on
/// a device without a server: sign in to the same account here, then approve
/// this device on one that already syncs. The cloud folder is where the two
/// meet; it only ever holds encrypted pieces.
struct JoinFromCloudView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var flow = LibrarySwitchFlow()
    @State private var signIn = CloudSignIn()
    @State private var signingIn: CloudService?
    @State private var showsICloudHelp = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // Read here, so the iCloud choice is right when the person comes back from the Settings app.
        let _ = scenePhase
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                if flow.isDone {
                    LibrarySwitchDone()
                } else {
                    header
                    providers
                }
            }
            .padding(Tokens.Spacing.s6)
            .frame(maxWidth: 620, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(colors.surface)
        .navigationTitle(Text("Join through your cloud"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(flow.isRunning || signingIn != nil)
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
        .iCloudHelp(isPresented: $showsICloudHelp)
        .inkAlert(
            Text("Joining did not work"),
            isPresented: Binding(get: { flow.failure != nil }, set: { if !$0 { flow.failure = nil } }),
            message: Text(verbatim: flow.failure ?? ""),
            actions: [InkAlertAction(Text("OK"), role: .cancel)]
        )
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text("Join through your own cloud")
                .font(.title2.weight(.semibold))
            Text("For a library that syncs through Google Drive, OneDrive or Dropbox. Your notes, pens and settings come over from your other device.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
            PairingStep(number: 1, title: "On your other device, open Settings › Sync and devices", detail: "Tap Add a device and keep that screen open.")
            PairingStep(number: 2, title: "Sign in here to the same account", detail: "Use the account your other device syncs through.")
            PairingStep(number: 3, title: "Approve this device there", detail: "Nothing is shared until your other device lets this one in.")
        }
    }

    private var providers: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            ForEach(CloudService.allCases) { service in
                InkTapArea {
                    start(service)
                } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        SyncOptionRow(
                            verbatimTitle: service.name,
                            verbatimDetail: !service.isConfigured ? service.unavailableText
                                : service.isFolder ? L10n.tr("Uses the iCloud account on this device") : L10n.tr("Sign in with your browser"),
                            systemImage: service.transport.symbol
                        )
                        Spacer(minLength: Tokens.Spacing.s2)
                        if signingIn == service { ProgressView() }
                    }
                    .padding(Tokens.Spacing.s3)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
                }
                .disabled(!service.isOffered || signingIn != nil || flow.isRunning)
                .accessibilityIdentifier("sync.joinCloud.\(service.rawValue)")
            }
            NavigationLink {
                JoinFromWebDavView()
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    SyncOptionRow(
                        verbatimTitle: L10n.tr("WebDAV or Nextcloud"),
                        verbatimDetail: L10n.tr("Your own server"),
                        systemImage: SyncTransport.webDav.symbol
                    )
                    Spacer(minLength: Tokens.Spacing.s2)
                    Image(systemName: "chevron.forward")
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(colors.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(signingIn != nil || flow.isRunning)
            .accessibilityIdentifier("sync.joinWebdav")
            Label("Inkstead never sees your password", systemImage: "lock")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func start(_ service: CloudService) {
        if service.isICloudOff {
            showsICloudHelp = true
            return
        }
        if service.isFolder {
            flow.request(.folder(service: service), store: store)
            return
        }
        signingIn = service
        Task {
            defer { signingIn = nil }
            do {
                let request = try CoreBridge.cloudSignInForJoin(service)
                // The stub's request already is its own redirect; there is no page to show.
                let callback: URL
                if CoreBridge.isLinked {
                    callback = try await signIn.run(url: request.url, redirectURI: service.redirectURI)
                } else {
                    callback = request.url
                }
                guard CloudSignIn.isRedirect(callback, for: service.redirectURI) else { throw CloudSignInError.badURL }
                flow.request(.cloud(service: service, redirectURL: callback.absoluteString), store: store)
            } catch CloudSignInError.cancelled {
                return
            } catch {
                flow.failure = error.userMessage
            }
        }
    }
}
