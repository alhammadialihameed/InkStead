// SPDX-License-Identifier: GPL-3.0-or-later

import EventKit
import UIKit

/// The system calendar as a read-only layer on planner pages (PAG-22, Q-PAG-13).
/// Events are drawn in the day slots of the template and never stored; "Put on
/// page" makes a text box the user owns.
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

    /// Events for the day slots of a page, laid out as chips inside each slot.
    /// `calendars` empty means all of them. Calls back on the main thread.
    func events(for slots: [InkDaySlot], calendars ids: [String], done: @escaping ([PlannerEventChip]) -> Void) {
        guard isAuthorized, !slots.isEmpty else {
            done([])
            return
        }
        queue.async { [store] in
            let chosen = store.calendars(for: .event).filter { ids.isEmpty || ids.contains($0.calendarIdentifier) }
            guard !chosen.isEmpty else {
                DispatchQueue.main.async { done([]) }
                return
            }
            let calendar = Calendar.current
            let time = DateFormatter()
            time.locale = AppSettings.shared.locale
            time.setLocalizedDateFormatFromTemplate("jmm")
            var chips: [PlannerEventChip] = []
            for slot in slots {
                guard let start = Self.localDay(slot.date, calendar: calendar),
                      let end = calendar.date(byAdding: .day, value: 1, to: start) else { continue }
                let predicate = store.predicateForEvents(withStart: start, end: end, calendars: chosen)
                let events = store.events(matching: predicate).sorted { a, b in
                    if a.isAllDay != b.isAllDay { return a.isAllDay }
                    return a.startDate < b.startDate
                }
                let height: CGFloat = 11
                let top = slot.rect.minY + min(16, slot.rect.height * 0.2)
                let fits = max(0, Int((slot.rect.maxY - top) / (height + 1)))
                for (index, event) in events.prefix(fits).enumerated() {
                    let rect = CGRect(x: slot.rect.minX + 3, y: top + CGFloat(index) * (height + 1),
                                      width: max(10, slot.rect.width - 6), height: height)
                    chips.append(PlannerEventChip(
                        id: "\(event.eventIdentifier ?? UUID().uuidString)-\(slot.date)",
                        title: event.title ?? "",
                        time: event.isAllDay ? "" : time.string(from: event.startDate),
                        rect: rect,
                        color: event.calendar.cgColor ?? UIColor.systemBlue.cgColor
                    ))
                }
            }
            DispatchQueue.main.async { done(chips) }
        }
    }

    /// The start of a `YYYY-MM-DD` day in the device's time zone.
    static func localDay(_ text: String, calendar: Calendar) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}
