// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Choosing a Goodnotes backup on a WebDAV server: the sign-in, then the
/// server's folders. The chosen folder's files are copied to this device and
/// handed to the `server`'s owner, which closes this sheet.
struct ServerImportView: View {
    let server: ServerImport
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            Form {
                if server.isSignedIn {
                    folderSection
                } else {
                    WebDavSignInForm(confirmTitle: "Connect", isBusy: server.work != nil, error: server.problem,
                                     needsHttps: server.needsHttps,
                                     passwordNote: ServerImportStrings.tr("On Nextcloud, make an app password under Settings › Security. Inkstead uses it only for this import and does not keep it."),
                                     onSignedIn: server.signIn)
                }
            }
            .navigationTitle(server.isSignedIn ? Text(verbatim: server.title) : Text("WebDAV or Nextcloud"))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: shownProblem) { _, now in
                if let now { Announcer.say(now, important: true) }
            }
            .onChange(of: server.work == .search) { _, searching in
                if searching { Announcer.say(ServerImportStrings.tr("Looking for notebooks…")) }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    SheetCloseButton(action: onCancel)
                        .accessibilityIdentifier("import.server.close")
                }
            }
        }
    }

    /// What went wrong, with how much is missing.
    private var shownProblem: String? {
        guard server.work == nil else { return nil }
        if server.foundNothing {
            return ServerImportStrings.tr("No .goodnotes files in this folder or the folders inside it. The backup in Goodnotes has to use the Goodnotes format, not PDF.")
        }
        let missing = server.missing.map {
            ServerImportStrings.format("Not copied: %lld of %lld notebooks. Use this folder again to retry them.", $0.count, $0.total)
        }
        let parts = [server.problem, missing].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    @ViewBuilder
    private var folderSection: some View {
        Section {
            switch server.work {
            case .search:
                busy(ServerImportStrings.tr("Looking for notebooks…"))
            case .download(let done, let total):
                busy(ServerImportStrings.format("Downloading %lld of %lld", min(done + 1, total), total))
            default:
                InkButton(variant: .primary, action: server.choose) {
                    Text(verbatim: ServerImportStrings.tr("Use this folder"))
                }
                .disabled(server.work != nil)
                .accessibilityIdentifier("import.server.use")
                if server.partial != nil {
                    InkButton(variant: .quiet, action: server.usePartial) {
                        Text(verbatim: ServerImportStrings.tr("Continue without them"))
                    }
                    .accessibilityIdentifier("import.server.rest")
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                if let shownProblem {
                    Text(verbatim: shownProblem)
                        .foregroundStyle(colors.danger)
                        .accessibilityIdentifier("import.server.problem")
                }
                Text(verbatim: ServerImportStrings.tr("Goodnotes files in this folder and the folders inside it come along. Nothing on the server changes."))
            }
        }
        Section {
            if !server.folder.isEmpty {
                row("chevron.up", ServerImportStrings.tr("Up one folder"), action: server.up)
                    .accessibilityIdentifier("import.server.up")
            }
            ForEach(server.items) { item in
                if item.isFolder {
                    row("folder", item.name) { server.open(item.name) }
                        .accessibilityIdentifier("import.server.folder")
                } else {
                    Label { Text(verbatim: item.name) } icon: { Image(systemName: "doc") }
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            if server.items.isEmpty {
                Text(verbatim: ServerImportStrings.tr("This folder is empty."))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .disabled(server.work != nil)
    }

    private func busy(_ text: String) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            ProgressView()
            Text(verbatim: text)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("import.server.busy")
    }

    private func row(_ icon: String, _ name: String, action: @escaping () -> Void) -> some View {
        InkTapArea(inList: true, action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text(verbatim: name)
                    .foregroundStyle(colors.onSurface)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
    }
}
