// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Joining someone else's library with an invite link (SYN-25): the link and
/// your name, then the 6-digit code while the other person lets you in.
struct JoinInviteView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.inksteadWindow) private var window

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
                        InkTextField(Text(verbatim: CLB.tr("Invite link")), text: $link, kind: .multiline, leftToRight: true)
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
                        InkTextField(Text(verbatim: CLB.tr("Your name")), text: $name)
                            .textContentType(.name)
                            .accessibilityIdentifier("collab.joinName")
                    } footer: {
                        Text(CLB.tr("The others see this name. The library is added next to your own; nothing of yours is shared."))
                    }
                    Section {
                        // A row button: off, drawn in the disabled color, never faded.
                        let canAsk = linkLooksRight && !name.trimmingCharacters(in: .whitespaces).isEmpty
                        InkTapArea(inList: true) { start() } label: {
                            Text(verbatim: CLB.tr("Ask to join"))
                                .foregroundStyle(canAsk ? colors.accent : colors.onSurfaceDisabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .disabled(!canAsk)
                        .accessibilityIdentifier("collab.askToJoin")
                    }
                }
            }
            .navigationTitle(CLB.tr("Join a shared library"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(L10n.tr("Cancel")) {
                        waiting?.cancel()
                        pending?.cancel()
                        dismiss()
                    }
                }
            }
            .inkAlert(
                Text(verbatim: CLB.tr("Joining did not work")),
                isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } }),
                message: Text(verbatim: errorText ?? ""),
                actions: [InkAlertAction(Text(verbatim: L10n.tr("OK")), role: .cancel)]
            )
        }
        .interactiveDismissDisabled(pending != nil)
    }

    private func start() {
        guard !AppLockController.shared.isLocked(in: window.id) else { return }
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
                        // It is on this device now, and under Libraries. It opens, and says so, after the unlock.
                        await AppLockController.shared.unlocked(in: window.id)
                        guard !Task.isCancelled else { return }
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
    @Environment(\.inkColors) private var colors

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
                                InkButton(CLB.tr("Show in My library"), variant: .quiet) { store.mountInOwnLibrary(ref) }
                                    .accessibilityIdentifier("collab.mountLibrary")
                            }
                        }
                    }
                }
                Section {
                    InkTapArea(inList: true) {
                        store.collabSheet = .join(link: nil)
                    } label: {
                        Label(CLB.tr("Join with a link…"), systemImage: "link")
                            .foregroundStyle(colors.accent)
                    }
                    .accessibilityIdentifier("collab.joinWithLink")
                }
            }
            .navigationTitle(CLB.tr("Libraries"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(L10n.tr("Done")) { dismiss() }
                }
            }
            .onAppear { store.refreshCollab() }
        }
    }

    private func row(title: String, systemImage: String, isOpen: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(inList: true, action: action) {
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
    @Environment(\.inkColors) private var colors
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
                    InkTextField(Text(verbatim: CLB.tr("Your name")), text: $name)
                        .textContentType(.name)
                        .accessibilityIdentifier("collab.shareName")
                } footer: {
                    Text(CLB.tr("Others in the shared library see this name."))
                }
                Section {
                    // A row button: off, drawn in the disabled color, never faded.
                    let canShare = !busy && !name.trimmingCharacters(in: .whitespaces).isEmpty
                    InkTapArea(inList: true) {
                        share()
                    } label: {
                        Group {
                            if busy {
                                ProgressView()
                            } else {
                                Text(CLB.tr("Share"))
                                    .foregroundStyle(canShare ? colors.accent : colors.onSurfaceDisabled)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .disabled(!canShare)
                    .accessibilityIdentifier("collab.shareItem")
                }
            }
            .navigationTitle(CLB.tr("Share with people"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(L10n.tr("Cancel")) { dismiss() }
                        .disabled(busy)
                }
            }
            .inkAlert(
                Text(verbatim: CLB.tr("Sharing did not work")),
                isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } }),
                message: Text(verbatim: errorText ?? ""),
                actions: [InkAlertAction(Text(verbatim: L10n.tr("OK")), role: .cancel)]
            )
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

    @Environment(\.inksteadWindow) private var window
    @State private var held = HeldInvite()

    private var isLocked: Bool { AppLockController.shared.isLocked(in: window.id) }

    func body(content: Content) -> some View {
        @Bindable var store = store
        content
            // `inkstead://join?…` from Messages, Mail or a QR code. While the window is locked it waits for the unlock.
            .onOpenURL { url in
                guard url.scheme == "inkstead", url.host() == "join" else { return }
                if isLocked {
                    held.hold(url.absoluteString)
                    HeldInvite.mark(window.id, waits: true)
                } else {
                    store.collabSheet = .join(link: url.absoluteString)
                }
            }
            .onChange(of: isLocked, initial: true) { _, _ in openHeld() }
            // After a screen that was open already.
            .onChange(of: store.collabSheet == nil) { _, _ in openHeld() }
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

    private func openHeld() {
        guard !isLocked else { return }
        // In one message: a second would take the place of the first.
        let lost = [HeldInvite.takeLeftOver() ? HeldInvite.lostText : nil,
                    WaitingExports.takeLeftOver() ? WaitingExports.lostText : nil].compactMap { $0 }
        if !lost.isEmpty { store.show(lost.joined(separator: " ")) }
        guard store.collabSheet == nil, let next = held.take() else { return }
        HeldInvite.mark(window.id, waits: false)
        if next.lostOne { store.show(HeldInvite.lostText) }
        store.collabSheet = .join(link: next.link)
    }
}

/// An invite link that came while its window was locked: the newest one opens after the unlock, and an earlier one is
/// told. The link is a secret, so it is never saved; only that one waits is, for when the app quits meanwhile.
struct HeldInvite: Equatable {
    private var link: String?
    private var lostOne = false

    mutating func hold(_ new: String) {
        if let link, link != new { lostOne = true }
        link = new
    }

    /// The link to open now, and whether an earlier one was lost.
    mutating func take() -> (link: String, lostOne: Bool)? {
        guard let link else { return nil }
        defer { self = HeldInvite() }
        return (link, lostOne)
    }

    @MainActor static var lostText: String { CLB.tr("An invite link wasn't opened. Open it again.") }

    static let key = "invite.waiting"

    /// Keeps that a link waits in `window`, until it opens.
    @MainActor
    static func mark(_ window: String, waits: Bool, in defaults: UserDefaults = .standard) {
        _ = leftOver
        var windows = Set(defaults.stringArray(forKey: key) ?? [])
        if waits { windows.insert(window) } else { windows.remove(window) }
        if windows.isEmpty { defaults.removeObject(forKey: key) } else { defaults.set(windows.sorted(), forKey: key) }
    }

    /// Whether a link waited when the app last quit; read, and cleared, before this run keeps its own.
    @MainActor private static var leftOver: Bool = wasLeftOver(in: .standard)

    @MainActor
    static func wasLeftOver(in defaults: UserDefaults) -> Bool {
        defer { defaults.removeObject(forKey: key) }
        return !(defaults.stringArray(forKey: key) ?? []).isEmpty
    }

    /// True once, when a link was lost because the app quit.
    @MainActor static func takeLeftOver() -> Bool {
        defer { leftOver = false }
        return leftOver
    }
}
