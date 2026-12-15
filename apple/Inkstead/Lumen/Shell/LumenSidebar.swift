// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The selected label also changes weight. Keep the extra shape cue where colour alone is insufficient.
struct LumenControlContrast: DynamicProperty {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @Environment(\.inkEInk) private var eink

    var needsEdge: Bool {
        Self.requiresEdge(increased: DisplaySettings.shared.contrast.resolve(system: contrast == .increased),
                          differentiate: differentiate, eink: eink)
    }

    var edgeWidth: CGFloat { needsEdge ? 1.5 : 0 }

    static func requiresEdge(increased: Bool, differentiate: Bool, eink: Bool) -> Bool {
        increased || differentiate || eink
    }
}

extension EnvironmentValues {
    /// The folder and tag rows share the selected place's appearance.
    @Entry var lumenSidebarRows = false
}

/// The iPad sidebar of the Lumen shell (Lumen kit shell.js, design/elements/sidebar.json): the library switcher,
/// Search, Today, Recent, Pinned and All notes, the folders, Trash under More, and the sync row at the foot. The additional places
/// (Tags, Voice notes, Study, Tasks, the task views, the knowledge places) only show with
/// `extraPlaces` on (LumenShellPlaces). Rows are 40 pt with 12 pt corners; the chosen row is tint-soft with its label,
/// icon and count in the accent, semibold, with an edge for additional contrast. The pane is the system's
/// floating glass sidebar on iOS 26 and the raised surface with its edge otherwise.
struct LumenSidebar: View {
    let selection: SidebarSelection
    let showsExtraPlaces: Bool
    let onSelect: (SidebarSelection) -> Void
    let onSettings: () -> Void
    var onSyncSettings: () -> Void = {}
    var onAddDevice: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var aiState = AIState()
    @State private var showsTags = false
    @State private var counts: [LibrarySection: Int] = [:]
    @State private var viewCounts: [String: Int] = [:]

    var body: some View {
        // The footer sits under the list, not over it: the list ends at its hairline, so its last rows (Tasks, Trash)
        // scroll fully above the sync row instead of showing through it on the glass pane.
        VStack(spacing: 0) {
            places
            if !typeSize.isAccessibilitySize {
                // The footer: a hairline above, the sync row and Settings, 12 pt from the bottom (shell.js).
                VStack(spacing: 0) {
                    colors.outline.frame(height: 0.5).accessibilityHidden(true)
                    syncRow
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .padding(.top, Tokens.Spacing.s1)
                        .padding(.bottom, Tokens.Spacing.s3)
                }
            }
        }
        // One header (board shell.js `sb-lib`): the brand tile with the library switcher in the bar, beside the
        // system's button that hides the sidebar. The wordmark and the library row under it said the same twice.
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { SidebarCollabBlock(lumenHeader: true) }
        }
        .modifier(LumenSidebarPane())
        .readsAIState(LumenFlags.shared.ai ? libraryAI(store.backend) : nil, into: $aiState)
        .onChange(of: store.backend.map(ObjectIdentifier.init)) {
            if LumenFlags.shared.ai { aiState = libraryAI(store.backend)?.aiState ?? AIState() }
        }
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lumen.sidebar")
        .task(id: "\(store.revision)|\(showsExtraPlaces)|" + KnowledgeSettings.shared.savedTaskViews.map(\.id).joined(separator: ",")) {
            await loadCounts()
        }
    }

    /// The places, the folders and More, in the system's sidebar list.
    private var places: some View {
        List {
            Section {
                ForEach(LumenShellPlaces.topGroup) { section in
                    if section == .search {
                        row(placeRow(section).keyboardShortcut("f", modifiers: [.command, .shift]))
                    } else {
                        row(placeRow(section))
                    }
                }
            }
            Section {
                row(SidebarFolderList(parent: "", depth: 0, selection: selection, onSelect: onSelect))
            } header: {
                header(Text("Folders"))
            }
            if !store.savedSearches.isEmpty {
                Section {
                    ForEach(store.savedSearches) { saved in
                        row(SidebarSavedSearchRow(saved: saved) { store.openSavedSearch(saved) })
                    }
                } header: {
                    header(Text(search: "Saved searches"))
                }
            }
            Section {
                if LumenShellPlaces.showsTags(showsExtraPlaces: showsExtraPlaces) {
                    row(tagsGroup)
                }
                ForEach(LumenShellPlaces.moreGroup(showsExtraPlaces: showsExtraPlaces)) { row(placeRow($0)) }
                // Knowledge as one place (LumenFlags.knowledge): the graph, daily notes and database views.
                if LumenKnowledge.isOn {
                    row(LumenSidebarRow(title: Text(verbatim: LumenKnowledgeStrings.tr("Knowledge")),
                                        systemImage: "point.3.connected.trianglepath.dotted",
                                        identifier: "sidebar.knowledge.hub",
                                        isSelected: selection == .knowledge(LumenKnowledge.place)) {
                        onSelect(.knowledge(LumenKnowledge.place))
                    })
                }
                if LumenShellPlaces.showsAIHome(lumen: LumenFlags.shared.ai, state: aiState) {
                    row(LumenSidebarRow(title: Text(verbatim: LumenAIStrings.tr("AI")), systemImage: "sparkles",
                                        identifier: "sidebar.ai", isSelected: false) { store.showsAIHome = true })
                }
                if LumenShellPlaces.showsSavedViews(showsExtraPlaces: showsExtraPlaces) {
                    row(SavedTaskViewRows(selection: selection, counts: viewCounts, onSelect: onSelect))
                    if !LumenFlags.shared.tasks {
                        row(KnowledgeSidebarBlock(selection: selection, onSelect: onSelect, showsToday: false))
                    }
                }
            } header: {
                header(Text("More"))
            }
            // At the accessibility text sizes the sync row scrolls with the rest (UI-21).
            if typeSize.isAccessibilitySize {
                Section { row(syncRow) }
            }
        }
        .listStyle(.sidebar)
        .listSectionSpacing(0)
        .environment(\.defaultMinListHeaderHeight, 0)
        .environment(\.defaultMinListRowHeight, Tokens.Size.hitTarget)
        .environment(\.lumenSidebarRows, true)
    }

    private var syncRow: some View {
        LumenSidebarSyncRow(onSettings: onSettings, onSyncSettings: onSyncSettings, onAddDevice: onAddDevice)
    }

    private func placeRow(_ section: LibrarySection) -> some View {
        LumenSidebarRow(section: section, isSelected: selection == .section(section), count: count(section)) {
            onSelect(.section(section))
        }
    }

    /// A section header: semibold 12.5 in the secondary label colour (shell.js).
    private func header(_ text: Text) -> some View {
        text.font(.caption.weight(.semibold)).foregroundStyle(SidebarTokens.subtitle(colors))
    }

    /// One row of the list: the row draws its own selection, so the list adds no background or line.
    private func row(_ content: some View) -> some View {
        content
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
    }

    /// All notes always shows its count; Pinned and Tasks only when there is something.
    private func count(_ section: LibrarySection) -> Int? {
        switch section {
        case .allNotes: counts[.allNotes]
        case .pinned, .tasks: counts[section].flatMap { $0 > 0 ? $0 : nil }
        default: nil
        }
    }

    private var tagsGroup: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                placeRow(.tags)
                if !store.tags.isEmpty {
                    InkTapArea {
                        withInkAnimation(Tokens.Motion.disclosure) { showsTags.toggle() }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(showsTags ? PlacesBidi.openDisclosure(layoutDirection) : 0))
                            .foregroundStyle(SidebarTokens.rowIcon(colors))
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(showsTags ? Text("Hide tags") : Text("Show tags"))
                }
            }
            if showsTags {
                ForEach(TagNode.tree(store.tags)) { node in
                    SidebarTagRow(node: node, depth: 0, selection: selection, onSelect: onSelect)
                }
            }
        }
    }

    /// The counts beside Pinned, All notes and Tasks, from the library through the core, off the main thread.
    private func loadCounts() async {
        guard let backend = store.backend else { return }
        let box = UncheckedSendable(backend)
        let extra = showsExtraPlaces
        let views = extra ? KnowledgeSettings.shared.savedTaskViews.filter(\.showInSidebar) : []
        let found = await Task.detached(priority: .utility) { () -> ([LibrarySection: Int], [String: Int]) in
            var counts: [LibrarySection: Int] = [
                .pinned: (try? box.value.pinnedItems().count) ?? 0,
                .allNotes: AllNotes.count(box.value),
            ]
            var perView: [String: Int] = [:]
            if extra, box.value.knowledge != nil {
                let open = ((try? box.value.knowledge?.tasks(TaskQuery())) ?? []).filter { !$0.done }
                counts[.tasks] = open.count
                for view in views {
                    perView[view.id] = open.filter(TaskFilters(view: view).matches).count
                }
            }
            return (counts, perView)
        }.value
        guard !Task.isCancelled else { return }
        counts = found.0
        viewCounts = found.1
    }
}

/// Layout rules for Lumen sidebar rows at accessibility text sizes so long single words
/// (like "Flashcards") keep the full sidebar width instead of breaking mid-word.
enum LumenSidebarLayout {
    static let maxIconWidth: CGFloat = 32

    static func stacksHeader(_ typeSize: DynamicTypeSize) -> Bool {
        typeSize.isAccessibilitySize
    }

    static func iconWidth(scaled: CGFloat, typeSize: DynamicTypeSize) -> CGFloat {
        typeSize.isAccessibilitySize ? min(scaled, maxIconWidth) : scaled
    }
}

/// A place in the Lumen sidebar: a 22 pt icon in the label colour, the name (medium 15) and the count (medium 14,
/// digits of equal width), 40 pt high with 12 pt corners (board shell.js `sb-row`). The chosen row is tint-soft with icon, name and count
/// in the accent, semibold. The fill crossfades except in e-ink mode.
struct LumenSidebarRow: View {
    let title: Text
    let systemImage: String
    let identifier: String
    private var controlContrast = LumenControlContrast()
    private var drawing: LumenShellIcon?
    let isSelected: Bool
    var count: Int?
    let action: () -> Void

    init(section: LibrarySection, isSelected: Bool, count: Int? = nil, action: @escaping () -> Void) {
        self.init(title: Text(section.title), systemImage: section.systemImage, identifier: "sidebar.\(section.rawValue)",
                  isSelected: isSelected, count: count, action: action)
        drawing = LumenShellIcon(section)
    }

    /// A place that is not a library section (Knowledge under its Lumen flag).
    init(title: Text, systemImage: String, identifier: String, isSelected: Bool, count: Int? = nil,
         action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.identifier = identifier
        self.isSelected = isSelected
        self.count = count
        self.action = action
    }

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 22
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var iconSize: CGFloat = 18

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let stacked = LumenSidebarLayout.stacksHeader(typeSize)
        let width = LumenSidebarLayout.iconWidth(scaled: iconWidth, typeSize: typeSize)
        let iconView = Group {
            if let drawing {
                drawing.sidebarImage.resizable().scaledToFit().frame(width: width, height: width)
            } else {
                Image(systemName: systemImage).font(.system(size: min(iconSize, LumenSidebarLayout.maxIconWidth)))
            }
        }
        .foregroundStyle(isSelected ? colors.accent : SidebarTokens.rowIcon(colors))
        .frame(width: width)
        let titleView = title
            .font(.system(size: textSize, weight: isSelected ? .semibold : .medium))
            .foregroundStyle(isSelected ? colors.accent : SidebarTokens.row(colors))
            .lineLimit(wrappingAtLargeSizes: 1)
            .minimumScaleFactor(stacked ? 0.75 : 1)
            .allowsTightening(stacked)

        InkTapArea(action: action) {
            Group {
                if stacked {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        HStack(spacing: Tokens.Spacing.s2) {
                            iconView
                            Spacer(minLength: 0)
                            if let count {
                                LumenSidebarCount(value: count, selected: isSelected)
                            }
                        }
                        titleView
                    }
                    .padding(.vertical, Tokens.Spacing.s2)
                } else {
                    HStack(spacing: Tokens.Spacing.s3) {
                        iconView
                        titleView
                        Spacer(minLength: 0)
                        if let count {
                            LumenSidebarCount(value: count, selected: isSelected)
                        }
                    }
                }
            }
            .padding(.leading, Tokens.Spacing.s3)
            .padding(.trailing, 14)
            .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
            .inkSelected(isSelected, in: shape, selectedFill: colors.tintSoft, edgeWidth: controlContrast.edgeWidth)
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(shape)
            .inkAnimation(Tokens.Motion.quick.named, value: isSelected)
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// The sync row at the sidebar's foot (shell.js footer, 52 pt): the sync state with its icon, its title (bold 13) and
/// when it last synced (medium 12), or the import or indexing under way, with Settings beside it. A tap opens the
/// sync details.
struct LumenSidebarSyncRow: View {
    let onSettings: () -> Void
    let onSyncSettings: () -> Void
    var onAddDevice: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var showsDetails = false
    /// In a compact window (Split View, Slide Over) the details show as a sheet with Done.
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// What the second line says instead of the last sync, while the library is busy.
    private var busyLabel: String? {
        if let run = store.importRun, !run.isFinished { return run.bannerLabel }
        if store.isIndexing, store.indexIsSlow, !store.indexState.ready { return IndexingHint.label(store.indexState) }
        return nil
    }

    var body: some View {
        let info = store.syncInfo
        HStack(spacing: Tokens.Spacing.s2) {
            InkTapArea {
                if info.isEnabled { showsDetails = true } else { onSyncSettings() }
            } label: {
                HStack(spacing: Tokens.Spacing.s3) {
                    SyncHealthIcon(health: info.health, transports: info.transports)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: info.health.title)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(SidebarTokens.row(colors))
                            .lineLimit(wrappingAtLargeSizes: 1)
                            .minimumScaleFactor(0.7)
                        if let busyLabel {
                            Text(verbatim: busyLabel)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(SidebarTokens.subtitle(colors))
                                .lineLimit(wrappingAtLargeSizes: 1)
                                .accessibilityIdentifier("sidebar.busy")
                        } else {
                            TimelineView(.periodic(from: ShellClock.start, by: 30)) { _ in
                                Text(verbatim: info.health.detail(deviceCount: info.deviceCount))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(SidebarTokens.subtitle(colors))
                                    .lineLimit(wrappingAtLargeSizes: 1)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text("Shows sync details and your devices"))
            .accessibilityIdentifier("sidebar.sync")
            .popover(isPresented: $showsDetails, arrowEdge: .leading) {
                SyncDetailsView(
                    onAddDevice: { showsDetails = false; onAddDevice() },
                    onSettings: { showsDetails = false; onSyncSettings() },
                    isSheet: sizeClass == .compact
                )
                .environment(store)
                .inkThemed()
                .frame(minWidth: 340, idealWidth: 360)
                .presentationCompactAdaptation(.sheet)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }

            InkTapArea(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.body)
                    .foregroundStyle(SidebarTokens.rowIcon(colors))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel(Text("Settings"))
            .accessibilityIdentifier("settings.open")
        }
        .frame(minHeight: 52)
        .inkAnimation(Tokens.Motion.syncStatus, value: info.health)
    }
}

/// The sidebar pane: the system's Liquid Glass sidebar on iOS 26; the raised surface with its 1 pt edge on iOS 18,
/// with Reduce Transparency or Increase Contrast and in e-ink mode (sidebar.json: Pane, Edge).
private struct LumenSidebarPane: ViewModifier {
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff

    func body(content: Content) -> some View {
        let reduce = InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
        if LumenGlass.isSolid(reduceTransparency: reduce, increasedContrast: contrast == .increased, eink: eink) {
            content
                .scrollContentBackground(.hidden)
                .background(SidebarTokens.pane(colors))
                .overlay(alignment: .trailing) {
                    SidebarTokens.edge(colors).frame(width: 1).ignoresSafeArea().accessibilityHidden(true)
                }
                .toolbarBackground(SidebarTokens.pane(colors), for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        } else {
            content
        }
    }
}
