// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum PhoneTab: String, Hashable {
    case today, notes, study, tasks, voice

    private static let lastKey = "phone.lastTab"

    /// The tab the app opens on (Ali, 2026-11-26, "Notities, dan laatste"): Notes the first time, then the tab used
    /// last. A new or empty library opens on Notes too (see PhoneRootView), where flow 1 starts.
    static var start: PhoneTab {
        UserDefaults.standard.string(forKey: lastKey).flatMap(PhoneTab.init(rawValue:)) ?? .notes
    }

    static func remember(_ tab: PhoneTab) {
        UserDefaults.standard.set(tab.rawValue, forKey: lastKey)
    }
}

/// Where the iPhone shows a place asked for by its section: the tab that is that place, or the Notes stack.
enum PhoneSectionRoute {
    static func destination(_ section: LibrarySection) -> (tab: PhoneTab, routes: [LibraryRoute]) {
        switch section {
        case .today: (.today, [])
        case .voiceNotes: (.voice, [])
        case .study: (.study, [])
        case .tasks: (.tasks, [])
        // All notes is the top folder on the iPhone's Notes stack, as its row pushes it.
        case .allNotes: (.notes, [.folder("")])
        default: (.notes, [.section(section)])
        }
    }
}

/// iPhone shell: a tab bar with Today, Notes, Study, Tasks and Voice. The
/// Notes tab starts with the sidebar's places as a list (design/app-frame.md);
/// folders, notes and editors push over it.
struct PhoneRootView: View {
    @State private var store: LibraryStore
    init(library: LibraryStore? = nil) {
        _store = State(initialValue: library ?? LibraryStore())
    }

    @State private var tab: PhoneTab = .start
    @State private var showsSettings = false
    @State private var settingsPage: SettingsPage?
    @State private var notesNavigator = LibraryNavigator(rootFolder: nil)

    var body: some View {
        // The toast sits inside each tab, so it stays above the tab bar.
        TabView(selection: $tab) {
            // The design's Today icon is the calendar (chrome.js TABS).
            Tab("Today", systemImage: "calendar", value: PhoneTab.today) {
                NavigationStack {
                    TodayView()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Notes", systemImage: LibrarySection.allNotes.systemImage, value: PhoneTab.notes) {
                NotesStack(navigator: notesNavigator) {
                    NotesHomeView()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Study", systemImage: LibrarySection.study.systemImage, value: PhoneTab.study) {
                NavigationStack {
                    // Settings in the same place on every tab (HIG: Tab bars).
                    StudyScreen()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
            Tab("Tasks", systemImage: LibrarySection.tasks.systemImage, value: PhoneTab.tasks) {
                NavigationStack {
                    KnowledgePlaceScreen(place: KnowledgePlace.tasks)
                        .toolbar {
                            // M6: todo.txt and calendar.txt from the Tasks tab.
                            ToolbarItem(placement: .topBarTrailing) {
                                InkMenuButton {
                                    NavigationLink { KnowledgePlaceScreen(place: KnowledgePlace.todo) } label: {
                                        KLabel("todo.txt", systemImage: "text.badge.checkmark")
                                    }
                                    NavigationLink { KnowledgePlaceScreen(place: KnowledgePlace.calendar) } label: {
                                        KLabel("calendar.txt", systemImage: "calendar")
                                    }
                                } label: {
                                    // iOS 26 draws the bar's own circle around it (HIG: Toolbars).
                                    if #available(iOS 26, *) {
                                        Image(systemName: "ellipsis")
                                    } else {
                                        Image(systemName: "ellipsis.circle")
                                    }
                                }
                                .accessibilityLabel(Text("More"))
                            }
                            settingsItem
                        }
                }
                .libraryToast(store)
            }
            Tab("Voice", systemImage: LibrarySection.voiceNotes.systemImage, value: PhoneTab.voice) {
                NavigationStack {
                    VoiceNotesScreen()
                        .toolbar { settingsItem }
                }
                .libraryToast(store)
            }
        }
        // The system tab bar, as a tab bar (not a sidebar), on every iPhone. On the Duo's cover the system puts it
        // in a column down the trailing edge, as it does the Dock and Safari's toolbar there; that stays (Ali,
        // 2026-11-26, design/elements/tab-bar.json, iPhone Duo).
        .tabViewStyle(.tabBarOnly)
        .environment(\.horizontalSizeClass, .compact)
        // iOS 26: the glass tab bar shrinks to the chosen tab while a list scrolls down (tab-bar.json, iPhone tab bar).
        .modifier(TabBarMinimizes())
        .libraryChrome(store)
        .modifier(CollabSheetModifier(store: store))
        .onChange(of: tab) { _, new in PhoneTab.remember(new) }
        // A new or empty library opens on Notes, where flow 1 starts, whatever tab was used last.
        .task(id: store.backend == nil) {
            guard tab != .notes, let backend = store.backend else { return }
            let empty = await Task.detached(priority: .userInitiated) {
                ((try? backend.listFolder("", sort: SortSpec())) ?? []).isEmpty
            }.value
            if empty { tab = .notes }
        }
        // M6: `inkstead://tasks` shows the Tasks tab.
        .onChange(of: KnowledgeActions.shared.tasksRevision) { _, _ in tab = .tasks }
        .onChange(of: store.sectionRequest) { _, section in
            guard let section else { return }
            store.sectionRequest = nil
            // Its own tab where the iPhone has one; else on the Notes stack (A5-2: Free up space shows Trash there,
            // which this ignored before).
            let place = PhoneSectionRoute.destination(section)
            tab = place.tab
            if place.tab == .notes { notesNavigator.stack = place.routes }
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
                // On a wide window (iPhone Duo open) a page sheet, as on iPad, not a
                // narrow form sheet; at compact width it is the usual sheet.
                .presentationSizing(.page)
                .pairingRequestPrompt(store, isCovering: true)
        }
    }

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
}

/// The Notes tab's navigation stack, so a breadcrumb can jump back up.
private struct NotesStack<Root: View>: View {
    @Bindable var navigator: LibraryNavigator
    @ViewBuilder let root: () -> Root

    var body: some View {
        NavigationStack(path: $navigator.stack) {
            root()
                .libraryDestinations(navigator)
        }
        .environment(navigator)
    }
}

#Preview {
    PhoneRootView()
        .inkThemed()
}

/// The system's minimize on scroll, where there is one (iOS 26). With Reduce Transparency on (Inkstead's own On,
/// or iOS's while the app's is System) the tab bar is the solid raised surface instead of glass.
private struct TabBarMinimizes: ViewModifier {
    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff

    private var solid: Bool {
        InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
    }

    func body(content: Content) -> some View {
        let minimizing: AnyView = {
            if #available(iOS 26, *) { return AnyView(content.tabBarMinimizeBehavior(.onScrollDown)) }
            return AnyView(content)
        }()
        if solid {
            minimizing
                .toolbarBackground(colors.surfaceRaised, for: .tabBar)
                .toolbarBackgroundVisibility(.visible, for: .tabBar)
        } else {
            minimizing
        }
    }
}
