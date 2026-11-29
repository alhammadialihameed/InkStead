// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The people of the open library: your name, who is in, who asks to join,
/// and invites (SYN-24, SYN-25).
struct ShareLibraryView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var name = ""
    @State private var invites: [CollabInvite] = []
    @State private var newRole = CollabRole.editor
    @State private var askFirst = true
    @State private var created: CollabInvite?
    @State private var busy = false
    @State private var errorText: String?
    @State private var removing: CollabMember?

    private var canManage: Bool { store.myRole?.canManage ?? false }
    /// Sync is on, through a server or over this network.
    private var canShare: Bool {
        store.syncInfo.isEnabled && (store.syncInfo.server != nil || LanPreference.isEnabled)
    }
    /// No server: people join and work together over this network only.
    private var overLan: Bool { store.syncInfo.isEnabled && store.syncInfo.server == nil }
    /// Flow 13 `share-menu-offline`: this device has no connection, so inviting waits for one.
    private var isOffline: Bool {
        store.syncInfo.phase == .offline || STLTestState.isOn(.shareOffline)
    }

    var body: some View {
        NavigationStack {
            List {
                if isOffline {
                    Section {
                        InkBanner(
                            .warning,
                            title: STL.resource(STL.tr("You're offline")),
                            message: STL.resource(STL.tr("Inviting people waits for a connection. You can keep writing; your changes go to the others when this device is back online.")),
                            kindWord: STL.resource(STL.tr("Warning"))
                        )
                        .listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("collab.offline")
                    }
                } else if !canShare {
                    Section {
                        Label(CLB.tr("Sharing needs sync, with a server or over this network. Turn it on in Settings > Sync and devices."), systemImage: "server.rack")
                            .foregroundStyle(.inkMuted)
                    }
                } else if overLan {
                    Section {
                        Label(CLB.tr("This library has no server: people join while they are on the same Wi-Fi as this iPad, with Inkstead open here, and changes travel over this network only."), systemImage: "wifi")
                            .foregroundStyle(.inkMuted)
                            .accessibilityIdentifier("collab.overLan")
                    }
                }
                Section {
                    InkTextField(Text(verbatim: CLB.tr("Your name")), text: $name)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .onSubmit(saveName)
                        .accessibilityIdentifier("collab.name")
                } header: {
                    Text(CLB.tr("You"))
                } footer: {
                    Text(CLB.tr("Others in this library see this name next to your cursor and pen."))
                }
                if canManage && !store.joinRequests.isEmpty {
                    Section(CLB.tr("Asking to join")) {
                        ForEach(store.joinRequests) { request in
                            JoinRequestRow(request: request, busy: busy) { accept in
                                answer(request, accept: accept)
                            }
                        }
                    }
                }
                Section(CLB.tr("People")) {
                    ForEach(store.members) { member in
                        MemberRow(member: member, canManage: canManage && !member.isMe && member.role != .owner) { role in
                            run { try $0.setMemberRole(personID: member.personID, role: role) }
                        } onRemove: {
                            removing = member
                        }
                    }
                }
                if canManage {
                    inviteSection
                    if !invites.isEmpty {
                        Section(CLB.tr("Open invites")) {
                            ForEach(invites) { invite in
                                InviteRow(invite: invite) {
                                    run { try $0.revokeInvite(id: invite.id) }
                                    invites.removeAll { $0.id == invite.id }
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(CLB.tr("Share library"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(L10n.tr("Done")) {
                        saveName()
                        dismiss()
                    }
                    .accessibilityIdentifier("collab.done")
                }
                if busy {
                    ToolbarItem(placement: .topBarLeading) { ProgressView() }
                }
            }
            .inkAlert(
                Text(verbatim: CLB.tr("Something went wrong")),
                isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } }),
                message: Text(verbatim: errorText ?? ""),
                actions: [InkAlertAction(Text(verbatim: L10n.tr("OK")), role: .cancel)]
            )
            .confirmationDialog(
                CLB.tr("Remove \(removing?.name ?? "")?"),
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                presenting: removing
            ) { member in
                InkMenuItemButton(CLB.tr("Remove \(member.name)"), role: .destructive) {
                    run { try $0.removeMember(personID: member.personID) }
                }
            } message: { _ in
                Text(CLB.tr("They keep what they have, but get no new changes and can't send any. Everyone else gets a new key."))
            }
            .task { await load() }
        }
    }

    @ViewBuilder
    private var inviteSection: some View {
        Section {
            InkPicker(CLB.tr("They can"), selection: $newRole) {
                ForEach(CollabRole.invitable) { role in
                    Text(role.title).tag(role)
                }
            }
            .accessibilityIdentifier("collab.inviteRole")
            // Over the LAN an admin always lets people in by hand.
            if !overLan {
                InkToggle(CLB.tr("Ask me before someone joins"), isOn: $askFirst)
                    .accessibilityIdentifier("collab.askFirst")
            }
            // A row button: off, drawn in the disabled color, never faded.
            InkTapArea(inList: true) {
                createInvite()
            } label: {
                Label(CLB.tr("Make an invite link"), systemImage: "link.badge.plus")
                    .foregroundStyle(busy || !canShare || isOffline ? colors.onSurfaceDisabled : colors.accent)
            }
            .disabled(busy || !canShare || isOffline)
            .accessibilityHint(isOffline ? Text(statesTools: "Needs a connection") : Text(verbatim: ""))
            .accessibilityIdentifier("collab.createInvite")
            if isOffline {
                Text(statesTools: "Needs a connection")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            if let created, !created.link.isEmpty {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    // Its QR code, for someone in the same room (share-library); on a white tile in every theme.
                    QRCodeImage(payload: created.link)
                        .padding(Tokens.Spacing.s2)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(Color.white)) // ink-content: a QR code is scanned on a white tile in every theme
                        .frame(maxWidth: 220)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(CLB.tr("Invite QR code"))
                    Text(verbatim: created.link)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(wrappingAtLargeSizes: 3)
                        .accessibilityIdentifier("collab.inviteLink")
                    HStack {
                        ShareLink(item: created.link) {
                            Label(CLB.tr("Send…"), systemImage: "square.and.arrow.up")
                        }
                        Spacer()
                        InkButton(CLB.tr("Copy"), systemImage: "doc.on.doc", variant: .quiet) {
                            UIPasteboard.general.string = created.link
                            store.toast = LibraryToast(message: CLB.tr("Invite link copied. It works for 7 days."))
                        }
                        .accessibilityIdentifier("collab.copyInvite")
                    }
                    .buttonStyle(.borderless)
                }
            }
        } header: {
            Text(CLB.tr("Invite people"))
        } footer: {
            if overLan {
                Text(CLB.tr("Send the link or let them scan the code. It works for 7 days, on this network, while Inkstead is open here. They get a 6-digit code; let them in only when it matches the one here."))
            } else {
                Text(CLB.tr("The link works for 7 days. Whoever opens it gets a 6-digit code; let them in only when it matches the one here."))
            }
        }
    }

    private func load() async {
        name = store.backend?.displayName() ?? ""
        store.refreshCollab()
        guard canManage, canShare else { return }
        let found: [CollabInvite]? = try? await Task.detached(priority: .userInitiated) { [backend = UncheckedSendable(store.backend)] in
            try backend.value?.checkJoinRequests()
            return try backend.value?.invites()
        }.value
        invites = found ?? []
        store.refreshCollab()
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != store.backend?.displayName() else { return }
        do {
            try store.backend?.setDisplayName(trimmed)
            store.refreshCollab()
        } catch {
            errorText = error.userMessage
        }
    }

    private func createInvite() {
        saveName()
        let role = newRole
        let confirm = askFirst || overLan
        busy = true
        Task {
            defer { busy = false }
            do {
                let invite = try await Task.detached(priority: .userInitiated) { [backend = UncheckedSendable(store.backend)] in
                    try backend.value?.createInvite(role: role, confirm: confirm, validHours: 24 * 7, maxUses: confirm ? 1 : 30)
                }.value
                created = invite
                if let invite { invites.insert(invite, at: 0) }
                store.refreshCollab()
            } catch {
                errorText = error.userMessage
            }
        }
    }

    private func answer(_ request: CollabJoinRequest, accept: Bool) {
        run { try $0.answerJoinRequest(id: request.id, accept: accept) }
    }

    private func run(_ work: @escaping @Sendable (LibraryBackend) throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await store.collab(work)
            } catch {
                errorText = error.userMessage
            }
        }
    }
}

private struct JoinRequestRow: View {
    let request: CollabJoinRequest
    let busy: Bool
    let onAnswer: (Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(CLB.tr("\(request.name) wants to join (\(request.role.title))"))
                .font(.headline)
            HStack {
                Text(CLB.tr("Code"))
                    .foregroundStyle(.inkMuted)
                Text(verbatim: request.confirmCode)
                    .font(.title3.monospacedDigit().weight(.semibold))
                    .accessibilityIdentifier("collab.requestCode")
            }
            Text(CLB.tr("Let them in only when their screen shows the same code."))
                .font(.footnote)
                .foregroundStyle(.inkMuted)
            HStack {
                InkButton(CLB.tr("Decline"), variant: .quietDanger, role: .destructive) { onAnswer(false) }
                    .accessibilityIdentifier("collab.decline")
                Spacer()
                InkButton(CLB.tr("Let in")) { onAnswer(true) }
                    .accessibilityIdentifier("collab.accept")
            }
            .disabled(busy)
        }
        .padding(.vertical, Tokens.Spacing.s1)
    }
}

private struct MemberRow: View {
    let member: CollabMember
    let canManage: Bool
    let onRole: (CollabRole) -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            PersonAvatar(name: member.name, color: member.color, size: 32)
            VStack(alignment: .leading) {
                Text(member.isMe ? CLB.tr("\(member.name) (you)") : member.name)
                Text(member.role.title + (member.isOnline && !member.isMe ? " · " + CLB.tr("online") : ""))
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
            Spacer()
            if canManage {
                InkMenuButton {
                    ForEach(CollabRole.invitable) { role in
                        InkMenuItemButton {
                            onRole(role)
                        } label: {
                            if role == member.role {
                                Label(role.title, systemImage: "checkmark")
                            } else {
                                Text(role.title)
                            }
                        }
                    }
                    Divider()
                    InkMenuItemButton(CLB.tr("Remove…"), role: .destructive, action: onRemove)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                }
                .accessibilityLabel(CLB.tr("Change \(member.name)"))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct InviteRow: View {
    let invite: CollabInvite
    let onRevoke: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(invite.role.title)
                Text(CLB.tr("Until \(invite.expires.formatted(date: .abbreviated, time: .shortened)) · used \(invite.uses) of \(invite.maxUses)"))
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
            Spacer()
            if !invite.link.isEmpty {
                ShareLink(item: invite.link) {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(.borderless)
            }
            InkButton(CLB.tr("Revoke"), variant: .quietDanger, role: .destructive, action: onRevoke)
        }
    }
}

/// A round avatar with initials in the person's color.
struct PersonAvatar: View {
    let name: String
    let color: UInt32
    var size: CGFloat = 28

    private var initials: String {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }

    var body: some View {
        Text(verbatim: initials)
            .font(.system(size: size * 0.4, weight: .semibold))
            .foregroundStyle(PeerColor.words(onARGB: color))
            .frame(width: size, height: size)
            .background(Circle().fill(Color(argb: color)))
            .overlay(Circle().stroke(.white, lineWidth: 1.5))
            .accessibilityLabel(Text(verbatim: name))
    }
}
