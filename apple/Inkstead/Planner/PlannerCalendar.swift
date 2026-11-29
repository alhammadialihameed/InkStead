// SPDX-License-Identifier: GPL-3.0-or-later

import EventKit
import UIKit

/// The system calendar as a read-only layer on planner pages (PAG-22, Q-PAG-13),
/// together with the library's own agenda: dated tasks and calendar notes
/// (`agenda()`). Events are drawn in the day slots of the template and never
/// stored; "Put on page" makes a text box the user owns.
final class PlannerCalendar {
    static let shared = PlannerCalendar()

    private let store = EKEventStore()
    private let queue = DispatchQueue(label: "org.inkstead.calendar", qos: .userInitiated)

    var isAuthorized: Bool {
        EKEventStore.authorizationStatus(for: .event) == .fullAccess
    }

    var wasAsked: Bool {
        EKEventStore.authorizationStatus(for: .event) != .notDetermined
    }

    func requestAccess(_ done: @escaping (Bool) -> Void) {
        store.requestFullAccessToEvents { granted, _ in
            DispatchQueue.main.async { done(granted) }
        }
    }

    struct CalendarChoice: Identifiable, Hashable {
        let id: String
        var title: String
        var color: CGColor

        static func == (a: CalendarChoice, b: CalendarChoice) -> Bool { a.id == b.id && a.title == b.title }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    func calendars() -> [CalendarChoice] {
        guard isAuthorized else { return [] }
        return store.calendars(for: .event)
            .map { CalendarChoice(id: $0.calendarIdentifier, title: $0.title, color: $0.cgColor) }
            .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// The color of agenda items from the library, apart from the calendars' own.
    static let agendaColor = UIColor.systemTeal.cgColor // ink-content: agenda items on the planner page, as a calendar's own color

    /// One event of a day, before it is laid out.
    private struct DayEvent {
        var id: String
        var title: String
        var time: String
        /// Sorts all-day items first, then by start.
        var sortKey: String
        var color: CGColor
    }

    /// Events for the day slots of a page, laid out as chips inside each slot:
    /// the system calendar's when `system` is on and access was given
    /// (`calendars` empty means all of them), and the library's agenda when
    /// `knowledge` is given. Calls back on the main thread.
    func events(
        for slots: [InkDaySlot], calendars ids: [String], system: Bool, knowledge: KnowledgeBackend?,
        done: @escaping ([PlannerEventChip]) -> Void
    ) {
        let useSystem = system && isAuthorized
        guard !slots.isEmpty, useSystem || knowledge != nil else {
            done([])
            return
        }
        queue.async { [store] in
            let chosen = useSystem ? store.calendars(for: .event).filter { ids.isEmpty || ids.contains($0.calendarIdentifier) } : []
            let calendar = Calendar.current
            let time = DateFormatter()
            time.locale = AppSettings.shared.locale
            time.setLocalizedDateFormatFromTemplate("jmm")
            let agenda = Self.agenda(knowledge, dates: slots.map(\.date))
            var chips: [PlannerEventChip] = []
            for slot in slots {
                var events: [DayEvent] = agenda[slot.date] ?? []
                if !chosen.isEmpty, let start = Self.localDay(slot.date, calendar: calendar),
                   let end = calendar.date(byAdding: .day, value: 1, to: start) {
                    let predicate = store.predicateForEvents(withStart: start, end: end, calendars: chosen)
                    events += store.events(matching: predicate).map { event in
                        let hhmm = Self.hhmm(event.startDate, calendar: calendar)
                        return DayEvent(
                            id: "\(event.eventIdentifier ?? UUID().uuidString)-\(slot.date)",
                            title: event.title ?? "",
                            time: event.isAllDay ? "" : time.string(from: event.startDate),
                            sortKey: event.isAllDay ? "" : hhmm,
                            color: event.calendar.cgColor ?? UIColor.systemBlue.cgColor // ink-content: the system's default calendar color
                        )
                    }
                }
                events.sort { $0.sortKey < $1.sortKey }
                let height: CGFloat = 11
                let top = slot.rect.minY + min(16, slot.rect.height * 0.2)
                let fits = max(0, Int((slot.rect.maxY - top) / (height + 1)))
                for (index, event) in events.prefix(fits).enumerated() {
                    let rect = CGRect(x: slot.rect.minX + 3, y: top + CGFloat(index) * (height + 1),
                                      width: max(10, slot.rect.width - 6), height: height)
                    chips.append(PlannerEventChip(id: event.id, title: event.title, time: event.time, rect: rect, color: event.color))
                }
            }
            DispatchQueue.main.async { done(chips) }
        }
    }

    /// One day's events from the system calendar, as agenda rows (flow 9, Today › Show events from Calendar): all-day
    /// ones first, then by start. Empty without access. Calls back on the main thread.
    func dayEvents(_ day: String, done: @escaping ([AgendaEntry]) -> Void) {
        guard isAuthorized else {
            done([])
            return
        }
        queue.async { [store] in
            let calendar = Calendar.current
            guard let start = Self.localDay(day, calendar: calendar),
                  let end = calendar.date(byAdding: .day, value: 1, to: start) else {
                DispatchQueue.main.async { done([]) }
                return
            }
            let predicate = store.predicateForEvents(withStart: start, end: end, calendars: nil)
            let entries = store.events(matching: predicate)
                .sorted { ($0.isAllDay ? 0 : 1, $0.startDate) < ($1.isAllDay ? 0 : 1, $1.startDate) }
                .map { event in
                    AgendaEntry(
                        date: day, start: event.isAllDay ? nil : Self.hhmm(event.startDate, calendar: calendar),
                        end: event.isAllDay ? nil : Self.hhmm(event.endDate, calendar: calendar),
                        title: event.title ?? "", source: "system", path: "", line: 0
                    )
                }
            DispatchQueue.main.async { done(entries) }
        }
    }

    /// The library's agenda for these days, by `YYYY-MM-DD`.
    private static func agenda(_ knowledge: KnowledgeBackend?, dates: [String]) -> [String: [DayEvent]] {
        guard let knowledge, let from = dates.min(), let to = dates.max(),
              let items = try? knowledge.agenda(from: from, to: to) else { return [:] }
        var byDay: [String: [DayEvent]] = [:]
        for item in items {
            // calendar.txt lines carry their time in the title ("10:00 Dentist",
            // "14-16 Study"); showing the start again doubled it.
            let timed = item.title.first?.isNumber == true
            byDay[item.date, default: []].append(DayEvent(
                id: "agenda-\(item.path)-\(item.line)-\(item.date)",
                title: item.title,
                time: timed ? "" : item.start ?? "",
                sortKey: item.start ?? "",
                color: agendaColor
            ))
        }
        return byDay
    }

    private static func hhmm(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// The start of a `YYYY-MM-DD` day in the device's time zone.
    static func localDay(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
