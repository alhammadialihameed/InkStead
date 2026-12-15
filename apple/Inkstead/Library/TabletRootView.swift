// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// iPad shell: the app sidebar and the selected place next to it.
/// With the automatic split style the sidebar shows in landscape and slides
/// over in portrait (Q-UI-12).
struct TabletRootView: View {
    @State private var store: LibraryStore
    private let importInDetail: Bool

    init(library: LibraryStore? = nil, importInDetail: Bool = false) {
        _store = State(initialValue: library ?? LibraryStore())
        self.importInDetail = importInDetail
    }

    @State private var selection: SidebarSelection = .section(.allNotes)
    /// Bumped when the selected place is chosen again: its stack goes back to its top, as in Files.
    @State private var reselected = 0
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @State private var columnVisibility: NavigationSplitViewVisibility = .automatic
    @State private var settingsSheet: SettingsSheet?
    @State private var showsAddDevice = false

    @Environment(\.dynamicTypeSize) private var typeSize
    /// On the open iPhone Duo: where the hinge is.
    @Environment(\.foldOffset) private var foldOffset
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    /// The sidebar width from design/app-frame.md; wider at the accessibility
    /// text sizes, so words don't break (UI-21). On the open Duo the sidebar
    /// fills the half before the hinge, so the content starts after it
    /// (docs/design-system/folds.md).
    private var sidebarWidth: CGFloat {
        if let foldOffset { return foldOffset }
        return typeSize.isAccessibilitySize ? Tokens.Size.sidebarWidth * 1.5 : Tokens.Size.sidebarWidth
    }

    /// The Lumen shell's sidebar when its flag is on, else the app sidebar; the rest of the shell is the same.
    @ViewBuilder
    private var sidebar: some View {
        let flags = LumenFlags.shared
        if flags.shell {
            LumenSidebar(
                selection: selection,
                showsExtraPlaces: flags.showsExtraPlaces,
                onSelect: select,
                onSettings: { settingsSheet = SettingsSheet(page: nil) },
                onSyncSettings: openSyncSettings,
                onAddDevice: { showsAddDevice = true }
            )
        } else {
            AppSidebar(
                selection: selection,
                onSelect: select,
                onSettings: { settingsSheet = SettingsSheet(page: nil) },
                onSyncSettings: openSyncSettings,
                onAddDevice: { showsAddDevice = true }
            )
        }
    }

    private func select(_ selected: SidebarSelection) {
        if importInDetail, store.importSheet != nil {
            guard store.importRun?.requiresForeground != true || store.importRun?.isFinished == true else { return }
            store.importSheet = nil
        }
        // The place already shown, chosen again: back to its top (HIG: Sidebars; Files does the same).
        if selected == selection { reselected += 1 }
        selection = selected
        compactColumn = .detail
    }

    private func openSyncSettings() {
        Perf.begin("open sync settings")
        settingsSheet = SettingsSheet(page: .sync)
    }

    private var detail: some View {
        // The split view does not forward the outer bottom inset to the search field.
        VStack(spacing: 0) {
            destination.frame(maxWidth: .infinity, maxHeight: .infinity)
            if LumenFlags.shared.library {
                LibraryMiniPlayer(store: store)
                    .frame(maxWidth: .infinity)
                    .background(colors.surface.ignoresSafeArea(edges: .bottom))
            }
        }
    }

    @ViewBuilder private var destination: some View {
        if importInDetail, let request = store.importSheet {
            ImportSheet(request: request, inDetail: true)
                .id(request.id)
                .environment(store)
                .inkThemed()
        } else {
            DetailStack(selection: selection) { folder in
                selection = .folder(folder)
            }
            // A plain value, not an array of AnyHashable boxed and hashed again on every redraw of the split view.
            .id(DetailIdentity(selection: selection, reselected: reselected))
        }
    }

    var body: some View {
        Group {
            if foldOffset != nil {
                // The open Duo: two columns side by side, the sidebar filling the half before the hinge and the
                // content the half after it. Not the system's split view: on an iPhone it reads the compact width
                // and laid the sidebar over the content, dimming it, when the Duo was fully open (glass pass).
                // The hinge is the middle of the whole window, safe areas included: the columns are laid out over
                // the whole width so the sidebar ends exactly there (run 5c: the sidebar ended at 434 pt of 951 and
                // the content crossed the hinge at 475.5). Each column keeps its own safe area inside.
                GeometryReader { window in
                    HStack(spacing: 0) {
                        NavigationStack { sidebar }
                            .frame(width: (window.size.width / 2).rounded())
                            // The sidebar's own surface, as a sidebar column has; the hinge is its edge.
                            .background(colors.surfaceSunken.ignoresSafeArea())
                        detail
                            .frame(maxWidth: .infinity)
                    }
                }
                .ignoresSafeArea(.container, edges: .horizontal)
                .environment(\.horizontalSizeClass, .regular)
            } else {
                NavigationSplitView(columnVisibility: $columnVisibility, preferredCompactColumn: $compactColumn) {
                    sidebar
                        // People can drag the sidebar wider or narrower (HIG: Sidebars).
                        .navigationSplitViewColumnWidth(min: 240, ideal: sidebarWidth, max: 420)
                } detail: {
                    detail
                }
                // The split view writes the portrait state (sidebar hidden) back into the binding, and that kept the
                // sidebar hidden after turning to landscape (batch 3b: "Show Sidebar" at 1180 x 820). Turning to
                // landscape gives the system its own choice again, which there shows the sidebar (HIG).
                // The keyboard can make a portrait window wider than its remaining height.
                // Resetting the sidebar then dismisses the inspector editing the task step.
                .onGeometryChange(for: CGSize.self) { $0.size } action: { old, new in
                    if old.width != new.width, new.width > new.height { columnVisibility = .automatic }
                }
            }
        }
        // UIKit's split view keeps the side and direction it was made with.
        // Switching between Arabic and a left-to-right language rebuilds it,
        // so the sidebar moves to the other side instead of being drawn
        // mirrored and partly off screen (with the sync card's icons
        // squeezed out). The selection and the sheets live outside and stay.
        .id(AppSettings.shared.isRightToLeft)
        .libraryToast(store)
        .libraryChrome(store, importInDetail: importInDetail, playerInDetail: LumenFlags.shared.library)
        .modifier(CollabSheetModifier(store: store))
        // Above the bars, not over them (HIG: Layout).
        .safeAreaInset(edge: .top, spacing: 0) { JoinRequestBanner().environment(store).clearOfFold() }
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

/// Which detail stack shows: a new stack per place, and again when the place is chosen once more.
private struct DetailIdentity: Hashable {
    let selection: SidebarSelection
    let reselected: Int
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
            Group {
                // The Lumen sidebar's Today row opens the iPhone's Today screen for now (A4 brings the Lumen Today).
                if selection == .section(.today) {
                    TodayView()
                } else {
                    SidebarDetail(selection: selection)
                }
            }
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


