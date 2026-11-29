// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Joining someone else's library with an invite link (SYN-25): the link and
/// your name, then the 6-digit code while the other person lets you in.
struct JoinInviteView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State var link: String
    @State private var name = SyncIdentity.deviceName
    @State private var pending: PendingInviteJoin?
    @State private var errorText: String?
    @State private var waiting: Task<Void, Never>?
    /// The code grows with the text size and shrinks back to fit one line (UI-21).
    @ScaledMetric(relativeTo: .largeTitle) private var codeSize: CGFloat = 44

    init(link: String?) {
        _link = State(initialValue: link ?? "")
    }

    private var linkLooksRight: Bool { CoreBridge.isInviteLink(link.trimmingCharacters(in: .whitespacesAndNewlines)) }
    private var overLan: Bool { CoreBridge.isLanInviteLink(link.trimmingCharacters(in: .whitespacesAndNewlines)) }

    var body: some View {
        NavigationStack {
            Form {
                if let pending {
                    Section {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                            Text(CLB.tr("Waiting to be let in to \(pending.libraryName)"))
                                .font(.headline)
                            Text(verbatim: pending.confirmCode)
                                .font(.system(size: codeSize, weight: .semibold, design: .rounded).monospacedDigit())
                                .lineLimit(1)
                                .minimumScaleFactor(0.4)
                                .environment(\.layoutDirection, .leftToRight)
                                .accessibilityIdentifier("collab.joinCode")
                            Text(CLB.tr("Tell the person who invited you this code. They see it too and let you in when it matches."))
                                .foregroundStyle(.inkMuted)
                            if overLan {
                                Text(CLB.tr("Stay on this Wi-Fi and keep this screen open until you are in."))
                                    .font(.footnote)
                                    .foregroundStyle(.inkMuted)
                            }
                            ProgressView()
                        }
                        .padding(.vertical, Tokens.Spacing.s2)
                    }
                } else {
                    Section {
                        TextField(CLB.tr("Invite link"), text: $link, axis: .vertical)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.footnote.monospaced())
                            .accessibilityIdentifier("collab.joinLink")
                        if !link.isEmpty && !linkLooksRight {
                            Text(CLB.tr("This is not an Inkstead invite link."))
                                .font(.footnote)
                                .foregroundStyle(colors.danger)
                        }
                    } footer: {
                        if overLan {
                            Text(CLB.tr("This library has no server. You join over the local network: be on the same Wi-Fi as the person who invited you, with Inkstead open on their device."))
                                .accessibilityIdentifier("collab.joinOverLan")
                        } else {
                            Text(CLB.tr("Paste the link someone sent you."))
                        }
                    }
                    Section {
                        TextField(CLB.tr("Your name"), text: $name)
                            .textContentType(.name)
                            .accessibilityIdentifier("collab.joinName")
                    } footer: {
                        Text(CLB.tr("The others see this name. The library is added next to your own; nothing of yours is shared."))
                    }
                    Section {
                        Button(CLB.tr("Ask to join")) { start() }
                            .disabled(!linkLooksRight || name.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("collab.askToJoin")
                    }
                }
            }
            .navigationTitle(CLB.tr("Join a shared library"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("Cancel")) {
                        waiting?.cancel()
                        pending?.cancel()
                        dismiss()
                    }
                }
            }
            .alert(CLB.tr("Joining did not work"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button(L10n.tr("OK"), role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
        }
        .interactiveDismissDisabled(pending != nil)
    }

    private func start() {
        let link = link.trimmingCharacters(in: .whitespacesAndNewlines)
        let person = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedName = URLComponents(string: link)?.queryItems?.first { $0.name == "n" }?.value ?? ""
        waiting = Task {
            do {
                let target = try LibraryStore.newSharedFolder(named: parsedName)
                let path = target.path(percentEncoded: false)
                let started = try await Task.detached(priority: .userInitiated) {
                    try CoreBridge.startInviteJoin(link: link, path: path, personName: person)
                }.value
                pending = started
                while !Task.isCancelled {
                    let joined = try await Task.detached(priority: .userInitiated) {
                        try started.wait(timeoutMs: 2000).map(UncheckedSendable.init)
                    }.value
                    if let joined {
                        store.switchLibrary(toShared: target.lastPathComponent, backend: joined.value)
                        store.toast = LibraryToast(message: CLB.tr("You joined \(started.libraryName)"))
                        dismiss()
                        return
                    }
                }
            } catch {
                pending = nil
                errorText = error.userMessage
            }
        }
    }
}

/// This device's library and the ones shared with it.
struct LibrariesView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(title: CLB.tr("My library"), systemImage: "books.vertical", isOpen: store.isOwnLibraryOpen) {
                        store.openSharedLibrary(nil)
                        dismiss()
                    }
                    .accessibilityIdentifier("collab.ownLibrary")
                }
                Section(CLB.tr("Shared with me")) {
                    if store.sharedLibraries.isEmpty {
                        Text(CLB.tr("Nothing yet. Open an invite link, or share a folder or note from its menu."))
                            .foregroundStyle(.inkMuted)
                    }
                    ForEach(store.sharedLibraries) { ref in
                        HStack {
                            row(
                                title: ref.name, systemImage: "person.2",
                                isOpen: URL(fileURLWithPath: ref.path).lastPathComponent == LibraryStore.openSharedFolder
                            ) {
                                store.openSharedLibrary(ref)
                                dismiss()
                            }
                            .accessibilityIdentifier("collab.library.\(ref.name)")
                            // A mount of it in My library, while that is the open one.
                            if store.isOwnLibraryOpen {
                                Button(CLB.tr("Show in My library")) { store.mountInOwnLibrary(ref) }
                                    .buttonStyle(.borderless)
                                    .font(.subheadline)
                                    .accessibilityIdentifier("collab.mountLibrary")
                            }
                        }
                    }
                }
                Section {
                    Button {
                        store.collabSheet = .join(link: nil)
                    } label: {
                        Label(CLB.tr("Join with a link…"), systemImage: "link")
                    }
                    .accessibilityIdentifier("collab.joinWithLink")
                }
            }
            .navigationTitle(CLB.tr("Libraries"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("Done")) { dismiss() }
                }
            }
            .onAppear { store.refreshCollab() }
        }
    }

    private func row(title: String, systemImage: String, isOpen: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(title, systemImage: systemImage)
                Spacer()
                if isOpen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
        .foregroundStyle(.primary)
    }
}

/// Makes a shared library of a folder or note: asks the name others see.
struct ShareItemView: View {
    let entry: LibraryEntry

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var busy = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(CLB.tr("\(entry.name) becomes a library of its own that you can invite people to. It moves out of your library; the trash keeps the copy from before."))
                }
                Section {
                    TextField(CLB.tr("Your name"), text: $name)
                        .textContentType(.name)
                        .accessibilityIdentifier("collab.shareName")
                } footer: {
                    Text(CLB.tr("Others in the shared library see this name."))
                }
                Section {
                    Button {
                        share()
                    } label: {
                        if busy {
                            ProgressView()
                        } else {
                            Text(CLB.tr("Share"))
                        }
                    }
                    .disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityIdentifier("collab.shareItem")
                }
            }
            .navigationTitle(CLB.tr("Share with people"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("Cancel")) { dismiss() }
                        .disabled(busy)
                }
            }
            .alert(CLB.tr("Sharing did not work"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
                Button(L10n.tr("OK"), role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
            .onAppear { name = store.backend?.displayName() ?? SyncIdentity.deviceName }
        }
    }

    private func share() {
        busy = true
        let person = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            defer { busy = false }
            do {
                try await store.share(entry, as: person)
                store.collabSheet = .share
            } catch {
                errorText = error.userMessage
            }
        }
    }
}

/// Shows the collaboration sheet the store asks for.
struct CollabSheetModifier: ViewModifier {
    /// Passed in: the shells apply this above the view that provides the store.
    let store: LibraryStore

    func body(content: Content) -> some View {
        @Bindable var store = store
        content
            // `inkstead://join?…` from Messages, Mail or a QR code.
            .onOpenURL { url in
                if url.scheme == "inkstead", url.host() == "join" {
                    store.collabSheet = .join(link: url.absoluteString)
                }
            }
            .sheet(item: $store.collabSheet) { sheet in
            Group {
                switch sheet {
                case .share: ShareLibraryView()
                case .join(let link): JoinInviteView(link: link)
                case .shareItem(let entry): ShareItemView(entry: entry)
                case .libraries: LibrariesView()
                }
            }
            .environment(store)
            .inkThemed()
        }
    }
}
