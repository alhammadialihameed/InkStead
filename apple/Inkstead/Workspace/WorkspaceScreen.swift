// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Where an editor sits in the workspace: its item, and where it reports
/// the page it shows. Nil outside the workspace.
struct WorkspacePaneContext {
    let path: String
    let onPage: (String?) -> Void
    /// More › Open side by side (flow 2 `e2-narrow`): choose what opens beside this tab. Nil when
    /// the window is too narrow for side by side.
    var onOpenBeside: (() -> Void)?
    /// Readers can keep these commands in their own menu when a single tab hides the strip.
    var onLibrary: (() -> Void)?
    var onNewTab: (() -> Void)?
    /// Flow 13 ("Scroll together"): report normalized scroll/page progress (0...1) to the split partner.
    var onScrollFraction: ((Double) -> Void)?
    /// Flow 13 ("Scroll together"): latest scroll progress broadcast by the split partner.
    var syncedScroll: WorkspaceScrollSync?
    /// The tab's id so an editor knows whether `syncedScroll` came from its partner.
    var tabID: UUID?
}

private struct WorkspacePaneKey: EnvironmentKey {
    static let defaultValue: WorkspacePaneContext? = nil
}

extension EnvironmentValues {
    var workspacePane: WorkspacePaneContext? {
        get { self[WorkspacePaneKey.self] }
        set { self[WorkspacePaneKey.self] = newValue }
    }
}

/// The strings of the workspace (M9).
enum WSL {
    static let table = "Workspace"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }

    static func format(_ key: String.LocalizationValue, _ count: Int) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, count)
    }
}

/// The open items over the library (M9): the tab strip, one pane or two
/// side by side with a divider to drag, and the floating window. On a
/// compact width (iPhone, a narrow iPad window) only the front tab shows.
struct WorkspaceScreen: View {
    @Bindable var workspace: WorkspaceModel
    /// Shows the library; the tabs stay.
    let onLibrary: () -> Void
    /// The last tab was closed.
    let onEmpty: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.inkColors) private var colors

    @State private var showsSwitcher = false
    @State private var switcherBeside = false
    @State private var switcherChoice: LibraryEntry?
    /// The ratio while the divider is dragged.
    @State private var dragRatio: Double?
    @State private var floatFrame: CGRect?

    private var allowsSplit: Bool { PhoneLayout.allowsSplit(isCompact: sizeClass == .compact) }
    private let dividerWidth: CGFloat = 14

    var body: some View {
        let _ = EditorBodies.ran(.workspace)
        VStack(spacing: 0) {
            if Self.showsTabStrip(lumen: LumenFlags.shared.shell || lumenActiveItem, count: workspace.tabs.count) {
                WorkspaceTabStrip(
                    workspace: workspace, allowsSplit: allowsSplit,
                    onLibrary: onLibrary,
                    onNew: { beside in
                        switcherBeside = beside
                        showsSwitcher = true
                    },
                    onClose: close,
                    onCloseAll: closeAll
                )
            }
            GeometryReader { geo in
                panes(in: geo.size)
                    .overlay(alignment: .topLeading) {
                        if allowsSplit, let pip = workspace.pip {
                            floatingWindow(pip, in: geo.size)
                        }
                    }
            }
        }
        .background(colors.surface)
        .onChange(of: workspace.activeID, initial: true) { _, _ in
            // The library's idea of what is open follows the front tab.
            guard let tab = workspace.active else { return }
            store.presentedPath = tab.path
            if store.presented?.id != tab.item.id { store.presented = tab.item }
        }
        .sheet(isPresented: $showsSwitcher, onDismiss: {
            guard let entry = switcherChoice else { return }
            switcherChoice = nil
            workspace.opensBeside = switcherBeside && allowsSplit
            store.open(entry)
        }) {
            QuickSwitcher { switcherChoice = $0 }
                .environment(store)
                .inkThemed()
        }
    }

    private var lumenActiveItem: Bool {
        Self.usesLumenChrome(item: workspace.active?.item, flags: LumenFlags.shared)
    }

    static func usesLumenChrome(item: PresentedItem?, flags: LumenFlags) -> Bool {
        switch item {
        case .notebook?:
            return flags.notebook
        case .document(let path)?:
            return path.lowercased().hasSuffix(".pdf") && flags.pdf
        default:
            return false
        }
    }

    static func showsTabStrip(lumen: Bool, count: Int) -> Bool {
        !lumen || count > 1
    }

    // MARK: Panes

    @ViewBuilder
    private func panes(in size: CGSize) -> some View {
        if let active = workspace.active {
            if allowsSplit, let split = workspace.split {
                let ratio = dragRatio ?? workspace.splitRatio
                let leading = max(0, (size.width - dividerWidth) * ratio)
                HStack(spacing: 0) {
                    editor(active)
                        .frame(width: leading)
                        .clipped()
                    WorkspaceDivider(
                        width: dividerWidth,
                        scrollTogether: workspace.scrollTogether,
                        onToggleScrollTogether: workspace.toggleScrollTogether,
                        onSwap: workspace.swapSides,
                        onCloseSplit: workspace.closeSplit,
                        onDrag: { x in dragRatio = Self.ratio(x: x, width: size.width, divider: dividerWidth) },
                        onEnd: {
                            if let dragRatio { workspace.setSplitRatio(dragRatio, save: true) }
                            dragRatio = nil
                        },
                        onStep: { step in workspace.setSplitRatio(workspace.splitRatio + step, save: true) }
                    )
                    editor(split)
                        .frame(maxWidth: .infinity)
                        .clipped()
                }
                .coordinateSpace(.named(WorkspaceDivider.space))
            } else {
                editor(active)
            }
        }
    }

    static func ratio(x: CGFloat, width: CGFloat, divider: CGFloat) -> Double {
        let usable = max(width - divider, 1)
        return min(max(Double((x - divider / 2) / usable), WorkspaceState.minRatio), 1 - WorkspaceState.minRatio)
    }

    private func editor(_ tab: OpenTab) -> some View {
        WorkspaceTabEditor(
            tab: tab,
            startPage: workspace.page(of: tab),
            onClose: { close(tab.id) },
            onLibrary: onLibrary,
            onNewTab: {
                switcherBeside = false
                showsSwitcher = true
            },
            onOpenBeside: allowsSplit && workspace.split == nil ? {
                workspace.activate(tab.id)
                switcherBeside = true
                showsSwitcher = true
            } : nil,
            onScrollFraction: { fraction in
                workspace.reportScroll(from: tab.id, fraction: fraction)
            },
            syncedScroll: workspace.scrollTogether ? workspace.syncedScroll : nil
        ) { page in
            workspace.notePage(tab.id, page: page)
            if tab.id == workspace.activeID { store.notePosition(pageID: page) }
        }
        .id("\(tab.id)-\(tab.generation)")
    }

    private func close(_ id: UUID) {
        if !workspace.close(id) { onEmpty() }
    }

    private func closeAll() {
        workspace.closeAll()
        onEmpty()
    }

    // MARK: The floating window

    private func floatingWindow(_ tab: OpenTab, in container: CGSize) -> some View {
        let frame = Self.clamped(floatFrame ?? Self.defaultFloatFrame(in: container), in: container)
        return WorkspaceFloatingWindow(
            title: store.tabTitle(tab), symbol: tab.symbol,
            onFront: { workspace.activate(tab.id) },
            onClose: workspace.closeFloating,
            onMove: { delta in
                floatFrame = Self.clamped(frame.offsetBy(dx: delta.width, dy: delta.height), in: container)
            },
            onResize: { delta in
                var next = frame
                next.size.width += delta.width
                next.size.height += delta.height
                floatFrame = Self.clamped(next, in: container)
            }
        ) {
            editor(tab)
        }
        .frame(width: frame.width, height: frame.height)
        .offset(x: frame.minX, y: frame.minY)
    }

    static let minFloatSize = CGSize(width: 260, height: 280)

    static func defaultFloatFrame(in container: CGSize) -> CGRect {
        let size = CGSize(width: min(340, container.width - 32), height: min(440, container.height - 32))
        return CGRect(x: container.width - size.width - 16, y: container.height - size.height - 16, width: size.width, height: size.height)
    }

    /// Keeps the window on screen and at least the minimum size.
    static func clamped(_ rect: CGRect, in container: CGSize) -> CGRect {
        let margin: CGFloat = 8
        let width = min(max(rect.width, minFloatSize.width), max(container.width - 2 * margin, minFloatSize.width))
        let height = min(max(rect.height, minFloatSize.height), max(container.height - 2 * margin, minFloatSize.height))
        let x = min(max(rect.minX, margin), max(container.width - width - margin, margin))
        let y = min(max(rect.minY, margin), max(container.height - height - margin, margin))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// The editor of one tab, as the library used to show it full screen.
private struct WorkspaceTabEditor: View {
    let tab: OpenTab
    /// The page the editor opens on: where it was last, also after the tab
    /// was in the background.
    let startPage: String?
    let onClose: () -> Void
    let onLibrary: () -> Void
    let onNewTab: () -> Void
    var onOpenBeside: (() -> Void)?
    var onScrollFraction: ((Double) -> Void)?
    var syncedScroll: WorkspaceScrollSync?
    let onPage: (String?) -> Void

    @Environment(LibraryStore.self) private var store

    /// An encrypted note or notebook that may not open now (M8, M9): a
    /// tab restored from last time, or one whose lock came back.
    private var isClosed: Bool {
        // Read again when the lock state or the library changes.
        _ = store.encryption
        _ = store.revision
        return WorkspaceLock.isClosed(tab.item, path: tab.path) { store.backend?.notebookAccess($0) }
    }

    var body: some View {
        let _ = EditorBodies.ran(.tab)
        if isClosed {
            if LumenFlags.shared.shell {
                WorkspaceLockedTab(title: nil) { store.open(path: tab.path) }
                    .lumenDocumentHeader {
                        InkIconButton(WSL.tr("Library"), systemImage: "chevron.backward", action: onLibrary)
                            .accessibilityIdentifier("workspace.library")
                        Text(verbatim: store.tabTitle(tab))
                            .font(.headline)
                            .lineLimit(wrappingAtLargeSizes: 1)
                            .accessibilityAddTraits(.isHeader)
                    } actions: {
                        InkIconButton(WSL.tr("New tab"), systemImage: "plus", action: onNewTab)
                            .accessibilityIdentifier("workspace.new")
                        InkIconButton("Close", systemImage: "xmark", action: onClose)
                            .accessibilityIdentifier("workspace.locked.close")
                    }
            } else {
                WorkspaceLockedTab(title: store.tabTitle(tab)) { store.open(path: tab.path) }
            }
        } else {
            content
        }
    }

    private var content: some View {
        Group {
            switch tab.item {
            case .note(let path, _):
                MarkdownEditorScreen(path: path, line: tab.line, origin: tab.origin, onClose: onClose)
            case .notebook(let notebook):
                if let backend = store.backend {
                    NotebookEditorScreen(
                        notebook: notebook, library: backend, origin: tab.origin,
                        startPageID: startPage, searchBoxes: tab.searchBoxes
                    ) {
                        onClose()
                    }
                    .libraryToast(store)
                }
            case .document(let path):
                if let backend = store.backend {
                    DocumentReaderScreen(path: path, library: backend, origin: tab.origin, startPosition: startPage) { onClose() }
                        .libraryToast(store)
                }
            case .knowledge(let path):
                KnowledgeFileScreen(path: path) { onClose() }
                    .libraryToast(store)
            case .file:
                EmptyView()
            }
        }
        .environment(\.workspacePane, WorkspacePaneContext(
            path: tab.path,
            onPage: onPage,
            onOpenBeside: onOpenBeside,
            onLibrary: onLibrary,
            onNewTab: onNewTab,
            onScrollFraction: onScrollFraction,
            syncedScroll: syncedScroll,
            tabID: tab.id
        ))
    }
}

/// Whether a tab may show its content. Decided before the editor is made, so a locked page never shows, not even
/// for one frame; an access that can't be read (no library yet) keeps the tab closed.
enum WorkspaceLock {
    static func isClosed(_ item: PresentedItem, path: String, access: (String) -> NotebookAccessKind?) -> Bool {
        switch item {
        case .note(let notePath, _) where notePath.lowercased().hasSuffix(".md.age"):
            return access(notePath) != .open
        case .notebook:
            return access(path) != .open
        default:
            return false
        }
    }
}

/// In place of a tab that is locked: no page, no text, just the name and
/// a way to unlock. The password screen comes up once by itself, as on the board; Unlock asks again after Cancel.
private struct WorkspaceLockedTab: View {
    let title: String?
    let onUnlock: () -> Void

    @Environment(\.inkColors) private var colors
    @State private var asked = false

    var body: some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 72, height: 72)
                .background(Circle().fill(colors.accentContainer))
                .accessibilityHidden(true)
            if let title {
                Text(verbatim: title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
            }
            InkButton(EL.tr("Unlock"), action: onUnlock)
                .accessibilityIdentifier("tab.unlock")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .accessibilityIdentifier("workspace.lockedTab")
        .task {
            guard !asked else { return }
            asked = true
            onUnlock()
        }
    }
}

// MARK: - Tab strip

private struct WorkspaceTabStrip: View {
    @Bindable var workspace: WorkspaceModel
    let allowsSplit: Bool
    let onLibrary: () -> Void
    /// Opens the quick switcher; true to show the choice beside the front tab.
    let onNew: (Bool) -> Void
    let onClose: (UUID) -> Void
    let onCloseAll: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store
    @Environment(\.inksteadWindow) private var window
    @State private var groupingTabIDs: [UUID]?
    @State private var groupName = ""

    /// M9: moves a tab to a window of its own (like Android's "Open in New Window").
    private func openInNewWindow(_ tab: OpenTab) {
        if InksteadWindows.open(path: tab.path, page: workspace.page(of: tab)) { onClose(tab.id) }
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            stripButton(WSL.tr("Library"), symbol: "square.grid.2x2", id: "workspace.library", action: onLibrary)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Spacing.s1) {
                        ForEach(workspace.tabs) { tab in
                            chip(tab).id(tab.id)
                        }
                    }
                    .padding(.horizontal, Tokens.Spacing.s1)
                }
                .onChange(of: workspace.activeID) { _, id in
                    withAnimation(InkMotion.movement(Tokens.Motion.scroll)) { proxy.scrollTo(id) }
                }
            }
            if allowsSplit {
                splitControls
            }
            if workspace.tabs.count > 1 {
                tabsMenu
            }
            stripButton(WSL.tr("New tab"), symbol: "plus", id: "workspace.new") { onNew(false) }
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        // A 48 pt tab strip stops growing at the largest standard size (HIG: Toolbars); each tab shows whole in
        // the Large Content Viewer.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: Tokens.Size.hitTarget + Tokens.Spacing.s1)
        .background(colors.surfaceSunken)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
        .inkAlert(
            Text(verbatim: WSL.tr("Group notes")),
            isPresented: Binding(get: { groupingTabIDs != nil }, set: { if !$0 { groupingTabIDs = nil; groupName = "" } }),
            message: Text(verbatim: WSL.tr("Give this group of open tabs a name.")),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { groupName = "" },
                InkAlertAction(
                    Text(verbatim: WSL.tr("Group notes")),
                    isEnabled: !groupName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) { [ids = groupingTabIDs, name = groupName] in
                    if let ids { _ = workspace.groupTabs(ids, named: name) }
                    groupName = ""
                },
            ],
            field: AnyView(InkTextField(Text(verbatim: WSL.tr("Group name")), text: $groupName))
        )
    }

    private var tabsMenu: some View {
        InkMenuButton {
            InkMenuItemButton {
                groupName = ""
                groupingTabIDs = workspace.tabs.map(\.id)
            } label: {
                Label(WSL.tr("Group notes"), systemImage: "folder.badge.plus")
            }
            .accessibilityIdentifier("workspace.groupNotes")
            if !workspace.groups.isEmpty {
                Divider()
                ForEach(workspace.groups) { group in
                    InkMenuItemButton {
                        workspace.ungroup(group.id)
                    } label: {
                        Label(WSL.tr("Ungroup") + " \(group.name)", systemImage: "folder.badge.minus")
                    }
                }
            }
            Divider()
            InkMenuItemButton(role: .destructive, action: onCloseAll) {
                Label(WSL.tr("Close all tabs"), systemImage: "xmark.circle")
            }
            .accessibilityIdentifier("workspace.closeAll")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: WSL.tr("Tab options")))
        .accessibilityIdentifier("workspace.tabsMenu")
    }

    @ViewBuilder
    private var splitControls: some View {
        if workspace.split != nil {
            InkTapArea(action: workspace.toggleScrollTogether) {
                Image(systemName: workspace.scrollTogether ? "link.circle.fill" : "link.circle")
                    .font(.body.weight(.medium))
                    .foregroundStyle(workspace.scrollTogether ? colors.accent : colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: WSL.tr("Scroll together")))
            .accessibilityAddTraits(workspace.scrollTogether ? .isSelected : [])
            .accessibilityIdentifier("workspace.scrollTogether")
            stripButton(WSL.tr("Swap sides"), symbol: "arrow.left.arrow.right", id: "workspace.swap", action: workspace.swapSides)
            stripButton(WSL.tr("Close split view"), symbol: "rectangle", id: "workspace.unsplit", action: workspace.closeSplit)
        } else {
            InkMenuButton {
                ForEach(workspace.tabs.filter { $0.id != workspace.activeID }) { tab in
                    InkMenuItemButton { workspace.openBeside(tab.id) } label: { Label(store.tabTitle(tab), systemImage: tab.symbol) }
                }
                Divider()
                InkMenuItemButton { onNew(true) } label: { Label(WSL.tr("Choose an item…"), systemImage: "magnifyingglass") }
            } label: {
                Image(systemName: "rectangle.split.2x1")
                    .font(.body.weight(.medium))
                    .foregroundStyle(colors.onSurface)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: WSL.tr("Open beside")))
            .accessibilityIdentifier("workspace.split")
        }
    }

    private func switchShortcut(for tab: OpenTab) -> KeyboardShortcut? {
        let tabs = workspace.tabs
        guard LumenFlags.shared.shell, tabs.count > 1,
              let active = tabs.firstIndex(where: { $0.id == workspace.activeID }) else { return nil }
        if tabs[(active + 1) % tabs.count].id == tab.id {
            return KeyboardShortcut(.tab, modifiers: .control)
        }
        if tabs[(active + tabs.count - 1) % tabs.count].id == tab.id {
            return KeyboardShortcut(.tab, modifiers: [.control, .shift])
        }
        return nil
    }

    private func chip(_ tab: OpenTab) -> some View {
        let isActive = tab.id == workspace.activeID
        let isBeside = tab.id == workspace.splitID
        let isFloating = tab.id == workspace.pipID
        let group = workspace.group(for: tab.path)
        return HStack(spacing: Tokens.Spacing.s1) {
            InkTapArea {
                guard workspace.activeID != tab.id else { return }
                guard FrameClock.shared.isMeasuring else {
                    workspace.activate(tab.id)
                    return
                }
                let mark: StaticString = "switch document tab"
                let destination: StaticString
                switch tab.item {
                case .notebook: destination = "switch to notebook"
                case .note: destination = "switch to note"
                default: destination = "switch to other document"
                }
                Perf.begin(mark)
                Perf.begin(destination)
                workspace.activate(tab.id)
                Perf.endAtNextFrame(destination)
                Perf.endAtNextFrame(mark)
            } label: {
                HStack(spacing: Tokens.Spacing.s1) {
                    if let group {
                        Text(verbatim: group.name)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(colors.onAccentContainer)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(colors.accentContainer))
                            .lineLimit(1)
                    }
                    Image(systemName: tab.symbol)
                        .font(.footnote)
                        .foregroundStyle(isActive ? colors.accent : colors.onSurfaceMuted)
                    Text(verbatim: store.tabTitle(tab))
                        .font(.subheadline.weight(isActive ? .semibold : .regular))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                        .frame(maxWidth: 220, alignment: .leading)
                        .accessibilityIdentifier("workspace.tabTitle")
                    if isBeside {
                        Image(systemName: "rectangle.righthalf.filled")
                            .font(.caption)
                            .foregroundStyle(colors.accent)
                            .accessibilityLabel(Text(verbatim: WSL.tr("Beside")))
                    } else if isFloating {
                        Image(systemName: "pip")
                            .font(.caption)
                            .foregroundStyle(colors.accent)
                            .accessibilityLabel(Text(verbatim: WSL.tr("Floating")))
                    }
                }
                .padding(.leading, Tokens.Spacing.s3)
                .padding(.trailing, isActive ? 0 : Tokens.Spacing.s3)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .keyboardShortcut(switchShortcut(for: tab))
            .accessibilityIdentifier("workspace.tab")
            .accessibilityShowsLargeContentViewer { Text(verbatim: store.tabTitle(tab)) }
            .accessibilityAddTraits(isActive ? .isSelected : [])
            // The tab menu as screen reader actions (UI-20 item 4).
            .accessibilityActions {
                if allowsSplit, workspace.canOpenBeside(tab.id) {
                    InkMenuItemButton(WSL.tr("Open beside")) { workspace.openBeside(tab.id) }
                }
                if allowsSplit, workspace.canFloat(tab.id) {
                    InkMenuItemButton(WSL.tr("Float")) { workspace.float(tab.id) }
                }
                if InksteadWindows.canOpen {
                    InkMenuItemButton(WSL.tr("Open in New Window")) { openInNewWindow(tab) }
                }
                InkMenuItemButton(WSL.tr("Group notes")) {
                    groupName = ""
                    groupingTabIDs = [tab.id]
                }
                if group != nil {
                    InkMenuItemButton(WSL.tr("Remove from group")) { workspace.removeTabFromGroup(tab.id) }
                }
                InkMenuItemButton(WSL.tr("Close tab")) { onClose(tab.id) }
                if workspace.tabs.count > 1 {
                    InkMenuItemButton(WSL.tr("Close other tabs")) { workspace.closeOthers(tab.id) }
                    InkMenuItemButton(WSL.tr("Close all tabs")) { onCloseAll() }
                }
            }
            // Close on the open tab only, as Safari's tabs (ws-tabs); the others close from their menu or VoiceOver.
            if isActive {
                InkTapArea { onClose(tab.id) } label: {
                    Image(systemName: "xmark")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: WSL.tr("Close tab")))
                .keyboardShortcut(LumenFlags.shared.shell ? KeyboardShortcut("w", modifiers: .command) : nil)
                .accessibilityIdentifier("workspace.tab.close")
            }
        }
        .padding(.trailing, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(isActive || isBeside ? colors.surfaceRaised : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(isActive ? colors.outlineStrong : Color.clear, lineWidth: 1)
        )
        .contextMenu {
            if allowsSplit {
                if workspace.canOpenBeside(tab.id) {
                    InkMenuItemButton { workspace.openBeside(tab.id) } label: { Label(WSL.tr("Open beside"), systemImage: "rectangle.split.2x1") }
                }
                if workspace.canFloat(tab.id) {
                    InkMenuItemButton { workspace.float(tab.id) } label: { Label(WSL.tr("Float"), systemImage: "pip.enter") }
                }
            }
            if InksteadWindows.canOpen {
                InkMenuItemButton { openInNewWindow(tab) } label: {
                    Label(WSL.tr("Open in New Window"), systemImage: "macwindow.badge.plus")
                }
                .accessibilityIdentifier("workspace.tab.newWindow")
            }
            InkMenuItemButton {
                groupName = ""
                groupingTabIDs = [tab.id]
            } label: {
                Label(WSL.tr("Group notes"), systemImage: "folder.badge.plus")
            }
            if !workspace.groups.isEmpty {
                ForEach(workspace.groups) { existing in
                    if existing.id != group?.id {
                        InkMenuItemButton { workspace.addTab(tab.id, toGroup: existing.id) } label: {
                            Label(existing.name, systemImage: "folder")
                        }
                    }
                }
            }
            if group != nil {
                InkMenuItemButton { workspace.removeTabFromGroup(tab.id) } label: {
                    Label(WSL.tr("Remove from group"), systemImage: "folder.badge.minus")
                }
            }
            Divider()
            InkMenuItemButton { onClose(tab.id) } label: { Label(WSL.tr("Close tab"), systemImage: "xmark") }
            if workspace.tabs.count > 1 {
                InkMenuItemButton { workspace.closeOthers(tab.id) } label: { Label(WSL.tr("Close other tabs"), systemImage: "xmark.square") }
                InkMenuItemButton(role: .destructive, action: onCloseAll) {
                    Label(WSL.tr("Close all tabs"), systemImage: "xmark.circle")
                }
            }
        }
        // M9: dragged to the edge of the screen, the tab moves to a new window.
        .onDrag {
            InksteadWindows.itemProvider(path: tab.path, page: workspace.page(of: tab), from: window.id, text: false)
        }
    }

    private func stripButton(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(id)
    }
}

// MARK: - Divider

private struct WorkspaceDivider: View {
    let width: CGFloat
    let scrollTogether: Bool
    let onToggleScrollTogether: () -> Void
    let onSwap: () -> Void
    let onCloseSplit: () -> Void
    /// The finger's x in the panes' coordinates.
    let onDrag: (CGFloat) -> Void
    let onEnd: () -> Void
    /// Assistive step, ±0.05 of the width.
    let onStep: (Double) -> Void

    @Environment(\.inkColors) private var colors
    @State private var isDragging = false

    var body: some View {
        ZStack {
            Rectangle().fill(colors.surfaceSunken)
            Rectangle().fill(colors.outline).frame(width: 1)
            Capsule()
                .fill(isDragging ? colors.accent : colors.outlineStrong)
                .frame(width: 5, height: 44)
        }
        .frame(width: width)
        .contentShape(Rectangle().inset(by: -8))
        .gesture(
            DragGesture(minimumDistance: 1, coordinateSpace: .named(WorkspaceDivider.space))
                .onChanged { value in
                    isDragging = true
                    onDrag(value.location.x)
                }
                .onEnded { _ in
                    isDragging = false
                    onEnd()
                }
        )
        .contextMenu {
            InkMenuItemButton(action: onToggleScrollTogether) {
                Label(WSL.tr("Scroll together"), systemImage: scrollTogether ? "checkmark" : "link")
            }
            InkMenuItemButton(action: onSwap) { Label(WSL.tr("Swap sides"), systemImage: "arrow.left.arrow.right") }
            InkMenuItemButton(action: onCloseSplit) { Label(WSL.tr("Close split view"), systemImage: "rectangle") }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: WSL.tr("Divider")))
        .accessibilityIdentifier("workspace.divider")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onStep(0.05)
            case .decrement: onStep(-0.05)
            @unknown default: break
            }
        }
    }

    static let space = "workspace.panes"
}

// MARK: - Floating window

private struct WorkspaceFloatingWindow<Content: View>: View {
    let title: String
    let symbol: String
    let onFront: () -> Void
    let onClose: () -> Void
    let onMove: (CGSize) -> Void
    let onResize: (CGSize) -> Void
    @ViewBuilder let content: () -> Content

    @Environment(\.inkColors) private var colors
    @State private var lastMove: CGSize = .zero
    @State private var lastResize: CGSize = .zero

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: symbol).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                Text(verbatim: title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
                Spacer(minLength: Tokens.Spacing.s1)
                windowButton(WSL.tr("Bring to front"), symbol: "arrow.up.left.and.arrow.down.right", id: "pip.front", action: onFront)
                windowButton(WSL.tr("Close window"), symbol: "xmark", id: "pip.close", action: onClose)
            }
            .padding(.leading, Tokens.Spacing.s3)
            .frame(height: 36)
            .background(colors.surfaceSunken)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        onMove(CGSize(width: value.translation.width - lastMove.width, height: value.translation.height - lastMove.height))
                        lastMove = value.translation
                    }
                    .onEnded { _ in lastMove = .zero }
            )
            .accessibilityIdentifier("pip.titlebar")
            content()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
        }
        .background(colors.surface)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .strokeBorder(colors.outlineStrong, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.22), radius: 20, y: 10)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption2.weight(.bold))
                .rotationEffect(.degrees(90))
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: 32, height: 32)
                .background(Circle().fill(colors.surfaceRaised))
                .contentShape(Rectangle())
                .padding(4)
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            onResize(CGSize(width: value.translation.width - lastResize.width, height: value.translation.height - lastResize.height))
                            lastResize = value.translation
                        }
                        .onEnded { _ in lastResize = .zero }
                )
                .accessibilityLabel(Text(verbatim: WSL.tr("Resize")))
                .accessibilityIdentifier("pip.resize")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }

    private func windowButton(_ title: String, symbol: String, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(id)
    }
}

// MARK: - Library

/// The pill over the library that brings the tabs back.
struct WorkspaceTabsPill: View {
    let count: Int
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            Label(WSL.format("%lld tabs", count), systemImage: "square.on.square")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onAccent)
                .padding(.horizontal, Tokens.Spacing.s4)
                .frame(minHeight: Tokens.Size.hitTarget)
                .background(Capsule().fill(colors.accent))
                .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        }
        .accessibilityIdentifier("workspace.pill")
    }
}
