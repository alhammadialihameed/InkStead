// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The iPhone shell of the Lumen design (Lumen kit shell.js, board iphone/Overview): a tab bar with Today, Notes and
/// Search, each place under a large title, and Settings behind the gear in each place's navigation bar. Notes is the
/// Notes home list with folders and notes pushed over it. Study, Tasks and Voice join as tabs only with `extraPlaces`
/// on (LumenShellPlaces). In that layout Search opens on the Notes stack. The tab bar is the
/// system's: the floating Liquid Glass capsule on iOS 26 with its minimize on scroll, the raised surface with Reduce
/// Transparency, Increase Contrast, in e-ink mode and on iOS 18.
struct LumenPhoneRootView: View {
    let showsExtraPlaces: Bool

    @State private var store: LibraryStore
    @State private var tab: LumenPhoneTab
    @State private var showsSettings = false
    @State private var settingsPage: SettingsPage?
    @State private var notesNavigator = LibraryNavigator(rootFolder: nil)
    @State private var todayNavigator = LibraryNavigator(rootFolder: nil)
    @State private var searchNavigator = LibraryNavigator(rootFolder: nil)
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink

    init(library: LibraryStore? = nil, showsExtraPlaces: Bool) {
        _store = State(initialValue: library ?? LibraryStore())
        self.showsExtraPlaces = showsExtraPlaces
        let tabs = LumenShellPlaces.phoneTabs(showsExtraPlaces: showsExtraPlaces)
        _tab = State(initialValue: LumenPhoneTab.start(saved: UserDefaults.standard.string(forKey: LumenPhoneTab.lastKey), tabs: tabs))
    }

    private var tabs: [LumenPhoneTab] { LumenShellPlaces.phoneTabs(showsExtraPlaces: showsExtraPlaces) }

    var body: some View {
        TabView(selection: $tab) {
            ForEach(tabs, id: \.self) { item in
                if item == .search {
                    // The search tab sits apart at the bar's end on iOS 26 (HIG: Tab bars, Search).
                    Tab(value: item, role: .search) {
                        content(item).libraryToast(store)
                    } label: {
                        Label(item.title, systemImage: item.systemImage)
                    }
                    .accessibilityIdentifier("lumen.tab.\(item.rawValue)")
                } else {
                    Tab(value: item) {
                        content(item).libraryToast(store)
                    } label: {
                        Label {
                            Text(verbatim: item.title)
                        } icon: {
                            if let icon = LumenShellIcon(rawValue: item.rawValue) {
                                icon.image(selected: tab == item)
                            } else {
                                Image(systemName: item.systemImage)
                            }
                        }
                    }
                    .accessibilityIdentifier("lumen.tab.\(item.rawValue)")
                }
            }
        }
        .tabViewStyle(.tabBarOnly)
        .environment(\.horizontalSizeClass, .compact)
        .tint(TabBarTokens.selected(colors))
        .modifier(LumenTabBarLook())
        // The selection tick (tab-bar.json, motion); none in e-ink mode, where nothing moves.
        .sensoryFeedback(.selection, trigger: tab) { _, _ in !eink }
        .libraryChrome(store)
        .modifier(CollabSheetModifier(store: store))
        .onChange(of: tab) { _, new in UserDefaults.standard.set(new.rawValue, forKey: LumenPhoneTab.lastKey) }
        // A new or empty library opens on Notes, where flow 1 starts, whatever tab was used last.
        .task(id: store.backend == nil) {
            guard tab != .notes, let backend = store.backend else { return }
            let empty = await Task.detached(priority: .userInitiated) {
                ((try? backend.listFolder("", sort: SortSpec())) ?? []).isEmpty
            }.value
            if empty { tab = .notes }
        }
        // M6: `inkstead://tasks` shows Tasks: its tab with the extra places, else on the Notes stack.
        .onChange(of: KnowledgeActions.shared.tasksRevision) { _, _ in show(.tasks) }
        .onChange(of: store.sectionRequest) { _, section in
            guard let section else { return }
            store.sectionRequest = nil
            show(section)
        }
        .onChange(of: store.folderRequest) { _, folder in
            guard let folder else { return }
            store.folderRequest = nil
            tab = .notes
            notesNavigator.goToFolder(folder)
        }
        // UI-15: the page the first run ended with.
        .onChange(of: FirstRun.shared.requestedPage, initial: true) { _, page in
            guard let page else { return }
            FirstRun.shared.requestedPage = nil
            settingsPage = page
            showsSettings = true
        }
        .sheet(isPresented: $showsSettings, onDismiss: { settingsPage = nil }) {
            SettingsView(page: settingsPage)
                .environment(store)
                .inkThemed()
                .presentationSizing(.page)
                .pairingRequestPrompt(store, isCovering: true)
        }
    }

    /// Settings, the same gear at the trailing end of every place's bar (HIG: Tab bars; shell.js nav bar).
    private var settingsItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            InkBarButton {
                showsSettings = true
            } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .accessibilityIdentifier("settings.open")
        }
    }

    private func show(_ section: LibrarySection) {
        let place = LumenShellPlaces.phoneDestination(section, showsExtraPlaces: showsExtraPlaces)
        tab = place.tab
        if place.tab == .notes { notesNavigator.stack = place.routes }
    }

    @ViewBuilder
    private func content(_ item: LumenPhoneTab) -> some View {
        switch item {
        case .today:
            LumenPlaceStack(navigator: todayNavigator) {
                // The Lumen Today sets its own title and over-line; the old Today gets them here.
                TodayView()
                    .modifier(ShellTodayTitle(title: item.title))
                    .toolbar { settingsItem }
            }
        case .notes:
            LumenPlaceStack(navigator: notesNavigator) {
                NotesHomeView()
                    .lumenLargeTitle(item.title)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            InkBarButton { show(.search) } label: {
                                Label(LibrarySection.search.title, systemImage: LibrarySection.search.systemImage)
                            }
                            .accessibilityIdentifier("lumen.notes.search")
                        }
                        settingsItem
                    }
            }
        case .search:
            LumenPlaceStack(navigator: searchNavigator) {
                SearchScreen()
                    .lumenLargeTitle(item.title)
                    .toolbar { settingsItem }
            }
        case .study:
            NavigationStack { StudyScreen().toolbar { settingsItem } }
        case .tasks:
            NavigationStack { KnowledgePlaceScreen(place: KnowledgePlace.tasks).toolbar { settingsItem } }
        case .voice:
            NavigationStack { VoiceNotesScreen().toolbar { settingsItem } }
        }
    }
}

/// The shell's large title with the date over-line for the old Today; nothing for the Lumen Today, which has its own.
private struct ShellTodayTitle: ViewModifier {
    let title: String

    func body(content: Content) -> some View {
        if LumenFlags.shared.today {
            content
        } else {
            content.lumenLargeTitle(title, overline: LumenTodayView.overline())
        }
    }
}

/// One tab's navigation stack, so a breadcrumb can jump back up and library places push over it.
private struct LumenPlaceStack<Root: View>: View {
    @Bindable var navigator: LibraryNavigator
    @ViewBuilder let root: () -> Root

    var body: some View {
        NavigationStack(path: $navigator.stack) {
            root().libraryDestinations(navigator)
        }
        .environment(navigator)
    }
}

/// The tab bar: the system's glass with its minimize on scroll (iOS 26), or the raised surface where glass gives way
/// (tab-bar.json, Bar and Edge): Reduce Transparency, Increase Contrast, e-ink mode, iOS 18.
private struct LumenTabBarLook: ViewModifier {
    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff

    func body(content: Content) -> some View {
        let reduce = InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
        let solid = LumenGlass.isSolid(reduceTransparency: reduce, increasedContrast: contrast == .increased, eink: eink)
        let minimizing: AnyView = {
            if #available(iOS 26, *), !solid { return AnyView(content.tabBarMinimizeBehavior(.onScrollDown)) }
            return AnyView(content)
        }()
        if solid {
            minimizing
                .toolbarBackground(TabBarTokens.bar(colors), for: .tabBar)
                .toolbarBackgroundVisibility(.visible, for: .tabBar)
        } else {
            minimizing
        }
    }
}
