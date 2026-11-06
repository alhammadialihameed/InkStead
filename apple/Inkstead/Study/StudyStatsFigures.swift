// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The numbers of the Statistics tab (flow 6 "Stats" A1), worked out from
/// what the core reports about the study log, so the view only draws them
/// and the tests can check them.
struct StudyStatsFigures {
    /// The ranges the dashboard offers, as the prototype does.
    static let ranges = [7, 30]

    let stats: StudyStatsInfo
    /// The day of the last square of the heatmap and of the last bar.
    let today: Date
    var calendar = Calendar(identifier: .gregorian)

    // MARK: Reviews a day

    /// Ratings each day of the range, oldest first, today last.
    var reviewsPerDay: [Int] {
        stats.rightPerDay.indices.map { stats.rightPerDay[$0] + (stats.againPerDay.indices.contains($0) ? stats.againPerDay[$0] : 0) }
    }

    var right: Int { stats.rightPerDay.reduce(0, +) }
    var again: Int { stats.againPerDay.reduce(0, +) }

    /// The days to put under the bars: the first, the middle and today, as
    /// offsets from today.
    static func axisDays(_ days: Int) -> [Int] {
        guard days > 1 else { return [0] }
        return [-(days - 1), -(days / 2), 0]
    }

    // MARK: Next 30 days

    var dueTotal: Int { stats.forecast.reduce(0, +) }
    var dueToday: Int { stats.forecast.first ?? 0 }

    // MARK: Study days

    /// The first day of the heatmap, from the core's `YYYY-MM-DD`, or the
    /// day as many squares back from today.
    var heatmapStart: Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        if let date = formatter.date(from: stats.heatmapStart) { return date }
        return calendar.date(byAdding: .day, value: -(max(stats.heatmap.count, 1) - 1), to: calendar.startOfDay(for: today)) ?? today
    }

    /// Rows are the days of the week, Monday on top: how many squares the
    /// first column leaves empty above the first day.
    var leadingBlanks: Int {
        (calendar.component(.weekday, from: heatmapStart) + 5) % 7
    }

    /// Column and row of each day of the heatmap.
    func cell(_ index: Int) -> (column: Int, row: Int) {
        let i = index + leadingBlanks
        return (i / 7, i % 7)
    }

    var columns: Int {
        guard !stats.heatmap.isEmpty else { return 0 }
        return cell(stats.heatmap.count - 1).column + 1
    }

    /// A month name under the column where every second month begins, as
    /// the prototype labels the year (Nov, Jan, Mar, …).
    func monthLabels() -> [(column: Int, month: Date)] {
        var labels: [(Int, Date)] = []
        var lastMonth = -1
        var shown = 0
        for i in stats.heatmap.indices {
            guard let date = calendar.date(byAdding: .day, value: i, to: heatmapStart) else { continue }
            let month = calendar.component(.month, from: date)
            guard month != lastMonth else { continue }
            lastMonth = month
            if shown % 2 == 0 { labels.append((cell(i).column, date)) }
            shown += 1
        }
        return labels
    }

    /// Days with at least one review.
    var studiedDays: Int { stats.heatmap.filter { $0 > 0 }.count }

    /// 0 for none, then 1 to 4 by the share of the busiest day.
    static func level(_ count: Int, top: Int) -> Int {
        count == 0 || top == 0 ? 0 : min(4, 1 + Int(Double(count) / Double(top) * 3.99))
    }

    // MARK: Tiles

    /// Seconds per card with one decimal.
    var secondsPerCard: String { String(format: "%.1f", Double(stats.msPerCard) / 1000) }

    /// Whole numbers, with one decimal under 10 ("0.4", "3.5", "12").
    static func amount(_ v: Float) -> String? {
        if v > 0 && v < 0.1 { return nil }
        return v >= 10 || v == 0 ? "\(Int(v.rounded()))" : String(format: "%.1f", v)
    }
}
