// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Knowledge as one place in the Lumen design (boards iPad-Knowledge, iPhone-Knowledge; gen/read/knowledge.js), behind
// LumenFlags.knowledge. iPad: the large title with Graph, Daily notes and Databases as tabs. iPhone: the board's list,
// the Today's note hero on top. Only what the core already gives: the local graph of a note (the centre is one of the
// notes opened lately, or any note tapped on the graph), the days of a month with a daily note, the daily note of a
// day (made from the Daily template when there is none), and the library’s database views.

extension LumenKnowledge {
    /// The place's id in the sidebar (`SidebarSelection.knowledge`).
    static let place = "lumen.knowledge"
}

/// The tabs of the iPad place (board `ktabs`).
enum LumenKnowledgeTab: String, CaseIterable, Identifiable {
    case graph, daily, bases

    var id: String { rawValue }

    var title: String {
        switch self {
        case .graph: LumenKnowledgeStrings.tr("Graph")
        case .daily: LumenKnowledgeStrings.tr("Daily notes")
        case .bases: LumenKnowledgeStrings.tr("Databases")
        }
    }

    var systemImage: String {
        switch self {
        case .graph: "point.3.connected.trianglepath.dotted"
        case .daily: "calendar"
        case .bases: "tablecells"
        }
    }
}

// MARK: - Month

/// One month of the dot calendar: the blanks before the first day in the week the person's calendar starts, the days,
/// and the short weekday names in that order. Pure, so the unit tests can check it.
struct LumenMonth: Equatable {
    /// "2026-12".
    let key: String
    let leadingBlanks: Int
    let days: Int
    let year: Int
    let month: Int

    init?(key: String, calendar: Calendar) {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, (1...12).contains(parts[1]),
              let first = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1, hour: 12)),
              let range = calendar.range(of: .day, in: .month, for: first) else { return nil }
        self.key = key
        year = parts[0]
        month = parts[1]
        days = range.count
        let weekday = calendar.component(.weekday, from: first)
        leadingBlanks = (weekday - calendar.firstWeekday + 7) % 7
    }

    /// The month of `day` ("2026-12-09").
    static func key(of day: String) -> String { String(day.prefix(7)) }

    /// "2026-12-09" for a day of this month.
    func day(_ number: Int) -> String { String(format: "%@-%02d", key, number) }

    /// The month before or after, as its key.
    func adding(months: Int, calendar: Calendar) -> String {
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)),
              let moved = calendar.date(byAdding: .month, value: months, to: first) else { return key }
        let c = calendar.dateComponents([.year, .month], from: moved)
        return String(format: "%04d-%02d", c.year ?? year, c.month ?? month)
    }

    /// The short weekday names from the week's first day.
    static func weekdays(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[(calendar.firstWeekday - 1 + $0) % 7] }
    }
}

// MARK: - Place

/// The Knowledge place.
struct LumenKnowledgePlaceView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab: LumenKnowledgeTab = .graph
    @State private var data = LumenKnowledgeData()

    var body: some View {
        Group {
            if data.currentAccess != LumenAccess(store) || !AppLockController.shared.allowsSensitiveUI {
                ProgressView()
            } else if sizeClass == .compact {
                LumenKnowledgeHub(data: data)
            } else {
                tablet
            }
        }
        .background(colors.surfaceGrouped)
        .task(id: LumenReadKey(store)) { await data.load(store) }
        // A container, so the tabs, the hero and the calendar keep their own identifiers.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("knowledge.place")
    }

    private var tablet: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            HStack(spacing: Tokens.Spacing.s4) {
                Text(verbatim: LumenKnowledgeStrings.tr("Knowledge"))
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Tokens.Spacing.s2)
                InkSegmentedControl(Text(verbatim: LumenKnowledgeStrings.tr("Knowledge")), selection: $tab,
                                    segments: LumenKnowledgeTab.allCases.map { InkSegment($0, Text(verbatim: $0.title)) })
                    .fixedSize()
                    .accessibilityIdentifier("knowledge.tabs")
            }
            switch tab {
            case .graph: LumenKnowledgeGraphTab(data: data)
            case .daily:
                GeometryReader { area in
                    ScrollView {
                        LumenDotCalendar(data: data, showsHero: true, allowsColumns: area.size.width >= 680)
                    }
                }
            case .bases:
                ScrollView { LumenBaseList().lumenCard().frame(maxWidth: 640, alignment: .leading) }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.top, Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Data

/// What the place shows, read from the core: the notes opened lately (the graph's centres),
/// and the days of the shown month that have a daily note.
@MainActor
@Observable
final class LumenKnowledgeData {
    private(set) var currentAccess: LumenAccess?
    var centres: [LibraryEntry] = []
    var centre: String?
    var selected = DayString.today
    var month: String { LumenMonth.key(of: selected) }

    func load(_ store: LibraryStore) async {
        let access = LumenAccess(store)
        if currentAccess != access {
            currentAccess = access
            centres = []
            centre = nil
        }
        guard !access.locked, let backend = store.backend else { return }
        let previous = centre
        do {
            let (items, exists) = try await Task.detached {
                let items = try backend.recent(limit: 60).filter { $0.kind == .note && !$0.encrypted && !$0.locked && !$0.titleHidden }
                let old = previous.flatMap { try? backend.item($0) }
                return (Array(items.prefix(8)), old.map { !$0.encrypted && !$0.locked && !$0.titleHidden } ?? false)
            }.value
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            centres = items
            if !exists && centre == previous { centre = centres.first?.path }
        } catch {
            if !Task.isCancelled, access == LumenAccess(store) { store.show(error.userMessage) }
        }
    }
}

// MARK: - Graph tab

/// The local graph around a centre (board `kg-canvas`, `k-focusbtn`, "Centre of the graph"): the centre is chosen from
/// the notes opened lately, or by tapping a note on the graph.
struct LumenKnowledgeGraphTab: View {
    @Bindable var data: LumenKnowledgeData

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let centre = data.centre {
            GeometryReader { area in
                let beside = area.size.width >= 740 && !typeSize.isAccessibilitySize
                HStack(alignment: .top, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !beside { centrePicker(centre, showsOpen: true) }
                        NoteGraphPanel(path: centre, onOpen: { node in
                            if node.kind == .missing { return }
                            if node.depth == 0 || node.kind != .note {
                                store.openKnowledgeItem(path: node.path)
                            } else {
                                data.centre = node.path
                            }
                        }, focusControl: beside ? AnyView(centrePicker(centre, showsOpen: false)) : nil)
                        .id(centre)
                    }
                    if beside {
                        LumenMentionColumn(path: centre).frame(width: 270)
                    }
                }
            }
        } else {
            InkEmptyState(systemImage: "point.3.connected.trianglepath.dotted",
                          title: Text(verbatim: LumenKnowledgeStrings.tr("No notes opened yet")),
                          message: Text(verbatim: LumenKnowledgeStrings.tr("Open a note and its links show here.")))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// The centre's name with the notes opened lately to choose from, and Open.
    private func centrePicker(_ centre: String, showsOpen: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkMenuButton {
                ForEach(data.centres) { entry in
                    InkMenuItemButton { data.centre = entry.path } label: {
                        Label(entry.shownName, systemImage: entry.path == centre ? "checkmark" : "doc.text")
                    }
                }
            } label: {
                LumenToolPill {
                    HStack(spacing: Tokens.Spacing.s1) {
                        Image(systemName: "scope").accessibilityHidden(true)
                        Text(verbatim: LibraryPath.stem(centre)).lineLimit(1)
                        Image(systemName: "chevron.down").font(.caption2.weight(.bold)).accessibilityHidden(true)
                    }
                }
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .accessibilityLabel(Text(verbatim: LumenKnowledgeStrings.tr("Centre of the graph")))
            .accessibilityValue(Text(verbatim: LibraryPath.stem(centre)))
            .accessibilityIdentifier("knowledge.centre")
            if showsOpen {
                Spacer(minLength: Tokens.Spacing.s2)
                InkButton(variant: .quiet) { store.openKnowledgeItem(path: centre) } label: {
                    Label(LumenKnowledgeStrings.tr("Open"), systemImage: "doc.text")
                }
                .accessibilityIdentifier("knowledge.centre.open")
            }
        }
    }
}

// MARK: - Today's note

/// The Today's note hero (board `kh-hero`): the one card with the glow on this place. Open today's note, or make it
/// from the Daily template.
struct LumenTodayNoteHero: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        // The kit's glow card (LumenGlowCard) with the same glow, fill, corners and shadow, but its button stays a
        // control of its own: the kit's card reads everything in it as one element, which VoiceOver cannot press.
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.xl, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: LumenKnowledgeStrings.tr("Today’s note"))
                .textCase(.uppercase)
                .font(.caption.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(colors.accent)
            Text(verbatim: Self.longDate(DayString.today))
                .font(.title2.weight(.bold))
                .foregroundStyle(GlowTokens.title(colors))
                .accessibilityAddTraits(.isHeader)
            let date = DayString.today
            LumenLibraryRead(load: { try LumenDay.read($0, date: date) }) { day in
                LumenDaySummary(day: day, showsAgenda: false)
                LumenDailyAction(date: date, note: day.note, primary: true, identifier: "knowledge.today")
            }
            .id(date)
        }
        .padding(Tokens.Spacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { LumenGlow(isLive: false) }
        .background(GlowTokens.card(colors))
        .clipShape(shape)
        .lumenCardShadow(in: shape)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("knowledge.hero")
    }

    /// "Tuesday 9 December" in the in-app language.
    static func longDate(_ day: String) -> String {
        guard let date = DayString.date(day) else { return day }
        return date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppSettings.shared.locale))
    }
}

// MARK: - Calendar

/// The month and its selected day (board `kd-cal`). Selecting a day never creates a note.
struct LumenDotCalendar: View {
    @Bindable var data: LumenKnowledgeData

    @Environment(\.inkColors) private var colors

    var showsHero = false
    var allowsColumns = false
    @Environment(\.dynamicTypeSize) private var typeSize
    private var selected: String { data.selected }

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.locale = AppSettings.shared.locale
        return calendar
    }

    var body: some View {
        let sideBySide = allowsColumns && !typeSize.isAccessibilitySize
        let layout = sideBySide
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Spacing.s6))
            : AnyLayout(VStackLayout(spacing: Tokens.Spacing.s4))
        layout {
            VStack(spacing: Tokens.Spacing.s4) {
                if showsHero { LumenTodayNoteHero() }
                monthCard
            }
            .frame(maxWidth: sideBySide ? 420 : .infinity)
            preview
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("knowledge.calendar")
    }

    private var preview: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            HStack {
                InkIconButton(KL.tr("Previous day"), systemImage: "chevron.backward") { step(-1) }
                Text(verbatim: TodayNoteBarText.longDay(selected))
                    .font(.headline).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .accessibilityAddTraits(.isHeader)
                InkIconButton(KL.tr("Next day"), systemImage: "chevron.forward") { step(1) }
            }
            let date = selected
            LumenLibraryRead(load: { try LumenDay.read($0, date: date) }) { day in
                LumenDaySummary(day: day)
                LumenDailyAction(date: date, note: day.note, primary: false, identifier: "knowledge.openDay")
            }
            .id(date)
        }
        .lumenCard(radius: 22)
    }

    private func step(_ delta: Int) {
        data.selected = DayString.adding(days: delta, to: selected)
    }

    private var monthCard: some View {
        let calendar = calendar
        return VStack(spacing: Tokens.Spacing.s3) {
            if let month = LumenMonth(key: data.month, calendar: calendar) {
                header(month, calendar: calendar)
                let key = data.month
                LumenLibraryRead(load: { backend -> Set<String> in
                    guard let knowledge = backend.knowledge else { throw LumenReadError.unavailable }
                    return Set(try knowledge.dailyNoteDates(month: key))
                }) { dates in
                    grid(month, dates: dates)
                }
                .id(key)
            }
        }
        .padding(Tokens.Spacing.s4)
        .lumenCard(radius: 22, padding: 0)
    }

    private func grid(_ month: LumenMonth, dates: Set<String>) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(LumenMonth.weekdays(calendar: calendar).enumerated()), id: \.offset) { _, name in
                Text(verbatim: name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
            ForEach(0..<month.leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 44) }
            ForEach(1...month.days, id: \.self) { number in dayCell(month.day(number), number: number, dates: dates) }
        }
    }

    private func header(_ month: LumenMonth, calendar: Calendar) -> some View {
        HStack {
            stepButton(-1, symbol: "chevron.backward", label: LumenKnowledgeStrings.tr("Previous month"), calendar: calendar, month: month)
            Spacer()
            Text(verbatim: Self.monthTitle(month, calendar: calendar))
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            stepButton(1, symbol: "chevron.forward", label: LumenKnowledgeStrings.tr("Next month"), calendar: calendar, month: month)
        }
    }

    private func stepButton(_ step: Int, symbol: String, label: String, calendar: Calendar, month: LumenMonth) -> some View {
        InkTapArea {
            data.selected = month.adding(months: step, calendar: calendar) + "-01"
        } label: {
            Image(systemName: symbol)
                .flipsForRightToLeftLayoutDirection(true)
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: label))
    }

    private func dayCell(_ day: String, number: Int, dates: Set<String>) -> some View {
        let has = dates.contains(day)
        let isSelected = day == selected
        return InkTapArea { data.selected = day } label: {
            VStack(spacing: 3) {
                Text(verbatim: L10n.number(number))
                    .font(.subheadline.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                Circle()
                    .fill(has ? colors.accent : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .inkSelected(isSelected, in: RoundedRectangle(cornerRadius: 12, style: .continuous), unselectedFill: Color.clear)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: TodayNoteBarText.longDay(day)))
        .accessibilityValue(Text(verbatim: has ? LumenKnowledgeStrings.tr("Has a daily note") : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(has ? "knowledge.day.note" : "knowledge.day")
    }

    /// "December 2026" in the in-app language.
    static func monthTitle(_ month: LumenMonth, calendar: Calendar) -> String {
        guard let date = calendar.date(from: DateComponents(year: month.year, month: month.month, day: 1, hour: 12)) else { return month.key }
        return date.formatted(.dateTime.month(.wide).year().locale(AppSettings.shared.locale))
    }
}

/// The spoken day of a calendar cell ("Tuesday 9 December").
enum TodayNoteBarText {
    static func longDay(_ day: String) -> String { LumenTodayNoteHero.longDate(day) }
}

// MARK: - iPhone

/// The iPhone's Knowledge list (board `hub`): the Today's note hero, then Explore (Graph, mentions, Daily notes and Tags) and the
/// database views.
struct LumenKnowledgeHub: View {
    @Environment(LibraryStore.self) private var store
    let data: LumenKnowledgeData

    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            Section {
                LumenTodayNoteHero()
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }
            Section {
                NavigationLink {
                    LumenKnowledgeGraphTab(data: data)
                        .padding(Tokens.Spacing.s4)
                        .background(colors.surfaceGrouped)
                        .navigationTitle(Text(verbatim: LumenKnowledgeTab.graph.title))
                } label: {
                    hubRow(.graph, line: data.centre.map { LumenKnowledgeStrings.tr("Around \(LibraryPath.stem($0))") })
                }
                .accessibilityIdentifier("knowledge.go.graph")
                NavigationLink {
                    Group {
                        if let path = data.centre {
                            LumenMentionColumn(path: path, showsFocusCard: false).padding(.horizontal, 16)
                        } else {
                            LumenKnowledgeGraphTab(data: data)
                        }
                    }
                    .background(colors.surfaceGrouped)
                    .navigationTitle(Text(verbatim: LumenKnowledgeStrings.tr("Mentions")))
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    HStack(spacing: 12) {
                        LumenSettingsTile("link", hue: .purple)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: LumenKnowledgeStrings.tr("Linked and unlinked mentions"))
                            if let path = data.centre {
                                LumenLibraryRead(load: { try LumenMentions.read($0, path: path) }, showsLoading: false) { result in
                                    Text(verbatim: LumenKnowledgeStrings.tr("\(L10n.number(result.linked.count)) linked · \(L10n.number(result.unlinked.count)) unlinked"))
                                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                }
                                .id(path)
                            }
                        }
                    }
                }
                .accessibilityIdentifier("knowledge.go.mentions")
                NavigationLink {
                    ScrollView { LumenDotCalendar(data: data).padding(Tokens.Spacing.s4) }
                        .background(colors.surfaceGrouped)
                        .navigationTitle(Text(verbatim: LumenKnowledgeTab.daily.title))
                } label: {
                    hubRow(.daily, line: LumenKnowledgeStrings.tr("Calendar of every day"))
                }
                .accessibilityIdentifier("knowledge.go.daily")
                NavigationLink {
                    TagsScreen()
                } label: {
                    HStack(spacing: 12) {
                        LumenSettingsTile("tag", hue: .orange)
                        Text("Tags")
                        Spacer()
                        Text(verbatim: L10n.number(store.tags.count)).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .accessibilityIdentifier("knowledge.go.tags")
            } header: {
                Text(verbatim: LumenKnowledgeStrings.tr("Explore"))
            }
            Section {
                LumenBaseList()
            } header: {
                Text(verbatim: LumenKnowledgeTab.bases.title)
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle(Text(verbatim: LumenKnowledgeStrings.tr("Knowledge")))
        .navigationBarTitleDisplayMode(.large)
    }

    private func hubRow(_ tab: LumenKnowledgeTab, line: String?) -> some View {
        HStack(spacing: Tokens.Spacing.s3) {
            LumenSettingsTile(tab.systemImage, hue: tab == .graph ? .blue : .green)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: tab.title).font(.body).foregroundStyle(colors.onSurface)
                if let line {
                    Text(verbatim: line).font(.footnote).foregroundStyle(colors.onSurfaceMuted).lineLimit(1)
                }
            }
        }
    }
}
