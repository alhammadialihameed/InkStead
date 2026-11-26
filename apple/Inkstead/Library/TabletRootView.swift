// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// iPad shell: the app sidebar and the selected place next to it.
/// With the automatic split style the sidebar shows in landscape and slides
/// over in portrait (Q-UI-12).
struct TabletRootView: View {
    @State private var store = LibraryStore()
    @State private var selection: SidebarSelection = .section(.allNotes)
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var settingsSheet: SettingsSheet?
    @State private var showsAddDevice = false

    @Environment(\.dynamicTypeSize) private var typeSize
    /// On the open iPhone Duo: where the hinge is.
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// The sidebar width from design/app-frame.md; wider at the accessibility
    /// text sizes, so words don't break (UI-21). On the open Duo the sidebar
    /// fills the half before the hinge, so the content starts after it
    /// (docs/design-system/folds.md).
    private var sidebarWidth: CGFloat {
        if let foldOffset { return foldOffset }
        return typeSize.isAccessibilitySize ? Tokens.Size.sidebarWidth * 1.5 : Tokens.Size.sidebarWidth
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
            AppSidebar(
                selection: selection,
                onSelect: { selected in
                    selection = selected
                    compactColumn = .detail
                },
                onSettings: { settingsSheet = SettingsSheet(page: nil) },
                onSyncSettings: {
                    Perf.begin("open sync settings")
                    settingsSheet = SettingsSheet(page: .sync)
                },
                onAddDevice: { showsAddDevice = true }
            )
            // On the open Duo the sidebar asks for exactly the half before the hinge (min, ideal and max), so
            // UIKit doesn't cap it at its own maximum (s17: 434 of 476 pt).
            .navigationSplitViewColumnWidth(min: foldOffset ?? sidebarWidth, ideal: sidebarWidth, max: foldOffset ?? sidebarWidth)
        } detail: {
            DetailStack(selection: selection) { folder in
                selection = .folder(folder)
            }
            .id(selection)
            // Should the sidebar still end short of the hinge, the content starts after it all the same.
            .modifier(StartAfterFold())
        }
        // Beside, never over: the automatic style slid the sidebar over the content on the open Duo, which
        // dimmed it and cut its leading edge (s17, 1-open-library, 3-half-open-library-clipped).
        .modifier(BalancedOnFold(fold: foldOffset))
        // The open Duo: the sidebar always beside the content, never sliding
        // over it across the hinge. Its window is wide, but an iPhone's, so
        // the split view is told it has room for both columns.
        .environment(\.horizontalSizeClass, foldOffset == nil ? horizontalSizeClass : .regular)
        .onChange(of: foldOffset, initial: true) { _, fold in
            columnVisibility = fold == nil ? .automatic : .all
        }
        // UIKit's split view keeps the side and direction it was made with.
        // Switching between Arabic and a left-to-right language rebuilds it,
        // so the sidebar moves to the other side instead of being drawn
        // mirrored and partly off screen (with the sync card's icons
        // squeezed out). The selection and the sheets live outside and stay.
        .id(AppSettings.shared.isRightToLeft)
        .libraryToast(store)
        .libraryChrome(store)
        .modifier(CollabSheetModifier(store: store))
        .overlay(alignment: .top) { JoinRequestBanner().environment(store).clearOfFold() }
        .onChange(of: store.folderRequest) { _, folder in
            guard let folder else { return }
            store.folderRequest = nil
            selection = folder.isEmpty ? .section(.allNotes) : .folder(folder)
            compactColumn = .detail
        }
        // Flow 1: Record on the empty library opens Voice notes.
        .onChange(of: store.sectionRequest) { _, section in
            guard let section else { return }
            store.sectionRequest = nil
            selection = .section(section)
            compactColumn = .detail
        }
        // M6: `inkstead://tasks` shows the Tasks place.
        .onChange(of: KnowledgeActions.shared.tasksRevision) { _, _ in
            selection = .section(.tasks)
            compactColumn = .detail
        }
        // UI-15: the page the first run ended with.
        .onChange(of: FirstRun.shared.requestedPage, initial: true) { _, page in
            guard let page else { return }
            FirstRun.shared.requestedPage = nil
            settingsSheet = SettingsSheet(page: page)
        }
        .sheet(item: $settingsSheet) { sheet in
            SettingsView(page: sheet.page)
                .environment(store)
                .inkThemed()
                // Flow 8: a large sheet with the groups beside the open one.
                .presentationSizing(.page)
                .pairingRequestPrompt(store, isCovering: true)
        }
        .sheet(isPresented: $showsAddDevice) {
            AddDeviceView()
                .environment(store)
                .inkThemed()
        }
    }
}

/// The settings sheet, optionally opened at one page.
struct SettingsSheet: Identifiable {
    let id = UUID()
    var page: SettingsPage?
}

/// The detail column: one navigation stack per sidebar selection.
private struct DetailStack: View {
    let selection: SidebarSelection
    let onShowFolder: (String) -> Void

    @State private var navigator: LibraryNavigator

    init(selection: SidebarSelection, onShowFolder: @escaping (String) -> Void) {
        self.selection = selection
        self.onShowFolder = onShowFolder
        let root: String?
        switch selection {
        case .folder(let path): root = path
        case .section(.allNotes): root = ""
        default: root = nil
        }
        _navigator = State(initialValue: LibraryNavigator(rootFolder: root))
    }

    var body: some View {
        @Bindable var navigator = navigator
        NavigationStack(path: $navigator.stack) {
            SidebarDetail(selection: selection)
                .libraryDestinations(navigator)
        }
        .environment(navigator)
        .onAppear { navigator.showElsewhere = onShowFolder }
    }
}

#Preview(traits: .landscapeLeft) {
    TabletRootView()
        .inkThemed()
}

/// The open Duo: the split view keeps both columns side by side. Elsewhere the system's own choice stays.
private struct BalancedOnFold: ViewModifier {
    let fold: CGFloat?

    func body(content: Content) -> some View {
        if fold != nil {
            content.navigationSplitViewStyle(.balanced)
        } else {
            content
        }
    }
}

/// The content column on the open Duo: when its leading edge is short of the hinge (the sidebar narrower than
/// asked), the gap is padded, so nothing in the content sits on or before the fold.
private struct StartAfterFold: ViewModifier {
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.layoutDirection) private var direction
    @State private var leadingEdge: CGFloat?

    func body(content: Content) -> some View {
        content
            .padding(.leading, Self.gap(fold: foldOffset, leadingEdge: leadingEdge))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                // The column's own leading edge, from the window's leading side (in Arabic, the right). The padding
                // is inside this frame, so it doesn't move the edge it is measured from.
                let width = (foldOffset ?? 0) * 2
                leadingEdge = direction == .rightToLeft ? width - frame.maxX : frame.minX
            }
    }

    static func gap(fold: CGFloat?, leadingEdge: CGFloat?) -> CGFloat {
        guard let fold, let leadingEdge else { return 0 }
        return max(0, fold - leadingEdge)
    }
}
