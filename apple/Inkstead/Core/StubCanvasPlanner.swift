// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// Planners in the stub (PAG-22): the pages with their planner dates, and a
// simple computed template with links between year, month, week and day. The
// real layout and the Hijri dates come from the core; this only lets the
// builder, the links and "Today" be tried without it.

enum PlannerDates {
    static let gregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    static let iso: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    /// `2027-03-15` for a date (UTC calendar day).
    static func day(_ date: Date) -> String {
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func month(_ date: Date) -> String {
        let c = gregorian.dateComponents([.year, .month], from: date)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }

    /// `2027-W11`, the ISO week.
    static func week(_ date: Date) -> String {
        let c = iso.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return String(format: "%04d-W%02d", c.yearForWeekOfYear ?? 0, c.weekOfYear ?? 0)
    }

    static func year(_ date: Date) -> String {
        String(format: "%04d", gregorian.component(.year, from: date))
    }

    /// The user's calendar day as a UTC midnight, so the strings match today here.
    static func today(_ now: Date = Date()) -> Date {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: now)
        return gregorian.date(from: c) ?? now
    }

    /// Parses `2027-03-15`, `2027-03` (first day) or `2027` (first of January) at UTC midnight.
    static func parse(_ text: String) -> Date? {
        let parts = text.split(separator: "-").compactMap { Int($0) }
        guard let year = parts.first else { return nil }
        let month = parts.count > 1 ? parts[1] : 1
        let day = parts.count > 2 ? parts[2] : 1
        return gregorian.date(from: DateComponents(year: year, month: month, day: day))
    }

    /// Calendar weekday number (Sunday 1) of a week start setting.
    static func weekday(_ name: String) -> Int {
        switch name {
        case "sunday": 1
        case "saturday": 7
        default: 2
        }
    }
}

enum StubPlanner {
    private static var specs: [String: InkPlannerSpec] = [:]

    /// Replaces the notebook's pages with the planner's pages.
    static func fill(_ notebook: StubNotebookBackend, spec: InkPlannerSpec) {
        specs[notebook.id] = spec
        guard let start = PlannerDates.parse(spec.from), let endMonth = PlannerDates.parse(spec.to),
              let end = PlannerDates.gregorian.date(byAdding: DateComponents(month: 1, day: -1), to: endMonth) else { return }
        var pages: [StubPageStore] = []
        func add(_ date: String) {
            let page = StubPageStore(template: "blank")
            page.plannerDate = date
            page.seeded = true
            pages.append(page)
        }
        if spec.pages.contains("year") { add(PlannerDates.year(start)) }
        let firstWeekday = PlannerDates.weekday(spec.weekStart)
        var day = start
        var lastMonth = ""
        while day <= end {
            let month = PlannerDates.month(day)
            if month != lastMonth {
                if spec.pages.contains("month") { add(month) }
                lastMonth = month
            }
            let startsWeek = PlannerDates.gregorian.component(.weekday, from: day) == firstWeekday || day == start
            if spec.pages.contains("week"), startsWeek {
                let week = PlannerDates.week(day)
                if !pages.contains(where: { $0.plannerDate == week }) { add(week) }
            }
            if spec.pages.contains("day") { add(PlannerDates.day(day)) }
            guard let next = PlannerDates.gregorian.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        if !pages.isEmpty { notebook.order = pages }
    }

    private static func formatter(_ locale: String, _ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = PlannerDates.gregorian
        formatter.timeZone = PlannerDates.gregorian.timeZone
        formatter.locale = Locale(identifier: locale)
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }

    private static func hijri(_ date: Date, locale: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .islamicUmmAlQura)
        formatter.timeZone = PlannerDates.gregorian.timeZone
        formatter.locale = Locale(identifier: locale)
        formatter.setLocalizedDateFormatFromTemplate("d MMM")
        return formatter.string(from: date)
    }

    /// A simple computed template for a planner page.
    static func art(for date: String, pages: [(String, String?)], notebookID: String) -> InkTemplateArt {
        let spec = specs[notebookID] ?? InkPlannerSpec(
            title: "", from: "", to: "", pages: [], weekStart: "monday", locale: "en", hijri: false,
            style: "light", paper: "a4", weekLayout: "columns"
        )
        let rtl = spec.locale == "ar"
        let page = Units.a4
        let margin: CGFloat = 40
        let line = "#C9D2D3FF"
        var paths: [InkArtPath] = []
        var texts: [InkArtText] = []
        var hotspots: [InkHotspot] = []
        var slots: [InkDaySlot] = []

        func pageID(_ date: String) -> String? { pages.first { $0.1 == date }?.0 }
        func box(_ r: CGRect, fill: Bool = false, color: String = line) {
            paths.append(InkArtPath(outline: r.polygon + [Float(r.minX), Float(r.minY)], color: color, fill: fill))
        }
        func label(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: Float, weight: Int = 400, align: String = "start") {
            texts.append(InkArtText(x: Float(x), y: Float(y), size: size, text: s, weight: weight, align: align, rtl: rtl))
        }
        func link(_ r: CGRect, _ target: String) {
            if let id = pageID(target) { hotspots.append(InkHotspot(rect: r, pageID: id)) }
        }
        let leading = rtl ? "end" : "start"
        let titleX = rtl ? page.width - margin : margin
        let contentW = page.width - 2 * margin - 24

        // Edge tabs, one per month, on the outer edge.
        let year = String(date.prefix(4))
        let tabX = rtl ? 0 : page.width - 24
        for month in 1...12 {
            let tab = CGRect(x: tabX, y: 120 + CGFloat(month - 1) * 52, width: 24, height: 48)
            box(tab, fill: true, color: month % 2 == 0 ? "#E6ECECFF" : "#D9E3E4FF")
            label(String(month), tab.midX, tab.midY + 4, 10, align: "center")
            link(tab, String(format: "%@-%02d", year, month))
        }

        if date.count == 4 {
            label(date, titleX, margin + 24, 28, weight: 600, align: leading)
            let names = formatter(spec.locale, "MMMM")
            let cellW = contentW / 3
            let cellH: CGFloat = 150
            for month in 0..<12 {
                let col = CGFloat(month % 3), row = CGFloat(month / 3)
                let x = rtl ? margin + contentW - (col + 1) * cellW : margin + col * cellW
                let cell = CGRect(x: x + 4, y: 100 + row * (cellH + 8), width: cellW - 8, height: cellH)
                box(cell)
                let target = String(format: "%@-%02d", date, month + 1)
                if let first = PlannerDates.parse(target) {
                    label(names.string(from: first), rtl ? cell.maxX - 8 : cell.minX + 8, cell.minY + 22, 14, weight: 600, align: leading)
                }
                link(cell, target)
            }
        } else if date.count == 7, let first = PlannerDates.parse(date) {
            label(formatter(spec.locale, "MMMM y").string(from: first), titleX, margin + 24, 26, weight: 600, align: leading)
            let back = CGRect(x: rtl ? margin : margin + contentW - 60, y: margin, width: 60, height: 30)
            label(year, back.midX, back.midY + 5, 13, align: "center")
            link(back, year)
            let firstWeekday = PlannerDates.weekday(spec.weekStart)
            let weekday = PlannerDates.gregorian.component(.weekday, from: first)
            let offset = (weekday - firstWeekday + 7) % 7
            let days = PlannerDates.gregorian.range(of: .day, in: .month, for: first)?.count ?? 30
            let cellW = contentW / 7
            let cellH: CGFloat = 104
            let symbols = formatter(spec.locale, "EEE")
            for column in 0..<7 {
                let dayDate = PlannerDates.gregorian.date(byAdding: .day, value: column - offset, to: first) ?? first
                let x = rtl ? margin + contentW - CGFloat(column + 1) * cellW : margin + CGFloat(column) * cellW
                label(symbols.string(from: dayDate), x + cellW / 2, 104, 11, align: "center")
            }
            for dayIndex in 0..<days {
                let position = dayIndex + offset
                let column = position % 7, row = position / 7
                let x = rtl ? margin + contentW - CGFloat(column + 1) * cellW : margin + CGFloat(column) * cellW
                let cell = CGRect(x: x, y: 116 + CGFloat(row) * cellH, width: cellW, height: cellH)
                box(cell)
                guard let dayDate = PlannerDates.gregorian.date(byAdding: .day, value: dayIndex, to: first) else { continue }
                let key = PlannerDates.day(dayDate)
                label(String(dayIndex + 1), rtl ? cell.maxX - 6 : cell.minX + 6, cell.minY + 16, 12, weight: 600, align: leading)
                if spec.hijri {
                    label(hijri(dayDate, locale: spec.locale), rtl ? cell.minX + 6 : cell.maxX - 6, cell.minY + 16, 8,
                          align: rtl ? "start" : "end")
                }
                link(cell, key)
                slots.append(InkDaySlot(date: key, rect: cell))
            }
        } else if date.contains("-W") {
            label(date, titleX, margin + 24, 24, weight: 600, align: leading)
            let parts = date.components(separatedBy: "-W")
            let weekYear = Int(parts.first ?? "") ?? 0
            let week = Int(parts.last ?? "") ?? 1
            let monday = PlannerDates.iso.date(from: DateComponents(weekday: 2, weekOfYear: week, yearForWeekOfYear: weekYear)) ?? Date()
            let shift = spec.weekStart == "sunday" ? -1 : (spec.weekStart == "saturday" ? -2 : 0)
            let start = PlannerDates.gregorian.date(byAdding: .day, value: shift, to: monday) ?? monday
            let rowH = (page.height - 120 - margin) / 7
            let names = formatter(spec.locale, "EEEE d MMM")
            for index in 0..<7 {
                guard let dayDate = PlannerDates.gregorian.date(byAdding: .day, value: index, to: start) else { continue }
                let row = CGRect(x: margin, y: 100 + CGFloat(index) * rowH, width: contentW, height: rowH)
                box(row)
                let key = PlannerDates.day(dayDate)
                label(names.string(from: dayDate), rtl ? row.maxX - 8 : row.minX + 8, row.minY + 18, 12, weight: 600, align: leading)
                link(CGRect(x: row.minX, y: row.minY, width: row.width, height: 26), key)
                slots.append(InkDaySlot(date: key, rect: row))
            }
        } else if let dayDate = PlannerDates.parse(date) {
            label(formatter(spec.locale, "EEEE d MMMM y").string(from: dayDate), titleX, margin + 24, 22, weight: 600, align: leading)
            if spec.hijri {
                label(hijri(dayDate, locale: spec.locale), titleX, margin + 44, 12, align: leading)
            }
            let up: [(String, String)] = [
                (PlannerDates.week(dayDate), PlannerDates.week(dayDate)),
                (PlannerDates.month(dayDate), formatter(spec.locale, "MMM").string(from: dayDate)),
            ]
            for (index, item) in up.enumerated() {
                let x = rtl ? margin + CGFloat(index) * 90 : margin + contentW - CGFloat(index + 1) * 90
                let r = CGRect(x: x, y: margin + 6, width: 84, height: 28)
                box(r)
                label(item.1, r.midX, r.midY + 5, 12, align: "center")
                link(r, item.0)
            }
            let top: CGFloat = 100
            let hours = Array(7...21)
            let rowH = (page.height - top - margin) / CGFloat(hours.count)
            for (index, hour) in hours.enumerated() {
                let y = top + CGFloat(index) * rowH
                paths.append(InkArtPath(outline: [Float(margin), Float(y), Float(margin + contentW), Float(y)], color: line, fill: false))
                label(String(format: "%02d:00", hour), rtl ? margin + contentW - 4 : margin, y + 14, 10, align: leading)
            }
            slots.append(InkDaySlot(date: date, rect: CGRect(x: margin + 44, y: top, width: contentW - 44, height: page.height - top - margin)))
        }
        return InkTemplateArt(paths: paths, texts: texts, hotspots: hotspots, slots: slots)
    }
}
