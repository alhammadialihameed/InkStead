// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Keep the native reader mounted when the user hides the controls. Only this
/// header leaves the stack, so scroll position and text selection survive.
struct LumenReaderHeader<Back: View, Title: View, Actions: View>: View {
    @ViewBuilder let back: () -> Back
    @ViewBuilder let title: () -> Title
    @ViewBuilder let actions: () -> Actions
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var titleHeight: CGFloat = 0
    @State private var actionsHeight: CGFloat = 0

    var body: some View {
        if sizeClass == .compact {
            LumenGlassGroup(spacing: 0) {
                HStack(spacing: 8) {
                    back().frame(minWidth: 44, minHeight: 44).lumenGlass(in: Circle())
                    title().frame(maxWidth: .infinity)
                    HStack(spacing: 0) { actions() }
                        .padding(.horizontal, 2)
                        .frame(minHeight: 44)
                        .fixedSize(horizontal: true, vertical: false)
                        .lumenGlass(in: Capsule())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }
        } else {
            regularHeader
        }
    }

    private var regularHeader: some View {
        Color.clear
            .lumenDocumentHeader {
                HStack(spacing: 2) { back(); title() }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { titleHeight = $0 }
            } actions: {
                HStack(spacing: 0) { actions() }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
            }
            .frame(height: max(52, titleHeight, actionsHeight) + 8)
    }
}

/// When the shell hides the single tab, the tab actions remain available in More.
struct LumenReaderTabActions: View {
    @Environment(\.workspacePane) private var pane
    let close: () -> Void

    var body: some View {
        if LumenFlags.shared.shell, let pane {
            Section {
                if let newTab = pane.onNewTab {
                    InkMenuItemButton(Text(verbatim: WSL.tr("New tab")), systemImage: "plus", action: newTab)
                        .accessibilityIdentifier("workspace.new")
                }
                InkMenuItemButton("Close", systemImage: "xmark", action: close)
            }
        }
    }
}

/// Resolve neighbouring files once per library revision, never per page turn.
/// The request also invalidates a previous result as soon as access changes.
struct LumenReaderFiles {
    struct Request: Equatable {
        let access: LumenAccess
        let revision: Int
        let path: String
        let collection: String?
        let annotations: Int
        let bookmarks: Int

        @MainActor
        init?(store: LibraryStore?, library: LibraryBackend, path: String, collection: String? = nil,
              annotations: Int = 0, bookmarks: Int = 0) {
            guard let store, store.backend === library, AppLockController.shared.allowsSensitiveUI else { return nil }
            access = LumenAccess(store)
            revision = store.revision
            self.path = path
            self.collection = collection
            self.annotations = annotations
            self.bookmarks = bookmarks
        }
    }

    let request: Request
    let notes: LibraryEntry?
    let collection: String?
    let shareURL: URL?

    static func read(_ request: Request, in library: LibraryBackend, markdown: Bool = false) async -> Self {
        let box = UncheckedSendable(library)
        return await Task.detached(priority: .utility) {
            let backend = box.value
            let notes = markdown ? nil : try? backend.item(request.path + ".md")
            let collection = request.collection.flatMap { path in
                (try? backend.item(path)) == nil ? nil : path
            }
            return Self(request: request, notes: notes, collection: collection,
                        shareURL: markdown ? backend.fileURL(for: request.path) : nil)
        }.value
    }
}
