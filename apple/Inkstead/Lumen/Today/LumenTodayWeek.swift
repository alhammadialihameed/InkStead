// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum DayWords {
    static func addLabel(path: String) -> String {
        let name = LibraryPath.lastComponent(path)
        return tr("Add to \(name)")
    }

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: "LumenTodayWeek", bundle: settings.stringsBundle, locale: settings.locale)
    }
}

struct LumenTodayWeek: View {
    @Bindable var model: LumenTodayModel
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsCalendar = false
    private var locale: Locale { AppSettings.shared.locale }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            HStack(spacing: 0) {
                ViewThatFits(in: .horizontal) {
                    strip.fixedSize(horizontal: true, vertical: false)
                    ScrollViewReader { reader in
                        ScrollView(.horizontal) {
                            strip.fixedSize(horizontal: true, vertical: false)
                        }
                        .onChange(of: model.day, initial: true) { _, day in
                            reader.scrollTo(day, anchor: .center)
                        }
                    }
                }
                InkIconButton(DayWords.tr("Calendar"), systemImage: "calendar") { showsCalendar = true }
                    .fixedSize()
                    .accessibilityIdentifier("today.calendar")
            }
            if let date = model.snapshot.days.first(where: { $0.date == model.day })?.hijri {
                Text(verbatim: date).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .sheet(isPresented: $showsCalendar) {
            ScrollView {
                InkDatePicker(selection: $model.selected, kind: .graphical) {
                    Text(verbatim: DayWords.tr("Calendar"))
                }
                HStack {
                    InkButton(LumenTodayStrings.tr("Today"), variant: .quiet) {
                        model.selected = .now
                        showsCalendar = false
                    }
                    Spacer()
                    InkButton(LumenTodayStrings.tr("Done")) { showsCalendar = false }
                }
            }
            .padding()
            .presentationDetents([.medium, .large])
            .inkThemed()
        }
    }

    private var strip: some View {
        HStack(spacing: 4) {
            ForEach(LumenTodayModel.week(containing: model.selected), id: \.self) { date in
                let key = DayString.make(date)
                let selected = key == model.day
                let marked = model.snapshot.days.contains { $0.date == key && !$0.items.isEmpty }
                InkTapArea { model.selected = date } label: {
                    VStack(spacing: 2) {
                        Text(verbatim: date.formatted(.dateTime.weekday(.abbreviated).locale(locale)))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(selected ? colors.surface : colors.onSurfaceMuted)
                        Text(verbatim: date.formatted(.dateTime.day().locale(locale)))
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(selected ? colors.surface : (key == DayString.today ? colors.accent : colors.onSurface))
                        Circle().frame(width: 4, height: 4).opacity(marked ? 1 : 0)
                    }
                    .foregroundStyle(selected ? colors.surface : colors.onSurfaceMuted)
                    // Reserve the measured width of the longest localized weekday before laying out its neighbour.
                    .fixedSize()
                    .padding(.horizontal, typeSize.isAccessibilitySize ? 10 : 2)
                    .padding(.vertical, Tokens.Spacing.s2)
                    .frame(minWidth: sizeClass == .regular ? 46 : 44, minHeight: 58)
                    .background { if selected { RoundedRectangle(cornerRadius: 16).fill(colors.onSurface) } }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: LumenTodayView.overline(date)))
                .accessibilityValue(Text(verbatim: marked ? DayWords.tr("Has events") : ""))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("today.day." + key)
                .id(key)
            }
        }
    }
}

struct TodayReadFailure: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading) {
            Text(verbatim: message)
            InkButton(DayWords.tr("Retry"), variant: .quiet) { retry() }
        }
    }
}

struct LumenTodayAgenda: View {
    let model: LumenTodayModel
    let retry: () -> Void
    var actionOnly = false
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var adding = false
    @State private var text = ""

    var body: some View {
        Group {
            if actionOnly { addButton.fixedSize(horizontal: true, vertical: false) }
            else { card }
        }
        .inkAlert(Text(k: "New entry"), isPresented: $adding, message: Text(verbatim: TaskDates.date(model.day)),
                  actions: [
                    InkAlertAction(Text(k: "Cancel"), role: .cancel) { text = "" },
                    InkAlertAction(Text(k: "Add"), isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                        guard let knowledge = store.backend?.knowledge else { return }
                        do {
                            try knowledge.calendarAdd(KnowledgeSettings.shared.calendarPath, date: model.day,
                                                      text: text.trimmingCharacters(in: .whitespacesAndNewlines))
                            text = ""
                            store.changed()
                        } catch { store.errorMessage = error.userMessage }
                    }
                  ], field: AnyView(InkTextField(Text(k: "New entry"), text: $text, prompt: Text(k: "10:00-11:00 Dentist @clinic"))))
    }

    private var addButton: some View {
        InkTapArea { adding = true } label: {
            Label(DayWords.addLabel(path: KnowledgeSettings.shared.calendarPath), systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("today.calendar.add")
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: LumenTodayStrings.tr("Agenda"))
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                if !model.isLoaded {
                    ProgressView(DayWords.tr("Loading agenda"))
                } else if let error = model.snapshot.agendaError {
                    TodayReadFailure(message: error, retry: retry)
                } else {
                    TimelineView(.everyMinute) { context in
                        let now = String(DayString.reminderValue(context.date).suffix(5))
                        let slot = LumenTodayModel.marker(in: model.agenda, time: now)
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                            ForEach(0...model.agenda.count, id: \.self) { index in
                                if model.isToday && slot == index {
                                    HStack {
                                        Text(verbatim: now).font(.footnote.bold().monospacedDigit())
                                        Circle().frame(width: 6, height: 6)
                                        Rectangle().frame(height: 1)
                                    }
                                    .foregroundStyle(colors.accent)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(Text(verbatim: DayWords.tr("Now") + " " + now))
                                }
                                if index < model.agenda.count {
                                    let item = model.agenda[index]
                                    InkTapArea { model.openSource(item, store: store) } label: {
                                        row(item)
                                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                                            .contentShape(Rectangle())
                                    }
                                    .accessibilityIdentifier("today.agenda.source")
                                    Divider()
                                }
                            }
                        }
                    }
                }
                if let planner = model.snapshot.planner {
                    InkTapArea {
                        guard model.access == LumenAccess(store) else { return }
                        store.open(path: planner.path, pageID: planner.page)
                    } label: {
                        Label(DayWords.tr("Weekly planner"), systemImage: "calendar.day.timeline.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("today.agenda.planner")
                }
                addButton
            }
            .lumenCard()
        }
    }

    private func row(_ item: AgendaEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            if let start = item.start {
                VStack(alignment: .leading) {
                    Text(verbatim: start).font(.footnote.bold()).foregroundStyle(colors.onSurface)
                    if let end = item.end { Text(verbatim: end).font(.footnote).foregroundStyle(colors.onSurfaceMuted) }
                }
                .frame(minWidth: 48, alignment: .leading)
                .monospacedDigit()
                .fixedSize(horizontal: true, vertical: false)
            }
            Capsule().fill(item.source == "calendar" ? colors.accent : Tokens.Ink.inkOrange)
                .frame(width: 4, height: 36).accessibilityHidden(true)
            let title = Self.eventTitle(item)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).font(.subheadline.weight(.semibold)).foregroundStyle(colors.onSurface)
                if !item.path.isEmpty {
                    Text(verbatim: LibraryPath.lastComponent(item.path))
                        .font(.caption).foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    static func eventTitle(_ item: AgendaEntry) -> String {
        guard let start = item.start, item.title.hasPrefix(start) else { return item.title }
        var rest = item.title.dropFirst(start.count)
        if let end = item.end {
            for dash in ["-", "–", " — "] where rest.hasPrefix(dash + end) {
                rest = rest.dropFirst(dash.count + end.count)
                break
            }
        }
        let title = rest.trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? item.title : title
    }
}
