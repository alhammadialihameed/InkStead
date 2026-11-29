// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The library's "New" entries of M4 (whiteboard PAG-13, planner PAG-22), the
// planner builder and the planner's calendar menu.

/// Shared between the New menu and the sheet modifier: menus can't hold sheets.
@Observable
final class CanvasLibraryActions {
    static let shared = CanvasLibraryActions()
    var plannerParent: String?
    var plannerOrigin: String?
}

/// "Whiteboard" and "Planner" in the library's New menu.
struct NewCanvasItems: View {
    /// Which items: New shows Whiteboard among the first kinds and Planner under More (flow 1, decision 3).
    enum Show { case whiteboard, planner, both }

    let parent: String
    let origin: String
    var show: Show = .both

    @Environment(LibraryStore.self) private var store

    private var backend: CanvasLibraryBackend? { store.backend as? CanvasLibraryBackend }

    var body: some View {
        if let backend, show != .planner {
            InkMenuItemButton {
                do {
                    let entry = try backend.createWhiteboard(in: parent, title: CanvasL10n.tr("Whiteboard"))
                    store.changed()
                    store.open(entry, from: origin)
                } catch {
                    store.errorMessage = error.userMessage
                }
            } label: {
                Label { Text(canvas: "Whiteboard") } icon: { Image(systemName: "square.dashed") }
            }
            .accessibilityIdentifier("new.whiteboard")
        }
        if backend != nil, show != .whiteboard {
            InkMenuItemButton {
                CanvasLibraryActions.shared.plannerParent = parent
                CanvasLibraryActions.shared.plannerOrigin = origin
            } label: {
                Label { Text(canvas: "Planner") } icon: { Image(systemName: "calendar") }
            }
            .accessibilityIdentifier("new.planner")
        }
    }
}

/// The planner builder sheet. Every folder screen in the navigation stack
/// carries it; only the one whose New menu was used presents it.
struct CanvasLibrarySheets: ViewModifier {
    let path: String

    @Environment(LibraryStore.self) private var store
    @Bindable private var actions = CanvasLibraryActions.shared

    func body(content: Content) -> some View {
        content.sheet(isPresented: Binding(
            get: { actions.plannerParent == path },
            set: { if !$0 { actions.plannerParent = nil } }
        )) {
            PlannerBuilderSheet(parent: actions.plannerParent ?? "", origin: actions.plannerOrigin ?? "")
                .environment(store)
                .inkThemed()
        }
    }
}

/// The planner builder (PAG-22, LRN-15): range, page kinds, week start,
/// language, Hijri dates, style and paper.
struct PlannerBuilderSheet: View {
    let parent: String
    let origin: String

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var title = CanvasL10n.tr("Planner")
    @State private var startYear = Calendar.current.component(.year, from: Date())
    @State private var startMonth = Calendar.current.component(.month, from: Date())
    @State private var months = 12
    @State private var year = true
    @State private var month = true
    @State private var week = true
    @State private var day = false
    @State private var weekStart = PlannerBuilderSheet.defaultWeekStart
    @State private var language = AppSettings.shared.languageCode
    @State private var hijri = AppSettings.shared.languageCode == "ar"
    @State private var style = "calm"
    @State private var paper = "a4"
    @State private var weekLayout = "columns"
    @State private var working = false

    static var defaultWeekStart: String {
        switch Calendar.current.firstWeekday {
        case 1: "sunday"
        case 7: "saturday"
        default: "monday"
        }
    }

    private var spec: InkPlannerSpec {
        let end = Calendar.current.date(byAdding: .month, value: months - 1,
                                        to: Calendar.current.date(from: DateComponents(year: startYear, month: startMonth, day: 1)) ?? Date()) ?? Date()
        let endYear = Calendar.current.component(.year, from: end)
        let endMonth = Calendar.current.component(.month, from: end)
        var pages: [String] = []
        if year { pages.append("year") }
        if month { pages.append("month") }
        if week { pages.append("week") }
        if day { pages.append("day") }
        return InkPlannerSpec(
            title: title, from: String(format: "%04d-%02d", startYear, startMonth), to: String(format: "%04d-%02d", endYear, endMonth),
            pages: pages, weekStart: weekStart, locale: language, hijri: hijri, style: style, paper: paper, weekLayout: weekLayout
        )
    }

    private var pageEstimate: Int {
        var count = 0
        if year { count += Int((Double(months) / 12).rounded(.up)) }
        if month { count += months }
        if week { count += Int((Double(months) * 4.35).rounded(.up)) }
        if day { count += Int((Double(months) * 30.4).rounded()) }
        return count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkTextField(Text(verbatim: CanvasL10n.tr("Name")), text: $title)
                    InkPicker(selection: $startMonth) {
                        ForEach(1...12, id: \.self) { m in
                            Text(verbatim: monthName(m)).tag(m)
                        }
                    } label: {
                        Text(canvas: "Starts in")
                    }
                    InkStepper(Text(canvas: "Year"), value: $startYear, in: 2000...2100, valueText: Text(verbatim: String(startYear)))
                    InkPicker(selection: $months) {
                        Text(canvas: "3 months").tag(3)
                        Text(canvas: "6 months").tag(6)
                        Text(canvas: "12 months").tag(12)
                        Text(canvas: "18 months").tag(18)
                    } label: {
                        Text(canvas: "Length")
                    }
                }
                Section {
                    InkToggle(isOn: $year) { Text(canvas: "Year overview") }
                    InkToggle(isOn: $month) { Text(canvas: "Months") }
                    InkToggle(isOn: $week) { Text(canvas: "Weeks") }
                    InkToggle(isOn: $day) { Text(canvas: "Days") }
                } header: {
                    Text(canvas: "Pages")
                } footer: {
                    Text(verbatim: CanvasL10n.format("About %lld pages, linked to each other.", pageEstimate))
                }
                Section {
                    InkPicker(selection: $weekStart) {
                        Text(canvas: "Monday").tag("monday")
                        Text(canvas: "Sunday").tag("sunday")
                        Text(canvas: "Saturday").tag("saturday")
                    } label: {
                        Text(canvas: "Weeks start on")
                    }
                    InkPicker(selection: $weekLayout) {
                        Text(canvas: "Columns").tag("columns")
                        Text(canvas: "Rows").tag("rows")
                    } label: {
                        Text(canvas: "Week layout")
                    }
                    InkPicker(selection: $language) {
                        Text(verbatim: "English").tag("en")
                        Text(verbatim: "Nederlands").tag("nl")
                        Text(verbatim: "العربية").tag("ar")
                    } label: {
                        Text(canvas: "Language")
                    }
                    InkToggle(isOn: $hijri) { Text(canvas: "Hijri dates") }
                    InkPicker(selection: $style) {
                        Text(canvas: "Light").tag("light")
                        Text(canvas: "Calm").tag("calm")
                        Text(canvas: "Colorful").tag("colorful")
                    } label: {
                        Text(canvas: "Style")
                    }
                    InkPicker(selection: $paper) {
                        Text(verbatim: "A4").tag("a4")
                        Text(verbatim: "A5").tag("a5")
                        Text(verbatim: "Letter").tag("letter")
                    } label: {
                        Text(canvas: "Paper")
                    }
                } header: {
                    Text(canvas: "Look")
                }
            }
            .disabled(working)
            .navigationTitle(CanvasL10n.tr("New planner"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(CanvasL10n.tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if working {
                        ProgressView()
                    } else {
                        InkBarButton(CanvasL10n.tr("Create")) { create() }
                            .disabled(!(year || month || week || day) || title.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("planner.create")
                    }
                }
            }
        }
    }

    private func monthName(_ m: Int) -> String {
        let formatter = DateFormatter()
        formatter.locale = AppSettings.shared.locale
        return formatter.standaloneMonthSymbols[max(0, min(11, m - 1))]
    }

    private func create() {
        guard let backend = store.backend as? CanvasLibraryBackend else { return }
        working = true
        let spec = spec
        let parent = parent
        // A year of day pages takes a few seconds: off the main thread.
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try backend.createPlanner(in: parent, spec: spec) }
            DispatchQueue.main.async {
                working = false
                switch result {
                case .success(let entry):
                    dismiss()
                    store.changed()
                    store.open(entry, from: origin)
                case .failure(let error):
                    store.errorMessage = error.userMessage
                }
            }
        }
    }
}

/// "Show appointments" and the calendars to show on a planner (device only).
struct PlannerCalendarMenu: View {
    @Bindable var model: NotebookEditorModel
    @State private var refresh = 0

    var body: some View {
        let settings = CanvasSettings.shared
        let shows = settings.showsAppointments(model.notebookID)
        InkMenuButton {
            InkToggle(isOn: Binding(get: { shows }, set: { on in setShows(on) }), kind: .menuItem) {
                Text(canvas: "Show appointments")
            }
            if shows, PlannerCalendar.shared.wasAsked, !PlannerCalendar.shared.isAuthorized {
                // Flow 2 `e2-planner-nocal`: no calendars to list, and the way to turn access on.
                Section {
                    InkMenuItemButton(Text(statesLib: "Open Settings"), systemImage: "gear") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                    .accessibilityIdentifier("planner.calendar.openSettings")
                } header: {
                    Text(statesLib: "Calendar access is off. Turn on Calendars for Inkstead in Settings to see your events here.")
                }
            } else if shows {
                let chosen = Set(settings.plannerCalendars(model.notebookID))
                ForEach(PlannerCalendar.shared.calendars()) { calendar in
                    InkToggle(isOn: Binding(
                        get: { chosen.isEmpty || chosen.contains(calendar.id) },
                        set: { on in toggle(calendar.id, on: on) }
                    ), kind: .menuItem) {
                        Text(verbatim: calendar.title)
                    }
                }
            }
        } label: {
            Label { Text(canvas: "Calendar") } icon: { Image(systemName: "calendar.badge.clock") }
        }
        .id(refresh)
    }

    private func setShows(_ on: Bool) {
        let apply = {
            CanvasSettings.shared.setShowsAppointments(on, for: model.notebookID)
            refresh += 1
            if let page = model.currentPage { model.refreshEvents(for: page) }
        }
        if on, !PlannerCalendar.shared.isAuthorized {
            PlannerCalendar.shared.requestAccess { granted in
                // Without access it stays on, so the menu says how to turn access on (`e2-planner-nocal`); the
                // planner goes on without events.
                apply()
                if !granted {
                    model.toast = EditorToast(message: CanvasL10n.tr("Inkstead can't read your calendar. You can allow it in Settings."))
                }
            }
        } else {
            apply()
        }
    }

    private func toggle(_ id: String, on: Bool) {
        let settings = CanvasSettings.shared
        var chosen = settings.plannerCalendars(model.notebookID)
        if chosen.isEmpty { chosen = PlannerCalendar.shared.calendars().map(\.id) }
        if on { chosen.append(id) } else { chosen.removeAll { $0 == id } }
        settings.setPlannerCalendars(Array(Set(chosen)), for: model.notebookID)
        refresh += 1
        if let page = model.currentPage { model.refreshEvents(for: page) }
    }
}
