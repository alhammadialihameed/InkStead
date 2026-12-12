// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The libraries sheet is the sharing destination. A request opens the existing
/// review, which checks the confirmation code and the lock before admitting anyone.
struct LumenSharingHome: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var folders: [LibraryEntry] = []
    @State private var copies: [LibraryEntry] = []
    @State private var exchange = ExchangeController()
    @State private var loaded: LumenAccess?
    var contrast = LumenControlContrast()
    private let tr = LumenShareStrings.tr

    private var canShare: Bool {
        store.backend != nil && store.syncInfo.isEnabled && !store.syncInfo.secretsMissing && !store.syncInfo.secretsUnavailable &&
            (store.syncInfo.server != nil || LanPreference.isEnabled)
    }

    private var membership: String {
        var parts = [store.myRole?.title].compactMap { $0 }
        if !store.members.isEmpty { parts.append(tr("Members") + " " + L10n.number(store.members.count)) }
        return parts.isEmpty ? tr("On this device") : parts.joined(separator: " · ")
    }

    private func current(_ ref: SharedLibraryRef) -> Bool {
        URL(fileURLWithPath: ref.path).lastPathComponent == LibraryStore.openSharedFolder
    }

    var body: some View {
        let access = LumenAccess(store)
        List {
            if !access.locked {
                if store.myRole?.canManage == true && !store.joinRequests.isEmpty {
                    Section(CLB.tr("Asking to join")) {
                        ForEach(store.joinRequests) { request in
                            InkTapArea(inList: true) { store.collabSheet = .share } label: {
                                line("person.crop.circle.badge.questionmark", .pink, request.name, request.role.title)
                            }
                            .accessibilityIdentifier("sharing.review")
                        }
                    }
                    .listRowBackground(colors.tintSoft)
                }
                Section(CLB.tr("Libraries")) {
                    libraryRow(nil)
                    ForEach(store.sharedLibraries) { ref in libraryRow(ref) }
                }
                if !canShare {
                    Section {
                        Text(verbatim: CLB.tr("Sharing needs sync, with a server or over this network. Turn it on in Settings > Sync and devices."))
                            .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                        NavigationLink { SyncSettingsView() } label: {
                            Label(tr("Set up sync"), systemImage: "arrow.triangle.2.circlepath")
                        }
                        .accessibilityIdentifier("sharing.sync")
                    }
                }
                Section {
                    if canShare, loaded == access, !folders.isEmpty, store.myRole?.canWrite != false {
                        NavigationLink {
                            List(folders) { entry in
                                InkTapArea(inList: true) {
                                    guard let item = checked(entry), canShare else { return }
                                    store.collabSheet = .shareItem(item)
                                } label: { itemLabel(entry) }
                            }
                            .navigationTitle(tr("Share a folder"))
                        } label: { line("folder.badge.plus", .blue, tr("Share a folder")) }
                        .accessibilityIdentifier("sharing.folder")
                    }
                    InkTapArea(inList: true) { store.collabSheet = .join(link: nil) } label: {
                        line("link", .teal, tr("Join with a link"))
                    }
                    .accessibilityIdentifier("collab.joinWithLink")
                }
                if canShare, store.myRole?.canManage == true, store.myRole == .owner || store.isOwnLibraryOpen {
                    Section(store.isShared && store.myRole == .owner ? tr("Shared by me") : CLB.tr("People")) {
                        InkTapArea(inList: true) { store.collabSheet = .share } label: {
                            line("person.2", .blue, store.sharedLibraries.first(where: current)?.name ?? CLB.tr("My library"), membership)
                        }
                        .accessibilityIdentifier("sharing.members")
                    }
                }
                if store.isOwnLibraryOpen, !store.sharedLibraries.isEmpty {
                    Section(CLB.tr("Shared with me")) {
                        let mounted = Set(store.mounts(in: "").filter { $0.kind == .library }.map(\.libraryID))
                        ForEach(store.sharedLibraries) { ref in
                            if mounted.contains(ref.id) {
                                InkTapArea(inList: true) {
                                    store.openSharedLibrary(ref)
                                    dismiss()
                                } label: { line("folder.badge.person.crop", .teal, ref.name, CLB.tr("Shared library")) }
                            } else {
                                InkTapArea(inList: true) { store.mountInOwnLibrary(ref) } label: {
                                    line("folder.badge.person.crop", .teal, ref.name, CLB.tr("Show in My library"))
                                }
                                .accessibilityIdentifier("collab.mountLibrary")
                            }
                        }
                    }
                } else if !store.isOwnLibraryOpen, let role = store.myRole, role != .owner {
                    Section(CLB.tr("Shared with me")) {
                        InkTapArea(inList: true) { store.collabSheet = .share } label: {
                            line("person.2", .teal, CLB.tr("People"), membership)
                        }
                    }
                }
                if loaded == access, !copies.isEmpty, store.backend is ExchangeBackend {
                    Section {
                        NavigationLink {
                            List(copies) { entry in
                                InkMenuButton {
                                    ForEach(ExportFormat.formats(for: entry.kind)) { format in
                                        InkMenuItemButton {
                                            guard let item = checked(entry) else { return }
                                            exchange.export(item.path, as: format, store: store)
                                        } label: { Label(format.menuTitle, systemImage: format.systemImage) }
                                    }
                                } label: { itemLabel(entry) }
                            }
                            .navigationTitle(tr("Send a copy"))
                            .background { ExchangeHost(controller: exchange) }
                        } label: { line("square.and.arrow.up", .purple, tr("Send a copy")) }
                        .accessibilityIdentifier("sharing.copy")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .navigationTitle(tr("Sharing"))
        .navigationBarTitleDisplayMode(.large)
        .toolbar { ToolbarItem(placement: .confirmationAction) { InkBarButton("Done") { dismiss() } } }
        .onAppear { store.refreshCollab() }
        .task(id: LumenReadKey(store)) { await load(access) }
        .onChange(of: access) { dismiss() }
    }

    private func line(_ symbol: String, _ hue: LumenTileHue, _ title: String, _ detail: String? = nil) -> some View {
        HStack(spacing: 12) {
            LumenSettingsTile(symbol, hue: hue).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: title).font(.body.weight(.semibold)).foregroundStyle(colors.onSurface)
                if let detail { Text(verbatim: detail).font(.footnote).foregroundStyle(colors.onSurfaceMuted) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func libraryRow(_ ref: SharedLibraryRef?) -> some View {
        let selected = ref.map(current) ?? store.isOwnLibraryOpen
        return InkTapArea(inList: true) {
            if !selected { store.openSharedLibrary(ref) }
            dismiss()
        } label: {
            HStack {
                line(ref == nil ? "books.vertical" : "person.2", ref == nil ? .navy : .teal,
                     ref?.name ?? CLB.tr("My library"), selected ? membership : (ref == nil ? tr("On this device") : CLB.tr("Shared library")))
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted).accessibilityHidden(true)
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .inkSelected(selected, in: RoundedRectangle(cornerRadius: 18), unselectedFill: colors.surfaceRaised,
                         selectedFill: colors.tintSoft, edgeWidth: contrast.edgeWidth)
        }
        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
        .listRowSeparator(.hidden).listRowBackground(Color.clear)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(ref.map { "collab.library." + $0.name } ?? "collab.ownLibrary")
    }

    private func itemLabel(_ entry: LibraryEntry) -> some View {
        line(entry.kind.systemImage, .blue, entry.shownName, entry.parent.isEmpty ? nil : entry.parent)
    }

    private func checked(_ entry: LibraryEntry) -> LibraryEntry? {
        guard loaded == LumenAccess(store), let backend = store.backend,
              let current = try? backend.item(entry.path), current.kind == entry.kind,
              Self.permitted(current, encryption: backend.encryptionInfo()) else { return nil }
        return current
    }

    nonisolated static func permitted(_ entry: LibraryEntry, encryption: EncryptionInfo) -> Bool {
        let privacy = LumenLibraryPrivacy(encryption)
        guard privacy.allows(entry), !entry.encrypted else { return false }
        let protected = encryption.encryptedFolders + encryption.encryptedNotes + encryption.encryptedNotebooks
        return !protected.contains { entry.path == $0 || entry.path.hasPrefix($0 + "/") || $0.hasPrefix(entry.path + "/") }
            && (entry.kind != .folder || privacy.showsCount(in: entry.path))
    }

    private func load(_ access: LumenAccess) async {
        guard !access.locked, let backend = store.backend else { return }
        let result = await Task.detached(priority: .userInitiated) {
            let encryption = backend.encryptionInfo()
            var queue = [""]
            var folders: [LibraryEntry] = []
            var copies: [LibraryEntry] = []
            var visited = 0
            while !queue.isEmpty, visited < AllNotes.folderLimit, copies.count < AllNotes.entryLimit {
                let folder = queue.removeFirst()
                visited += 1
                guard let children = try? backend.listFolder(folder, sort: SortSpec()) else { continue }
                for entry in children where !Task.isCancelled {
                    if entry.kind == .folder {
                        // An open folder can contain a locked child. Its other children may
                        // still be copied individually, but the folder cannot be shared whole.
                        if LumenLibraryPrivacy(encryption).allows(entry) && !entry.encrypted { queue.append(entry.path) }
                        if Self.permitted(entry, encryption: encryption) { folders.append(entry) }
                    } else if (entry.kind == .note || entry.kind == .notebook) && Self.permitted(entry, encryption: encryption) {
                        copies.append(entry)
                    }
                }
            }
            return (folders, AllNotes.sorted(copies, by: SortSpec(key: .modified, ascending: false, foldersFirst: false)))
        }.value
        guard !Task.isCancelled, access == LumenAccess(store) else { return }
        folders = result.0
        copies = result.1
        loaded = access
    }
}
