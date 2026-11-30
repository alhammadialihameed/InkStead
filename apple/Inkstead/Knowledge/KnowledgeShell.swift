// SPDX-License-Identifier: GPL-3.0-or-later

import CoreSpotlight
import SwiftUI
import UIKit
import WidgetKit

// How M6 hooks into the app shell: places in the sidebar and tabs (Today,
// Tasks, todo.txt, calendar.txt, saved task views), the files the library
// opens with M6 screens (.base, todo.txt, calendar.txt), the "New" menu
// items, and one modifier that wires settings, reminders, deep links,
// quick capture and the widget data to the open library.

// MARK: - Places

/// An M6 place in the sidebar: "today", "tasks", "todo", "calendar" or "view:<id>".
enum KnowledgePlace {
    static let today = "today"
    static let tasks = "tasks"
    static let todo = "todo"
    static let calendar = "calendar"

    static func savedView(_ id: String) -> String { "view:" + id }
}

/// The screen for a place.
struct KnowledgePlaceScreen: View {
    let place: String

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    var body: some View {
        Group {
            if let backend = store.backend {
                switch place {
                case KnowledgePlace.today:
                    TodayKnowledgeView()
                case KnowledgePlace.todo:
                    TodoTxtScreen(library: backend, path: KnowledgeSettings.shared.todoPath)
                case KnowledgePlace.calendar:
                    CalendarTxtScreen(library: backend, path: KnowledgeSettings.shared.calendarPath)
                default:
                    let view = place.hasPrefix("view:")
                        ? KnowledgeSettings.shared.savedTaskViews.first { "view:" + $0.id == place } : nil
                    TasksScreen(library: backend, savedView: view) { task in open(task) }
                        .id(place)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(colors.surface)
        // The screens have their own title rows; the bar stays for Back on
        // the phone and for the sidebar button on the iPad (without it a
        // collapsed sidebar can't be opened again from here).
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A note at the task's line, a notebook at the task's page.
    private func open(_ task: TaskEntry) {
        switch task.source {
        case .notebook: store.open(path: task.path, pageID: task.pageID)
        case .todotxt:
            // Show in todo.txt (flow 9): the file's own screen, at the task's line.
            TodoTxtFocus.line = task.line
            store.open(path: task.path)
        default: store.open(path: task.path, line: task.path.lowercased().hasSuffix(".md") ? task.line : nil)
        }
    }
}

/// Flow 9: the saved task views right under Tasks in the iPad sidebar, each
/// with its open tasks ("Errands 2").
struct SavedTaskViewRows: View {
    let selection: SidebarSelection
    let counts: [String: Int]
    let onSelect: (SidebarSelection) -> Void

    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 20

    var body: some View {
        ForEach(KnowledgeSettings.shared.savedTaskViews.filter(\.showInSidebar)) { view in
            let place = KnowledgePlace.savedView(view.id)
            let isSelected = selection == .knowledge(place)
            InkTapArea { onSelect(.knowledge(place)) } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: view.icon).font(.footnote).frame(width: iconWidth)
                    Text(verbatim: view.name).font(.footnote.weight(.medium)).lineLimit(wrappingAtLargeSizes: 1)
                    Spacer(minLength: 0)
                    if let count = counts[view.id] {
                        Text(count, format: .number.locale(AppSettings.shared.locale))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                .padding(.leading, Tokens.Spacing.s3 + Tokens.Spacing.s6)
                .padding(.trailing, Tokens.Spacing.s3)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(isSelected ? colors.surfaceRaised : Color.clear))
                .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            }
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("sidebar.knowledge.\(place)")
        }
    }
}

/// The M6 rows of the iPad sidebar, under Tasks.
struct KnowledgeSidebarBlock: View {
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // One symbol for one meaning: Today is the calendar, as the iPhone's Today tab (#772).
            row(KnowledgePlace.today, title: KL.tr("Today"), icon: "calendar")
            // Saved task views sit under Tasks (SavedTaskViewRows).
            // A file's name on screen; VoiceOver says what it is, then the name (audit: "todo.txt" is not readable).
            row(KnowledgePlace.todo, title: KL.tr("todo.txt"), icon: "text.badge.checkmark", spoken: KL.tr("To-do list file"))
            row(KnowledgePlace.calendar, title: KL.tr("calendar.txt"), icon: "calendar", spoken: KL.tr("Calendar file"))
        }
    }

    /// The icon's slot grows with the text, so a large icon never covers the name.
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    private func row(_ place: String, title: String, icon: String, spoken: String? = nil) -> some View {
        let isSelected = selection == .knowledge(place)
        return InkTapArea { onSelect(.knowledge(place)) } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: icon).frame(width: iconWidth)
                Text(verbatim: title).font(.subheadline.weight(.medium)).lineLimit(wrappingAtLargeSizes: 1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(isSelected ? colors.surfaceRaised : Color.clear))
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .accessibilityLabel(Text(verbatim: spoken ?? title))
        .accessibilityValue(Text(verbatim: spoken == nil ? "" : title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.knowledge.\(place)")
    }
}

// MARK: - Today

/// Today: the daily note, quick capture and today's tasks and agenda.
struct TodayKnowledgeView: View {
    /// Inside the phone's Today screen, which has its own scroll view and date.
    var embedded = false

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var tasks: [TaskEntry] = []
    @State private var agenda: [AgendaEntry] = []
    @State private var showsCamera = false
    /// Flow 9, Today More: Go to a date… opens calendar.txt at the day picked here.
    @State private var pickingDate = false
    @State private var calendarDenied = false

    var body: some View {
        if embedded {
            content.task(id: store.revision) { await load() }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                        .font(.reading(.title, weight: .semibold))
                        .foregroundStyle(colors.onSurface)
                    content
                }
                .frame(maxWidth: 720, alignment: .leading)
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: .infinity)
            }
            .background(colors.surface)
            .navigationTitle(Text(k: "Today"))
            .task(id: store.revision) { await load() }
        }
    }

    private var dailyButton: some View {
        InkButton(variant: .primary) { KnowledgeActions.shared.request = .daily } label: {
            KLabel("Today's note", systemImage: "calendar.day.timeline.leading")
        }
    }

    @ViewBuilder
    private var captureButtons: some View {
        InkButton(variant: .secondary) { KnowledgeActions.shared.request = .capture(kind: "note", via: "app") } label: {
            KLabel("Type", systemImage: "keyboard")
        }
        InkButton(variant: .secondary) { KnowledgeActions.shared.request = .capture(kind: "notebook", via: "app") } label: {
            KLabel("Write", systemImage: "pencil.tip")
        }
        if CameraPicker.isAvailable {
            InkButton(variant: .secondary) { showsCamera = true } label: {
                KLabel("Photo", systemImage: "camera")
            }
            .accessibilityIdentifier("today.capturePhoto")
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                // On a phone the buttons don't fit on one line (M9): Today's note
                // goes above the capture buttons instead of wrapping its words.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Tokens.Spacing.s3) {
                        dailyButton
                        captureButtons
                        Spacer(minLength: 0)
                        moreMenu
                    }
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                        HStack(spacing: Tokens.Spacing.s3) {
                            dailyButton
                            Spacer(minLength: 0)
                            moreMenu
                        }
                        HStack(spacing: Tokens.Spacing.s3) { captureButtons }
                    }
                }
                .sheet(isPresented: $pickingDate) {
                    GoToDateSheet(initial: Date()) { date in
                        pickingDate = false
                        if let date { openCalendar(at: date) }
                    }
                    .inkThemed()
                }
                .inkAlert(
                    Text(tasks: "Calendar access is off"),
                    isPresented: $calendarDenied,
                    message: Text(tasks: "Allow Inkstead to read your calendars in Settings to see their events on Today."),
                    actions: [InkAlertAction(Text(k: "OK"), role: .cancel)]
                )
                .fullScreenCover(isPresented: $showsCamera) {
                    CameraPicker { data, ext in capturePhoto(data, ext: ext) }
                        .ignoresSafeArea()
                }
                if !agenda.isEmpty {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text(k: "Agenda").font(.headline)
                        ForEach(Array(agenda.enumerated()), id: \.offset) { _, item in
                            HStack(alignment: .firstTextBaseline) {
                                Text(verbatim: item.start ?? "").font(.system(.footnote, design: .monospaced))
                                    .foregroundStyle(colors.accent).frame(width: 52, alignment: .leading)
                                Text(verbatim: item.title)
                                if item.source == "system" {
                                    // From the system calendar, not a file in the library.
                                    Image(systemName: "calendar")
                                        .font(.caption)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                        .accessibilityLabel(Text(tasks: "From Calendar"))
                                }
                            }
                        }
                    }
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(k: "Tasks for today").font(.headline)
                    if tasks.isEmpty {
                        Text(k: "Nothing due today.").foregroundStyle(colors.onSurfaceMuted)
                    }
                    ForEach(tasks) { task in
                        TaskRow(task: task, onToggle: { toggle(task) }, onDate: { store.open(path: task.path) })
                    }
                }
        }
    }

    /// Flow 9, Today More (9:today-more): the system calendar's events on Today, the file behind the agenda, a day in
    /// it, and today's note.
    private var moreMenu: some View {
        InkMenuButton {
            InkToggle(isOn: Binding(get: { TodayCalendarSetting.isOn }, set: setSystemCalendar), kind: .menuItem) {
                Text(tasks: "Show events from Calendar")
                if !TodayCalendarSetting.isOn { Text(tasks: "Now: calendar.txt only") }
            }
            InkMenuItemButton { store.open(path: KnowledgeSettings.shared.calendarPath) } label: {
                TLabel("Open calendar.txt", systemImage: "calendar")
            }
            InkMenuItemButton { pickingDate = true } label: { TLabel("Go to a date…", systemImage: "calendar.badge.clock") }
            InkMenuItemButton { KnowledgeActions.shared.request = .daily } label: {
                TLabel("Open today's note", systemImage: "calendar.day.timeline.leading")
            }
        } label: {
            Image(systemName: "ellipsis.circle").frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text(k: "More"))
        .accessibilityIdentifier("today.more")
    }

    private func setSystemCalendar(_ on: Bool) {
        guard on else {
            TodayCalendarSetting.isOn = false
            Task { await load() }
            return
        }
        let calendar = PlannerCalendar.shared
        if calendar.isAuthorized {
            TodayCalendarSetting.isOn = true
            Task { await load() }
        } else if !calendar.wasAsked {
            calendar.requestAccess { granted in
                TodayCalendarSetting.isOn = granted
                if !granted { calendarDenied = true }
                Task { await load() }
            }
        } else {
            calendarDenied = true
        }
    }

    /// calendar.txt at a day: its week.
    private func openCalendar(at date: Date) {
        CalendarTxtFocus.date = date
        store.open(path: KnowledgeSettings.shared.calendarPath)
    }

    private func load() async {
        guard let knowledge = store.backend?.knowledge else { return }
        let today = DayString.today
        let found = await Task.detached { () -> ([TaskEntry], [AgendaEntry]) in
            let tasks = ((try? knowledge.tasks(TaskQuery())) ?? []).filter { task in
                !task.done && (TasksModel.day(task).map { $0 <= today } ?? false)
            }
            return (tasks, (try? knowledge.agenda(from: today, to: today)) ?? [])
        }.value
        tasks = found.0
        guard TodayCalendarSetting.isOn else {
            agenda = found.1
            return
        }
        let events = await withCheckedContinuation { (done: CheckedContinuation<[AgendaEntry], Never>) in
            PlannerCalendar.shared.dayEvents(today) { done.resume(returning: $0) }
        }
        // All-day first, then by start, the library's entries and the calendar's together.
        agenda = (found.1 + events).sorted { ($0.start ?? "") < ($1.start ?? "") }
    }

    /// Quick capture "Photo": a new notebook with the photo on its first page.
    private func capturePhoto(_ data: Data, ext: String) {
        guard let library = store.backend else { return }
        do {
            let entry = try PhotoCapture.notebook(with: data, ext: ext, library: library)
            store.changed()
            store.open(entry, from: KL.tr("Quick note"))
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    private func toggle(_ task: TaskEntry) {
        if let library = store.backend {
            _ = try? NotebookTasks.setDone(task, !task.done, library: library)
        }
        Task { await load() }
    }
}

// MARK: - Files

@MainActor
enum KnowledgeFile {
    /// The library opens these with an M6 screen instead of Quick Look.
    static func handles(_ path: String) -> Bool {
        let name = LibraryPath.lastComponent(path).lowercased()
        if name.hasSuffix(".base") { return true }
        let settings = KnowledgeSettings.shared
        return name == "todo.txt" || name == "done.txt" || name == "calendar.txt"
            || path == settings.todoPath || path == settings.donePath || path == settings.calendarPath
    }
}

/// A .base, todo.txt or calendar.txt opened from the library, full screen.
struct KnowledgeFileScreen: View {
    let path: String
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if let backend = store.backend {
                    let name = LibraryPath.lastComponent(path).lowercased()
                    if name.hasSuffix(".base") {
                        BaseScreen(library: backend, source: path, onClose: onClose) { note in
                            onClose()
                            store.open(path: note)
                        }
                    } else if name == "calendar.txt" || path == KnowledgeSettings.shared.calendarPath {
                        CalendarTxtScreen(library: backend, path: path)
                    } else {
                        TodoTxtScreen(library: backend, path: path)
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    InkBarButton(action: onClose) { Image(systemName: "chevron.backward") }
                        .accessibilityLabel(Text(k: "Back"))
                }
            }
        }
    }
}

// MARK: - Actions from anywhere

/// What the shell should do next: open today's note, capture, or a dialog
/// that needs the library (new note from a template, new database view).
@MainActor
@Observable
final class KnowledgeActions {
    static let shared = KnowledgeActions()

    enum Request: Equatable {
        case daily
        case capture(kind: String, via: String)
        case newFromTemplate(parent: String)
        /// A new note in a folder that has a default template (MD-11 step 7).
        case newFromDefaultTemplate(parent: String, template: String)
        case newBase(parent: String)
        case newChecklist(parent: String)
        case tasks
        /// Flow 13: `inkstead://open?path=…&page=…&line=…`, a copied link to an item (ItemLink).
        /// Only `window`, the one the link came to, opens it; nil: the first window to take it.
        case openItem(ItemLink.Target, window: String?)
    }

    var request: Request?
    /// The newest link to an item (`openItem`), apart from `request` so links never replace anything else.
    private(set) var itemRequest: Request?
    /// Bumped by `inkstead://tasks`; the shells show the Tasks place.
    var tasksRevision = 0

    /// Set while a link to an item waits for a window, so one the app quit with is told at the next launch.
    static let unopenedKey = "link.unopened"
    @ObservationIgnored private let defaults: UserDefaults
    /// The app quit before a window took a link.
    @ObservationIgnored private var leftLink: Bool
    // The tests pass their own.
    @ObservationIgnored var waiting: WaitingRequests?
    @ObservationIgnored var lockedNow: @MainActor () -> Bool = { AppLockController.shared.isLockedNow }
    @ObservationIgnored var capturesWhileLocked: @MainActor () -> Bool = { AppLockController.shared.capturesWhileLocked }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        leftLink = defaults.bool(forKey: Self.unopenedKey)
    }

    @MainActor private var queue: WaitingRequests { waiting ?? .shared }

    /// `inkstead://capture?kind=note&via=widget`, `inkstead://daily`, `inkstead://tasks`,
    /// `inkstead://open?path=…` (flow 13, Copy link).
    /// While the app lock is on, a link waits with the other requests, or is refused when too many wait.
    @MainActor
    func handle(_ url: URL, window: String? = nil) -> Bool {
        guard url.scheme == "inkstead" else { return false }
        if let target = ItemLink.target(of: url) {
            if lockedNow() {
                queue.add(.openItem(target, window: window), from: .link)
            } else {
                postItem(target, window: window)
            }
            return true
        }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        switch url.host() {
        case "capture":
            let kind = value("kind") ?? KnowledgeSettings.shared.captureKind
            post(.capture(kind: kind == "notebook" || kind == "write" ? "notebook" : "note", via: value("via") ?? "link"),
                 from: .link)
        case "daily":
            post(.daily, from: .link)
        case "tasks":
            // Only shows a place: never in the way of a request that waits.
            if request == nil { request = .tasks } else { tasksRevision += 1 }
        default:
            return false
        }
        return true
    }

    /// Posts a capture or today's note. It never replaces a request that no window has taken yet: then it waits its
    /// turn after that one. A link that must wait for the unlock goes straight to the queue, where links are limited.
    @MainActor
    func post(_ new: Request, from origin: WaitingRequests.Origin) {
        let waits: WaitingRequest? = switch new {
        case .daily: .daily
        case .capture(let kind, let via): .capture(kind: kind, via: via)
        default: nil
        }
        let step = KnowledgeLockGate.step(for: new, lockedNow: lockedNow(), capturesWhileLocked: capturesWhileLocked())
        if let waits, request != nil || (origin == .link && step == .waitForUnlock) {
            queue.add(waits, from: origin)
        } else {
            request = new
        }
    }

    /// Posts a link to an item; only the newest one opens.
    func postItem(_ target: ItemLink.Target, window: String?) {
        itemRequest = .openItem(target, window: window)
        defaults.set(true, forKey: Self.unopenedKey)
    }

    /// Takes a link's request off for `window`. Every window sees it: false when another one has already taken it, or
    /// when the link came to another window that is still open.
    func takeItem(_ item: Request, window: String) -> Bool {
        guard itemRequest == item, case .openItem(_, let owner) = item, owner == nil || owner == window else { return false }
        clearItem()
        return true
    }

    private func clearItem() {
        itemRequest = nil
        defaults.removeObject(forKey: Self.unopenedKey)
    }

    /// `window` closed, and `open` are left. Its link goes to whichever of them takes it first. With none left, the
    /// next launch (or next window) says that the link wasn't opened, instead of opening it out of the blue.
    @MainActor
    func windowClosed(_ window: String, open: Set<String>) {
        guard case .openItem(let target, let owner) = itemRequest else { return }
        if open.isEmpty {
            queue.note(.linkNotOpened)
            clearItem()
        } else if owner == window {
            itemRequest = .openItem(target, window: nil)
        }
    }

    /// Once a library has loaded: says that the app quit before it could open a link.
    @MainActor
    func reportLeftLink() {
        guard leftLink else { return }
        leftLink = false
        queue.note(.linkNotOpened)
        if itemRequest == nil { defaults.removeObject(forKey: Self.unopenedKey) }
    }
}

/// The New menu items for M6, in the library's New menu.
struct KnowledgeNewMenuItems: View {
    let parent: String

    var body: some View {
        InkMenuItemButton { KnowledgeActions.shared.request = .newChecklist(parent: parent) } label: {
            KLabel("New checklist", systemImage: "checklist")
        }
        .accessibilityIdentifier("new.checklist")
        InkMenuItemButton { KnowledgeActions.shared.request = .newFromTemplate(parent: parent) } label: {
            KLabel("New note from template", systemImage: "doc.on.doc")
        }
        .accessibilityIdentifier("new.fromTemplate")
        InkMenuItemButton { KnowledgeActions.shared.request = .newBase(parent: parent) } label: {
            KLabel("New database view", systemImage: "tablecells")
        }
        .accessibilityIdentifier("new.base")
    }
}

// MARK: - The modifier

private struct KnowledgeChrome: ViewModifier {
    @Bindable var store: LibraryStore

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.inksteadWindow) private var window
    @State private var actions = KnowledgeActions.shared
    @State private var reminders = ReminderScheduler.shared
    @State private var templateParent: String?
    @State private var templatePreselected: String?
    @State private var baseParent: String?
    @State private var baseName = ""
    @State private var openedDailyOnLaunch = false

    func body(content: Content) -> some View {
        content
            .onOpenURL { url in _ = actions.handle(url, window: window.id) }
            .onAppear {
                let current = store
                ReminderScheduler.shared.libraryProvider = { [weak current] in current?.backend }
                ToastCenter.handler = { [weak current] message in current?.show(message) }
            }
            .task(id: store.isLoaded) {
                guard store.isLoaded, let backend = store.backend else { return }
                KnowledgeSettings.shared.attach(backend)
                await reminders.checkMissed(library: backend)
                await reminders.reschedule(library: backend)
                if !openedDailyOnLaunch, KnowledgeSettings.shared.openDailyOnLaunch, store.presented == nil {
                    openedDailyOnLaunch = true
                    actions.post(.daily, from: .person)
                }
                LoadedWindows.add(store, window: window.id)
                actions.reportLeftLink()
                if let request = actions.request { perform(request) }
                // After a request, so what the link opens stays on top.
                if let item = actions.itemRequest { perform(item) }
                // Requests that waited for an unlock or for the library, also before the system ended the app.
                WaitingRequests.shared.handOn()
            }
            .task(id: store.revision) {
                // Widgets and reminders follow the library, a moment after the last change.
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let backend = store.backend else { return }
                await WidgetSnapshot.write(library: backend)
                await reminders.reschedule(library: backend)
            }
            .onChange(of: store.settingsRevision) { _, _ in KnowledgeSettings.shared.pull() }
            // ORG-20: "Open a note" and "Start a recording" from Siri and Shortcuts.
            .onReceive(NotificationCenter.default.publisher(for: AssistantRequests.posted)) { _ in
                // A window whose library hasn't loaded leaves it to one whose library has.
                guard store.isLoaded || !LoadedWindows.hasLoaded else { return }
                if let request = AssistantRequests.takeForApp() { performAssistant(request) }
            }
            // ORG-08: a note's title tapped in Spotlight.
            .onContinueUserActivity(CSSearchableItemActionType) { activity in
                guard let id = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                      let path = SpotlightKeeper.path(of: id) else { return }
                AssistantRequests.post(.open(path))
            }
            .task(id: store.isLoaded) {
                guard store.isLoaded, let request = AssistantRequests.takeForApp() else { return }
                performAssistant(request)
            }
            .onReceive(NotificationCenter.default.publisher(for: CaptureShared.requestPosted)) { _ in
                if let pending = CaptureShared.takeRequest() {
                    actions.post(.capture(kind: pending.kind, via: pending.via), from: .person)
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    if let pending = CaptureShared.takeRequest() {
                        actions.post(.capture(kind: pending.kind, via: pending.via), from: .person)
                    }
                    Task { await reminders.checkMissed(library: store.backend) }
                }
            }
            .onChange(of: actions.request) { _, request in
                guard let request, store.isLoaded else { return }
                perform(request)
            }
            .onChange(of: actions.itemRequest) { _, item in
                guard let item, store.isLoaded else { return }
                perform(item)
            }
            .onChange(of: reminders.openRequest) { _, request in
                guard let request else { return }
                reminders.openRequest = nil
                // Flow 9, Notify A4: the note opens at the task with the
                // reminder's bar; a notebook at the handwritten task's page.
                ReminderArrival.open(path: request.path, line: request.line, taskID: request.taskID,
                                     fireAt: request.fireAtMs.map { Date(timeIntervalSince1970: Double($0) / 1000) }, store: store)
            }
            .sheet(item: Binding(get: { templateParent.map(ParentItem.init) },
                                 set: { templateParent = $0?.parent; if $0 == nil { templatePreselected = nil } })) { item in
                TemplateGallerySheet(library: store.backend ?? StubLibraryBackend.shared, folder: item.parent,
                                     preselected: templatePreselected,
                                     onBlank: { createBlank(in: item.parent) }) { choice in
                    createFromTemplate(choice, in: item.parent)
                }
                .environment(store)
                .inkThemed()
            }
            // The dialog clears `baseParent` (its isPresented) before Create runs, so Create keeps the folder.
            .inkAlert(
                Text(k: "New database view"),
                isPresented: Binding(get: { baseParent != nil }, set: { if !$0 { baseParent = nil } }),
                message: Text(k: "Shows the notes in this folder as a table. Change the filters and views in the file."),
                actions: [
                    InkAlertAction(Text(k: "Cancel"), role: .cancel) { baseName = "" },
                    InkAlertAction(Text(k: "Create")) { [baseParent] in
                        if let baseParent { createBase(in: baseParent) }
                    },
                ],
                field: AnyView(InkTextField(Text(k: "Name"), text: $baseName))
            )
            // Over the library: while a note is open over it, the reminders wait
            // for it to close instead of being lost.
            .sheet(isPresented: Binding(get: { !reminders.missed.isEmpty && store.presented == nil },
                                        set: { if !$0, store.presented == nil { reminders.missed = [] } })) {
                MissedRemindersSheet(reminders: reminders.missed) { reminder in
                    reminders.missed = []
                    ReminderArrival.open(path: reminder.path, line: reminder.line, taskID: reminder.taskID,
                                         fireAt: reminder.fireAt, store: store)
                } onTasks: {
                    reminders.missed = []
                    actions.tasksRevision += 1
                }
                .environment(store)
                .inkThemed()
            }
    }

    /// ORG-20: an action from Siri or Shortcuts that opened the app. While
    /// the app lock is on it waits for the unlock.
    private func performAssistant(_ request: AssistantRequest) {
        // The next request waiting for the unlock, once this one is handled.
        defer { WaitingRequests.shared.handOn() }
        let lock = AppLockController.shared
        // `isLockedNow`: Siri or Shortcuts may open the app before it is active again, while
        // `isLocked` only turns on when it is. Without a library yet it waits the same way, so a second request
        // can't replace the first.
        if lock.isLockedNow || !store.isLoaded || store.backend == nil {
            switch request {
            case .open(let path): WaitingRequests.shared.add(.openNote(path))
            case .record: WaitingRequests.shared.add(.record)
            }
            return
        }
        switch request {
        case .open(let path):
            // A note that has gone says so.
            store.open(path: path)
        case .record:
            // As the library's Record (flow 1): a hands-free voice note.
            VoiceNotesRequest.recordOnOpen = true
            store.sectionRequest = .voiceNotes
        }
    }

    private func perform(_ request: KnowledgeActions.Request) {
        if case .openItem(let target, let owner) = request {
            guard actions.takeItem(request, window: window.id) else { return }
            // The next request waiting for the unlock, once this one is handled.
            defer { WaitingRequests.shared.handOn() }
            // Flow 13: a copied link. While the app lock is on it waits for the unlock; an item that has gone
            // shows the store's "no longer in the library".
            if KnowledgeLockGate.step(for: request, lockedNow: AppLockController.shared.isLockedNow,
                                      capturesWhileLocked: false) == .waitForUnlock {
                WaitingRequests.shared.add(.openItem(target, window: owner ?? window.id))
                return
            }
            store.open(link: target)
            return
        }
        actions.request = nil
        // The next request waiting for the unlock, once this one is handled.
        defer { WaitingRequests.shared.handOn() }
        guard let knowledge = store.backend?.knowledge else { return }
        do {
            switch request {
            case .daily:
                // inkstead://daily writes today's note: it waits for the unlock, as on Android and
                // HarmonyOS.
                let lock = AppLockController.shared
                if KnowledgeLockGate.step(for: request, lockedNow: lock.isLockedNow,
                                          capturesWhileLocked: lock.capturesWhileLocked) == .waitForUnlock {
                    WaitingRequests.shared.add(.daily)
                    return
                }
                let entry = try knowledge.dailyNote(date: "")
                store.changed()
                store.open(entry, from: KL.tr("Today"))
            case .capture(let kind, let via):
                // M9: while the app lock is on, the capture shows its note
                // alone over the lock screen, or waits for the unlock.
                let lock = AppLockController.shared
                let step = KnowledgeLockGate.step(for: request, lockedNow: lock.isLockedNow,
                                                  capturesWhileLocked: lock.capturesWhileLocked)
                if step == .waitForUnlock {
                    WaitingRequests.shared.add(.capture(kind: kind, via: via))
                    return
                }
                let entry = try knowledge.quickCapture(kind: step == .captureLocked ? "note" : kind, via: via)
                store.changed()
                if step != .captureLocked {
                    store.open(entry, from: KL.tr("Quick note"))
                    // Flow 13: where it was saved, with Move to… to file it right away.
                    QuickCaptureFiling.offer(entry, store: store)
                } else if lock.isLocked {
                    lock.capture = entry
                } else {
                    // Locked but not yet shown (the app is coming back): the lock screen comes up
                    // as it does, and the note opens once unlocked.
                    WaitingRequests.shared.add(.openNote(entry.path))
                }
            case .newFromTemplate(let parent):
                templatePreselected = nil
                templateParent = parent
            case .newFromDefaultTemplate(let parent, let template):
                // Straight from the default template; only a template with
                // questions shows the sheet, to ask them.
                let context = NoteTemplateContext(title: KL.tr("Untitled"), folder: parent, nowMs: Date().epochMs,
                                                  lang: KL.lang, clipboard: "", answers: [:])
                if let result = try? knowledge.expandTemplate(template, context: context), result.prompts.isEmpty,
                   !template.isEmpty {
                    let entry = try knowledge.createNoteFromTemplate(in: parent, title: KL.tr("Untitled"),
                                                                    templatePath: template, context: context)
                    store.changed()
                    store.open(entry)
                } else {
                    templatePreselected = template
                    templateParent = parent
                }
            case .newBase(let parent):
                baseName = KL.tr("Database")
                baseParent = parent
            case .newChecklist(let parent):
                let entry = try knowledge.newChecklist(in: parent, title: KL.tr("Checklist"))
                store.changed()
                store.open(entry)
            case .tasks:
                actions.tasksRevision += 1
            case .openItem:
                break
            }
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    /// Blank in the gallery: a plain new note.
    private func createBlank(in parent: String) {
        guard let entry = store.createNote(in: parent) else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(450))
            store.open(entry)
        }
    }

    private func createFromTemplate(_ choice: TemplateChoice, in parent: String) {
        guard let knowledge = store.backend?.knowledge else { return }
        do {
            let title = choice.context.answers["title"] ?? KL.tr("Untitled")
            let entry = try knowledge.createNoteFromTemplate(in: parent, title: title, templatePath: choice.path, context: choice.context)
            store.changed()
            // The picker sheet slides away first; then the editor can cover the screen.
            Task {
                try? await Task.sleep(for: .milliseconds(450))
                store.open(entry)
            }
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    private func createBase(in parent: String) {
        guard let knowledge = store.backend?.knowledge else { return }
        let name = baseName.trimmingCharacters(in: .whitespaces)
        baseParent = nil
        baseName = ""
        do {
            let entry = try knowledge.newBase(in: parent, name: name.isEmpty ? KL.tr("Database") : name, scope: parent)
            store.changed()
            store.open(entry)
        } catch {
            store.errorMessage = error.userMessage
        }
    }
}

private struct ParentItem: Identifiable {
    let parent: String
    var id: String { parent }
}

extension View {
    /// The M6 wiring around a shell; next to `libraryChrome`.
    func knowledgeChrome(_ store: LibraryStore) -> some View {
        modifier(KnowledgeChrome(store: store))
    }
}

// MARK: - Widget data

/// Writes what the Today widget shows into the shared app group (ORG-14).
@MainActor
enum WidgetSnapshot {
    static func write(library: LibraryBackend) async {
        guard let knowledge = library.knowledge else { return }
        let today = DayString.today
        // M9: nothing of the library on the home screen while the app lock is on.
        if AppLockController.shared.value.on {
            let hidden = CaptureShared.TodaySnapshot(date: today, items: [], openCount: 0, locked: true)
            guard hidden != CaptureShared.readToday() else { return }
            CaptureShared.writeToday(hidden)
            WidgetCenter.shared.reloadTimelines(ofKind: CaptureShared.todayKind)
            return
        }
        let snapshot = await Task.detached { () -> CaptureShared.TodaySnapshot in
            let open = ((try? knowledge.tasks(TaskQuery())) ?? []).filter { !$0.done }
            let due = open.filter { task in (task.due ?? task.scheduled ?? task.start).map { $0 <= today } ?? false }
            let agenda = (try? knowledge.agenda(from: today, to: today)) ?? []
            var items = agenda.prefix(4).map { CaptureShared.TodayItem(text: $0.title, time: $0.start, isEvent: true) }
            items += due.prefix(8).map { task in
                CaptureShared.TodayItem(text: task.text, time: task.reminder.map { String($0.dropFirst(11).prefix(5)) }, isEvent: false)
            }
            return CaptureShared.TodaySnapshot(date: today, items: items, openCount: due.count)
        }.value
        guard snapshot != CaptureShared.readToday() else { return }
        CaptureShared.writeToday(snapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: CaptureShared.todayKind)
    }
}
