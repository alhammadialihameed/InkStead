// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The library switcher (flow 1 `library-switch`, decision 10, 2026-11-26): the sidebar's top row names the open
/// library and where it lives, and opens a menu of the libraries, with a check by the open one, then Add library…,
/// Share library… (People in a shared library; decision 11 took it out of the rows) and Manage libraries….
struct SidebarCollabBlock: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    /// The icon's slot grows with the text, so a large icon never covers the name.
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    private var openName: String {
        guard !store.isOwnLibraryOpen else { return CLB.tr("My library") }
        let folder = LibraryStore.openSharedFolder
        return store.sharedLibraries.first { URL(fileURLWithPath: $0.path).lastPathComponent == folder }?.name
            ?? folder ?? CLB.tr("Shared library")
    }

    private var ownPlace: String {
        UIDevice.current.userInterfaceIdiom == .pad ? L10n.tr("On this iPad") : L10n.tr("On this iPhone")
    }

    private var openPlace: String { store.isOwnLibraryOpen ? ownPlace : CLB.tr("Shared with you") }

    var body: some View {
        InkMenuButton {
            Section(CLB.tr("Libraries")) {
                libraryItem(name: CLB.tr("My library"), place: ownPlace, systemImage: "books.vertical",
                            isOpen: store.isOwnLibraryOpen) { store.openSharedLibrary(nil) }
                ForEach(store.sharedLibraries) { ref in
                    libraryItem(name: ref.name, place: CLB.tr("Shared with you"), systemImage: "person.2",
                                isOpen: URL(fileURLWithPath: ref.path).lastPathComponent == LibraryStore.openSharedFolder) {
                        store.openSharedLibrary(ref)
                    }
                }
            }
            Section {
                InkMenuItemButton {
                    FirstRun.shared.requestedPage = .location
                } label: {
                    Label(CLB.tr("Add library…"), systemImage: "plus")
                }
                .accessibilityIdentifier("libraries.add")
                InkMenuItemButton {
                    store.collabSheet = .share
                } label: {
                    Label(store.isShared ? CLB.tr("People") : CLB.tr("Share library…"), systemImage: "person.crop.circle.badge.plus")
                }
                .accessibilityIdentifier("libraries.share")
                InkMenuItemButton {
                    store.collabSheet = .libraries
                } label: {
                    Label(CLB.tr("Manage libraries…"), systemImage: "gearshape")
                }
                .accessibilityIdentifier("libraries.manage")
            }
        } label: {
            row
        }
        .accessibilityLabel(Text(verbatim: CLB.tr("Libraries")))
        .accessibilityValue(Text(verbatim: openName + ", " + openPlace))
        .accessibilityIdentifier("sidebar.libraries")
    }

    /// The top row: the open library's icon, its name over where it lives, the join requests and the chevron.
    private var row: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: store.isOwnLibraryOpen ? "books.vertical" : "person.2")
                .foregroundStyle(colors.accent)
                .frame(width: iconWidth)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: openName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(wrappingAtLargeSizes: 1)
                Text(verbatim: openPlace)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
            }
            Spacer(minLength: 0)
            if !store.joinRequests.isEmpty {
                InkBadge(Text(store.joinRequests.count, format: .number), kind: .count)
            }
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
    }

    /// A library in the menu: its name over where it lives, a check by the open one.
    private func libraryItem(name: String, place: String, systemImage: String, isOpen: Bool,
                             action: @escaping () -> Void) -> some View {
        InkMenuItemButton(action: action) {
            Label {
                Text(verbatim: name)
                Text(verbatim: place)
            } icon: {
                Image(systemName: isOpen ? "checkmark" : systemImage)
            }
        }
        .accessibilityAddTraits(isOpen ? .isSelected : [])
    }
}

/// Who else has this note or notebook open: their avatars (SYN-26). In a
/// shared library it is also the menu to follow someone and to show the
/// authors, and it says whom this screen follows and who follows it.
struct PresenceBar: View {
    let path: String?

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    /// Flow 2 `e2-presence-offline`: the shared library has no connection.
    private var isOffline: Bool {
        SLBTestState.isOn(.sharedOffline) || (store.isShared && store.syncInfo.phase == .offline)
    }

    var body: some View {
        let here = store.peers(on: path)
        let others = store.peers.filter { $0.item != path || path == nil }
        if store.isShared || isOffline {
            HStack(spacing: Tokens.Spacing.s2) {
                if isOffline {
                    PresenceOfflineChip { store.syncNow() }
                }
                if let target = store.followTarget {
                    followingChip(target)
                } else if !store.followers.isEmpty {
                    Text(CLB.tr("\(store.followers.map(\.name).formatted(.list(type: .and))) following you"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                        .accessibilityIdentifier("presence.followers")
                }
                InkMenuButton {
                    if !store.peers.isEmpty {
                        Section(CLB.tr("Follow")) {
                            ForEach(here + others) { peer in
                                InkMenuItemButton {
                                    store.follow(peer)
                                } label: {
                                    Label(CLB.tr("Follow \(peer.name)"), systemImage: "eye")
                                }
                                .disabled(store.followTarget?.personID == peer.personID)
                            }
                        }
                    }
                    if store.followTarget != nil {
                        InkMenuItemButton(CLB.tr("Stop following"), systemImage: "eye.slash") { store.unfollow() }
                    }
                    InkToggle(isOn: Binding(get: { store.showAuthors }, set: { store.setShowAuthors($0) }), kind: .menuItem) {
                        Label(CLB.tr("Show authors"), systemImage: "paintpalette")
                    }
                    .accessibilityIdentifier("presence.showAuthors")
                } label: {
                    HStack(spacing: -6) {
                        ForEach(here.prefix(5)) { peer in
                            PersonAvatar(name: peer.name, color: peer.color, size: 26)
                        }
                        if here.count > 5 {
                            Text(verbatim: "+\(here.count - 5)")
                                .font(.caption.weight(.semibold))
                                .padding(.leading, 10)
                        }
                        if here.isEmpty {
                            Image(systemName: store.showAuthors ? "person.2.fill" : "person.2")
                                .frame(width: 30, height: 30)
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(here.isEmpty
                    ? CLB.tr("People")
                    : CLB.tr("Also here: \(here.map(\.name).formatted(.list(type: .and)))")))
                .accessibilityIdentifier("presence.bar")
            }
        }
    }

    private func followingChip(_ target: CollabFollowTarget) -> some View {
        InkTapArea {
            store.unfollow()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(Color(argb: target.color)).frame(width: 8, height: 8)
                Text(CLB.tr("Following \(target.name)")).font(.caption.weight(.semibold)).lineLimit(wrappingAtLargeSizes: 1)
                Image(systemName: "xmark").font(.caption2.weight(.bold))
            }
            .foregroundStyle(PeerColor.words(onARGB: target.color))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color(argb: target.color)))
            // The chip keeps its look; the tap area is 44 pt (HIG).
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(CLB.tr("Following \(target.name). Stop following")))
        .accessibilityIdentifier("presence.following")
    }
}

/// The presence bar without a connection (flow 2 `e2-presence-offline`): Offline with its icon, that changes send
/// when the connection is back, and Try again. Writing goes on as normal. Where the bar is narrow (an iPhone, large
/// text) the line goes into the chip's accessibility label and the chip stays one line.
private struct PresenceOfflineChip: View {
    let onRetry: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash")
                    .font(.caption.weight(.semibold))
                    .accessibilityHidden(true)
                Text(statesLib: "Offline")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(colors.danger)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(Capsule().fill(colors.dangerContainer))
            if sizeClass != .compact {
                Text(statesLib: "Your changes will send when you're back online.")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(2)
                    .accessibilityHidden(true)
            }
            InkButton(variant: .secondary, action: onRetry) {
                Label { Text(statesLib: "Try again") } icon: { Image(systemName: "arrow.clockwise") }
                    .labelStyle(.iconOnly)
            }
            .accessibilityLabel(Text(statesLib: "Try again"))
            .accessibilityIdentifier("presence.offline.retry")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(statesLib: "Offline. Your changes will send when you're back online."))
        .accessibilityIdentifier("presence.offline")
    }
}

/// A banner over the library when someone asks to join and the share sheet
/// is not open.
struct JoinRequestBanner: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        if let request = store.joinRequests.first, store.collabSheet == nil, store.myRole?.canManage ?? false {
            InkTapArea {
                store.collabSheet = .share
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: "person.badge.clock")
                    Text(CLB.tr("\(request.name) wants to join. Code \(request.confirmCode)"))
                        .font(.subheadline.weight(.medium))
                    Spacer(minLength: 0)
                    Text(CLB.tr("Review"))
                        .font(.subheadline.weight(.semibold))
                }
                .padding(Tokens.Spacing.s3)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                .shadow(radius: 4, y: 2)
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .accessibilityIdentifier("collab.requestBanner")
        }
    }
}

/// A shared item shown in a folder (a mount, `docs/collaboration.md` 2.1).
struct MountRow: View {
    let mount: CollabMount
    /// This iPad has the shared library.
    let isHere: Bool
    let open: () -> Void

    @Environment(\.inkColors) private var colors

    private var icon: String {
        switch mount.kind {
        case .library: "books.vertical"
        case .folder: "folder"
        case .note: "doc.text"
        case .notebook: "book.closed"
        }
    }

    var body: some View {
        InkTapArea(action: open) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon)
                    .frame(width: 28)
                    .foregroundStyle(colors.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: mount.name).font(.body.weight(.medium)).lineLimit(wrappingAtLargeSizes: 1)
                    Text(isHere ? CLB.tr("Shared")
                         : UIDevice.current.userInterfaceIdiom == .pad ? CLB.tr("Shared, not on this iPad") : CLB.tr("Shared, not on this iPhone"))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "person.2.fill")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library.mount")
    }
}
