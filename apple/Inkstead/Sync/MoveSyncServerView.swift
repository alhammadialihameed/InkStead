// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Pure validation helpers for Move to another server (SYN-27).
enum MoveSyncServerValidation {
    static func normalizedURL(_ raw: String) -> String {
        SyncCodes.serverURL(raw)
    }

    static func isSameServer(_ raw: String, current: String?) -> Bool {
        guard let current, !current.isEmpty else { return false }
        let normalized = normalizedURL(raw)
        let currentNormalized = normalizedURL(current)
        return !normalized.isEmpty && normalized.caseInsensitiveCompare(currentNormalized) == .orderedSame
    }

    static func canMove(server: String, current: String?, isMoving: Bool) -> Bool {
        guard !isMoving else { return false }
        let url = normalizedURL(server)
        guard SyncCodes.isValidServerURL(url) else { return false }
        return !isSameServer(url, current: current)
    }
}

/// Settings › Sync and devices › Move to another server (SYN-27).
/// Uploads the encrypted library to a new inkstead-sync server, reports any
/// files not present locally, and optionally deletes the copy on the old server.
/// A library without a server (Same Wi-Fi, cloud folders) adds one here: the
/// same move, from no server, with nothing to delete.
struct MoveSyncServerView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var server = ""
    @State private var inviteToken = ""
    @State private var deleteFromOldServer = true
    @State private var isMoving = false
    @State private var isRetryingDelete = false
    @State private var errorMessage: String?
    @State private var result: MoveSyncServerResult?
    @State private var oldServerDeleteError: String?
    @State private var oldServerDeleted = false

    private var currentServer: String? { store.syncInfo.realServer }
    /// Set when the move starts: the result keeps saying "added" once the new server is the current one.
    @State private var startedWithoutServer: Bool?
    /// No server yet: this page adds one.
    private var adds: Bool { startedWithoutServer ?? (currentServer == nil) }
    private var serverURL: String { MoveSyncServerValidation.normalizedURL(server) }
    private var isSameAsCurrent: Bool {
        MoveSyncServerValidation.isSameServer(server, current: currentServer)
    }
    private var canMove: Bool {
        MoveSyncServerValidation.canMove(server: server, current: currentServer, isMoving: isMoving)
            && AppLockController.shared.allowsSensitiveUI
    }

    var body: some View {
        NavigationStack {
            Form {
                if let result {
                    resultSections(result)
                } else {
                    formSections
                }
            }
            .navigationTitle(adds ? Text("Add a server") : Text("Move to another server"))
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isMoving || isRetryingDelete)
            .toolbar {
                if result != nil {
                    ToolbarItem(placement: .confirmationAction) {
                        InkBarButton("Done") { dismiss() }
                            .disabled(isRetryingDelete)
                            .accessibilityIdentifier("sync.move.done")
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        InkBarButton("Cancel") { dismiss() }
                            .disabled(isMoving)
                            .accessibilityIdentifier("sync.move.cancel")
                    }
                }
            }
        }
    }

    // MARK: Form

    @ViewBuilder
    private var formSections: some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                (adds ? Text("Sync through a server too") : Text("Switch your sync server"))
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                (adds
                    ? Text("Your devices keep syncing as they do now. A server also keeps them in step while they are apart, and makes your recovery code work.")
                    : Text("Your local notes, history and encryption keys stay intact. Your other devices switch automatically once the move finishes."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                if let currentServer, !currentServer.isEmpty {
                    SyncFactRow(title: L10n.tr("Current server"), value: currentServer)
                }
            }
            .padding(.vertical, Tokens.Spacing.s1)
        }

        if let errorMessage {
            Section {
                InkBanner(
                    .danger,
                    title: adds ? LocalizedStringResource("Could not add this server") : LocalizedStringResource("Could not move to this server"),
                    message: LocalizedStringResource(stringLiteral: errorMessage)
                )
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("sync.move.error")
            }
        }

        Section {
            InkTextField(
                adds ? Text("Server address") : Text("New server address"),
                text: $server,
                prompt: Text(verbatim: "https://sync.example.org"),
                hint: isSameAsCurrent ? nil
                    : adds ? Text("Enter the HTTPS address of your inkstead-sync server.")
                    : Text("Enter the HTTPS address of the new inkstead-sync server."),
                error: isSameAsCurrent ? Text("This is already your current sync server.") : nil,
                leftToRight: true
            )
            .keyboardType(.URL)
            .textContentType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(isMoving)
            .accessibilityIdentifier("sync.move.server")

            InkTextField(
                Text("Invite code"),
                text: $inviteToken,
                prompt: Text("Optional server invite token"),
                hint: adds ? Text("Leave empty if the server does not require an invite.")
                    : Text("Leave empty if the new server does not require an invite."),
                optional: Text("Optional"),
                leftToRight: true
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .disabled(isMoving)
            .accessibilityIdentifier("sync.move.invite")
        } header: {
            adds ? Text("Server") : Text("New server")
        }

        if !adds { Section {
            InkToggle(isOn: $deleteFromOldServer) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Remove copy on old server after moving")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                    Text("Deletes the encrypted copy from the previous server once the new one has everything.")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .disabled(isMoving || currentServer == nil)
            .accessibilityIdentifier("sync.move.deleteOld")
        } }

        Section {
            InkButton(variant: .primary, action: moveServer) {
                HStack(spacing: Tokens.Spacing.s2) {
                    if isMoving { ProgressView() }
                    Text(isMoving
                        ? LocalizedStringKey(adds ? "Adding the server…" : "Moving library…")
                        : LocalizedStringKey(adds ? "Add this server" : "Move to this server"))
                }
                .frame(maxWidth: .infinity)
            }
            .disabled(!canMove)
            .accessibilityIdentifier("sync.move.submit")
        } footer: {
            adds ? Text("Adding asks for Face ID or your passcode first.") : Text("Moving asks for Face ID or your passcode first.")
        }
    }

    // MARK: Result

    @ViewBuilder
    private func resultSections(_ outcome: MoveSyncServerResult) -> some View {
        Section {
            InkBanner(
                .success,
                title: adds ? LocalizedStringResource("Server added") : LocalizedStringResource("Moved to new server"),
                message: LocalizedStringResource(stringLiteral: L10n.tr("Now syncing with \(outcome.newServer)."))
            )
            .listRowInsets(EdgeInsets())
            .accessibilityIdentifier("sync.move.success")
        }

        Section {
            SyncFactRow(title: adds ? L10n.tr("Server") : L10n.tr("New server"), value: outcome.newServer)
            if let previous = outcome.previousServer, !previous.isEmpty {
                SyncFactRow(title: L10n.tr("Previous server"), value: previous)
            }
            SyncFactRow(title: L10n.tr("Status"), value: outcome.status.health.title)
        } header: {
            Text("Summary")
        }

        if !outcome.unmovableFiles.isEmpty {
            Section {
                InkBanner(
                    .warning,
                    title: "Some files were not on this device",
                    message: "These files could not be uploaded from this device. Open them on a device that has them to upload them."
                )
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("sync.move.unmovable")
                ForEach(outcome.unmovableFiles, id: \.self) { path in
                    Text(verbatim: path)
                        .font(.footnote.monospaced())
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            } header: {
                Text("Not uploaded from this device")
            }
        }

        if let oldError = oldServerDeleteError, let previous = outcome.previousServer, !previous.isEmpty {
            Section {
                InkBanner(
                    .warning,
                    title: "Could not remove copy on old server",
                    message: LocalizedStringResource(stringLiteral: oldError)
                )
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("sync.move.deleteOldError")

                InkButton(variant: .secondary) {
                    retryDeleteOldServer(previous)
                } label: {
                    HStack(spacing: Tokens.Spacing.s2) {
                        if isRetryingDelete { ProgressView() }
                        Text("Try removing old copy again")
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(isRetryingDelete)
                .accessibilityIdentifier("sync.move.retryDeleteOld")
            }
        } else if oldServerDeleted {
            Section {
                InkBanner(
                    .success,
                    title: "Removed copy on old server"
                )
                .listRowInsets(EdgeInsets())
                .accessibilityIdentifier("sync.move.oldDeleted")
            }
        }
    }

    // MARK: Actions

    private func moveServer() {
        guard canMove else { return }
        let targetURL = serverURL
        let token = inviteToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldDeleteOld = deleteFromOldServer && currentServer != nil
        let adding = adds

        Task {
            guard await DeviceOwner.confirm(reason: adds ? L10n.tr("Add a server") : L10n.tr("Move to another server")) else { return }
            guard AppLockController.shared.allowsSensitiveUI else { return }
            errorMessage = nil
            startedWithoutServer = adding
            isMoving = true
            defer { isMoving = false }
            do {
                let outcome = try await store.moveSyncServer(
                    serverURL: targetURL,
                    inviteToken: token.isEmpty ? nil : token,
                    deleteFromOldServer: shouldDeleteOld
                )
                result = outcome
                oldServerDeleted = outcome.oldServerDeleted
                oldServerDeleteError = outcome.oldServerDeleteError
            } catch {
                errorMessage = error.userMessage
            }
        }
    }

    private func retryDeleteOldServer(_ oldServerURL: String) {
        guard !isRetryingDelete else { return }
        Task {
            guard AppLockController.shared.allowsSensitiveUI else { return }
            isRetryingDelete = true
            defer { isRetryingDelete = false }
            do {
                try await store.deleteOldSyncServer(oldServerURL: oldServerURL)
                oldServerDeleteError = nil
                oldServerDeleted = true
            } catch {
                oldServerDeleteError = error.userMessage
            }
        }
    }
}
