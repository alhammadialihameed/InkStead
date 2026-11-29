// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Search's Folder, Tag, Date and Titles filters (flow 5 `search-filters-*`, the owner's kept rows), beside Kind.
/// Folder, Tag and Titles go into the query in the core's syntax (`path:`, `tag:#`, `in:title`); Date looks at the
/// found items' dates afterwards, as the core's query has no dates.
struct SearchFilters: Equatable {
    var folder: String?
    var tag: String?
    var date = SearchDateFilter.any
    var titlesOnly = false

    var isEmpty: Bool { folder == nil && tag == nil && date == .any && !titlesOnly }

    /// The query with the filters in the core's syntax.
    func apply(to query: String) -> String {
        var parts = [query.trimmingCharacters(in: .whitespacesAndNewlines)]
        guard !parts[0].isEmpty else { return "" }
        if let folder, !folder.isEmpty { parts.append("path:" + Self.quoted(folder)) }
        if let tag, !tag.isEmpty { parts.append("tag:" + Self.quoted("#" + tag)) }
        if titlesOnly { parts.append("in:title") }
        return parts.joined(separator: " ")
    }

    private static func quoted(_ value: String) -> String {
        value.contains(where: { $0 == " " || $0 == "\"" }) ? "\"" + value.replacingOccurrences(of: "\"", with: "") + "\"" : value
    }
}

/// The Date menu: any time, opened in the last 7 days, changed this month, created this month.
enum SearchDateFilter: String, CaseIterable, Identifiable {
    case any, openedThisWeek, changedThisMonth, createdThisMonth
    var id: String { rawValue }

    var title: String {
        switch self {
        case .any: KeptSearchL10n.tr("Any time")
        case .openedThisWeek: KeptSearchL10n.tr("Opened in the last 7 days")
        case .changedThisMonth: KeptSearchL10n.tr("Changed this month")
        case .createdThisMonth: KeptSearchL10n.tr("Created this month")
        }
    }

    /// Whether an item with these dates passes; `opened` from RecentActivity, the others in ms.
    func passes(opened: Date?, modifiedMs: Int64, createdMs: Int64, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch self {
        case .any:
            return true
        case .openedThisWeek:
            guard let opened else { return false }
            return now.timeIntervalSince(opened) <= 7 * 24 * 3600
        case .changedThisMonth:
            return calendar.isDate(Date(timeIntervalSince1970: Double(modifiedMs) / 1000), equalTo: now, toGranularity: .month)
        case .createdThisMonth:
            return calendar.isDate(Date(timeIntervalSince1970: Double(createdMs) / 1000), equalTo: now, toGranularity: .month)
        }
    }
}

/// The strings of the owner's kept rows built in Recording and search (flow 5), in their own table.
enum KeptSearchL10n {
    static let table = "KeptSearch"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the flow 5 kept rows' table.
    init(keptSearch key: String) {
        self.init(verbatim: KeptSearchL10n.tr(key))
    }
}
