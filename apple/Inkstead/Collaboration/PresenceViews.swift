// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The sidebar's sharing block: which library is open, the libraries, and
/// sharing the open one (SYN-24).
struct SidebarCollabBlock: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    private var openName: String {
        guard !store.isOwnLibraryOpen else { return CLB.tr("My library") }
        let folder = LibraryStore.openSharedFolder
        return store.sharedLibraries.first { URL(fileURLWithPath: $0.path).lastPathComponent == folder }?.name
            ?? folder ?? CLB.tr("Shared library")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            row(title: openName, icon: store.isOwnLibraryOpen ? "books.vertical" : "person.2", badge: nil) {
                store.collabSheet = .libraries
            }
            .accessibilityIdentifier("sidebar.libraries")
            row(
                title: store.isShared ? CLB.tr("People") : CLB.tr("Share library…"),
                icon: "person.crop.circle.badge.plus",
                badge: store.joinRequests.isEmpty ? nil : store.joinRequests.count
            ) {
                store.collabSheet = .share
            }
            .accessibilityIdentifier("sidebar.share")
        }
    }

    /// The icon's slot grows with the text, so a large icon never covers the name.
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    private func row(title: String, icon: String, badge: Int?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon).frame(width: iconWidth)
                Text(verbatim: title).font(.subheadline.weight(.medium)).lineLimit(wrappingAtLargeSizes: 1)
                Spacer(minLength: 0)
                if let badge {
                    Text(verbatim: "\(badge)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(colors.accent))
                }
            }
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Who else has this note or notebook open: their avatars (SYN-26). In a
/// shared library it is also the menu to follow someone and to show the
/// authors, and it says whom this screen follows and who follows it.
struct PresenceBar: View {
    let path: String?

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        let here = store.peers(on: path)
        let others = store.peers.filter { $0.item != path || path == nil }
        if store.isShared {
            HStack(spacing: Tokens.Spacing.s2) {
                if let target = store.followTarget {
                    followingChip(target)
                } else if !store.followers.isEmpty {
                    Text(CLB.tr("\(store.followers.map(\.name).formatted(.list(type: .and))) following you"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                        .accessibilityIdentifier("presence.followers")
                }
                Menu {
                    if !store.peers.isEmpty {
                        Section(CLB.tr("Follow")) {
                            ForEach(here + others) { peer in
                                Button {
                                    store.follow(peer)
                                } label: {
                                    Label(CLB.tr("Follow \(peer.name)"), systemImage: "eye")
                                }
                                .disabled(store.followTarget?.personID == peer.personID)
                            }
                        }
                    }
                    if store.followTarget != nil {
                        Button(CLB.tr("Stop following"), systemImage: "eye.slash") { store.unfollow() }
                    }
                    Toggle(isOn: Binding(get: { store.showAuthors }, set: { store.setShowAuthors($0) })) {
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
        Button {
            store.unfollow()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(Color(argb: target.color)).frame(width: 8, height: 8)
                Text(CLB.tr("Following \(target.name)")).font(.caption.weight(.semibold)).lineLimit(1)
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
        .buttonStyle(.plain)
        .accessibilityLabel(Text(CLB.tr("Following \(target.name). Stop following")))
        .accessibilityIdentifier("presence.following")
    }
}

/// A banner over the library when someone asks to join and the share sheet
/// is not open.
struct JoinRequestBanner: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        if let request = store.joinRequests.first, store.collabSheet == nil, store.myRole?.canManage ?? false {
            Button {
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
            .buttonStyle(.plain)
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
        Button(action: open) {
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
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("library.mount")
    }
}
