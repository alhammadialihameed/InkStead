// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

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

    private func row(title: String, icon: String, badge: Int?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon).frame(width: 24)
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

/// Who else has this note or notebook open: their avatars (SYN-26).
struct PresenceBar: View {
    let path: String?

    @Environment(LibraryStore.self) private var store

    var body: some View {
        let here = store.peers(on: path)
        if !here.isEmpty {
            HStack(spacing: -6) {
                ForEach(here.prefix(5)) { peer in
                    PersonAvatar(name: peer.name, color: peer.color, size: 26)
                }
                if here.count > 5 {
                    Text(verbatim: "+\(here.count - 5)")
                        .font(.caption.weight(.semibold))
                        .padding(.leading, 10)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(CLB.tr("Also here: \(here.map(\.name).formatted(.list(type: .and)))")))
            .accessibilityIdentifier("presence.bar")
        }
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
