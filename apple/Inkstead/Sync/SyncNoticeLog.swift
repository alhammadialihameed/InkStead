// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Diagnostics › Recent notices (flow 7 `diagnostics`, the owner's kept rows): the sync notices this device showed in
/// the last 30 days, each kept with its words so it can be seen again as it was. On this device only; no note text.
struct SyncNotice: Codable, Identifiable, Hashable {
    var id = UUID()
    var atMs: Int64
    /// `stopped`, `join`, `handoff`.
    var kind: String
    var title: String
    var detail: String
}

enum SyncNoticeLog {
    static let key = "sync.notices"
    static let days: Double = 30
    static let limit = 60

    /// Keeps a notice; the same notice again within the hour is not kept twice.
    static func record(_ kind: String, title: String, detail: String, now: Date = Date(), defaults: UserDefaults = .standard) {
        var list = load(defaults)
        let atMs = Int64(now.timeIntervalSince1970 * 1000)
        if list.contains(where: { $0.kind == kind && $0.title == title && atMs - $0.atMs < 3_600_000 }) { return }
        list.insert(SyncNotice(atMs: atMs, kind: kind, title: title, detail: detail), at: 0)
        save(Array(pruned(list, now: now).prefix(limit)), defaults)
    }

    /// The notices of the last 30 days, newest first.
    static func recent(now: Date = Date(), defaults: UserDefaults = .standard) -> [SyncNotice] {
        pruned(load(defaults), now: now).sorted { $0.atMs > $1.atMs }
    }

    private static func pruned(_ list: [SyncNotice], now: Date) -> [SyncNotice] {
        let oldest = Int64((now.timeIntervalSince1970 - days * 24 * 3600) * 1000)
        return list.filter { $0.atMs >= oldest }
    }

    private static func load(_ defaults: UserDefaults) -> [SyncNotice] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([SyncNotice].self, from: data)) ?? []
    }

    private static func save(_ list: [SyncNotice], _ defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(list), forKey: key)
    }
}

/// The strings of the owner's kept rows built in Sync (flow 7), in their own table (`KeptSync.xcstrings`).
enum KeptSyncL10n {
    static let table = "KeptSync"

    static func tr(_ key: String) -> String {
        AppSettings.shared.stringsBundle.localizedString(forKey: key, value: key, table: table)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: tr(key), locale: AppSettings.shared.locale, arguments: arguments)
    }
}

extension Text {
    /// A text from the flow 7 kept rows' table.
    init(keptSync key: String) {
        self.init(verbatim: KeptSyncL10n.tr(key))
    }
}
