// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI
import UIKit

/// The M6 settings. Most are keys in the library's synced settings document
/// (SYN-10) under `markdown.*`, `templates.*`, `daily.*`, `tasks.*`, `todo.*`,
/// `calendar.*`, `slides.*` and `quickCapture.*`, so the core and the other
/// devices see them. A few belong to this device only and stay in the app's
/// preferences. Values are JSON text, like `SyncedSetting`.
@MainActor
@Observable
final class KnowledgeSettings {
    static let shared = KnowledgeSettings()

    /// Bumped on every change so views that read a setting refresh.
    private(set) var revision = 0
    @ObservationIgnored private weak var backend: SyncBackend?
    @ObservationIgnored private let defaults = UserDefaults.standard

    func attach(_ backend: SyncBackend?) {
        self.backend = backend
        revision += 1
    }

    /// Another device changed the synced settings.
    func pull() {
        revision += 1
    }

    // MARK: Raw access

    private func raw(_ key: String) -> String? {
        _ = revision
        if let value = backend?.setting(key) { return value }
        return defaults.string(forKey: "knowledge." + key)
    }

    private func store(_ key: String, _ json: String, synced: Bool = true) {
        defaults.set(json, forKey: "knowledge." + key)
        if synced { try? backend?.setSetting(key, value: json) }
        revision += 1
    }

    func bool(_ key: String, _ fallback: Bool) -> Bool {
        SyncedSetting.bool(raw(key)) ?? fallback
    }

    func string(_ key: String, _ fallback: String) -> String {
        SyncedSetting.string(raw(key)) ?? fallback
    }

    func int(_ key: String, _ fallback: Int) -> Int {
        raw(key).flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? fallback
    }

    func set(_ key: String, _ value: Bool, synced: Bool = true) {
        store(key, SyncedSetting.encode(value), synced: synced)
    }

    func set(_ key: String, _ value: String, synced: Bool = true) {
        store(key, SyncedSetting.encode(value), synced: synced)
    }

    func set(_ key: String, _ value: Int, synced: Bool = true) {
        store(key, String(value), synced: synced)
    }

    /// A binding for a settings screen.
    func binding(_ key: String, _ fallback: Bool, synced: Bool = true) -> Binding<Bool> {
        Binding(get: { self.bool(key, fallback) }, set: { self.set(key, $0, synced: synced) })
    }

    func binding(_ key: String, _ fallback: String, synced: Bool = true) -> Binding<String> {
        Binding(get: { self.string(key, fallback) }, set: { self.set(key, $0, synced: synced) })
    }

    func binding(_ key: String, _ fallback: Int, synced: Bool = true) -> Binding<Int> {
        Binding(get: { self.int(key, fallback) }, set: { self.set(key, $0, synced: synced) })
    }

    // MARK: Markdown blocks (MD-13 to MD-17)

    var renderMath: Bool { bool("markdown.renderMath", true) }
    var renderDiagrams: Bool { bool("markdown.renderDiagrams", true) }
    var codeLineNumbers: Bool { bool("markdown.codeLineNumbers", false) }
    var codeWrap: Bool { bool("markdown.codeWrap", false) }
    var tabWidth: Int { max(1, min(8, int("markdown.tabWidth", 4))) }
    var stackColumns: Bool { bool("markdown.stackColumns", true) }

    // MARK: Templates and daily notes (MD-11, MD-12)

    var templatesFolder: String { string("templates.folder", "Templates") }
    var dailyFolder: String { string("daily.folder", "Daily notes") }
    var dailyFormat: String { string("daily.format", "YYYY-MM-DD") }
    var openDailyOnLaunch: Bool { bool("daily.openOnLaunch", false) }

    /// The default template of a folder (MD-11 step 7, `templates.folderDefaults`,
    /// folder path to template path); the nearest folder above counts too, as in the core.
    func folderTemplate(_ folder: String) -> String? {
        guard let json = raw("templates.folderDefaults"), let data = json.data(using: .utf8),
              let map = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        var path = folder.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        while true {
            if let template = map[path] as? String, !template.isEmpty { return template }
            if path.isEmpty { return nil }
            path = LibraryPath.parent(path)
        }
    }

    /// Sets, or with nil clears, the default template of exactly this folder.
    func setFolderTemplate(_ folder: String, template: String?) {
        var map: [String: Any] = [:]
        if let json = raw("templates.folderDefaults"), let data = json.data(using: .utf8),
           let old = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            map = old
        }
        let key = folder.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if let template, !template.isEmpty { map[key] = template } else { map[key] = nil }
        guard let data = try? JSONSerialization.data(withJSONObject: map, options: [.sortedKeys]) else { return }
        store("templates.folderDefaults", String(decoding: data, as: UTF8.self))
    }

    // MARK: Tasks and checklists (LRN-01, LRN-02)

    var defaultReminderTime: String { string("tasks.defaultReminderTime", "09:00") }
    /// "all" or "device" (Q-LRN-4). Kept on this device.
    var remindOn: String { SyncedSetting.string(defaults.string(forKey: "knowledge.tasks.remindOn")) ?? "all" }
    var remindersOnThisDevice: Bool {
        _ = revision
        return defaults.object(forKey: "knowledge.tasks.remindersEnabled") as? Bool ?? true
    }
    var naturalLanguage: Bool { bool("tasks.naturalLanguage", true) }
    /// "emoji" (Tasks plugin) or "dataview" (Q-LRN-6).
    var taskSyntax: String { string("tasks.syntax", "emoji") }
    var timeSensitive: Bool { bool("tasks.timeSensitive", false) }
    var moveCheckedToBottom: Bool { bool("tasks.checklistMoveChecked", true) }
    var checkedCollapsed: Bool { bool("tasks.checklistCollapsed", false) }
    var strikeChecked: Bool { bool("tasks.checklistStrike", true) }

    // MARK: todo.txt and calendar.txt (LRN-13, LRN-14)

    var todoPath: String { string("todo.path", "todo.txt") }
    var donePath: String { string("todo.donePath", "done.txt") }
    var todoDefaultView: String { string("todo.defaultView", "list") }
    var todoCreationDate: Bool { bool("todo.creationDate", true) }
    var todoHideFuture: Bool { bool("todo.hideFuture", true) }
    var calendarPath: String { string("calendar.path", "calendar.txt") }
    var calendarDefaultView: String { string("calendar.defaultView", "list") }
    var calendarReminders: Bool { bool("calendar.reminders", false) }
    var calendarLeadMinutes: Int { int("calendar.leadMinutes", 15) }
    var calendarHijri: Bool { bool("calendar.hijri", false) }

    // MARK: Slides (MD-20, LRN-11, LRN-12)

    var slideInkSeconds: Int { int("slides.inkSeconds", 3) }
    var pencilDoubleTapNext: Bool { bool("slides.pencilDoubleTapNext", true) }
    /// "ask", "always" or "never".
    var presentOnExternal: String { string("slides.presentOnExternal", "ask") }
    var autoFit: Bool { bool("slides.autoFit", true) }

    // MARK: Quick capture (ORG-14)

    /// "notebook" or "note".
    var captureKind: String {
        string("quickCapture.defaultKind", UIDevice.current.userInterfaceIdiom == .pad ? "notebook" : "note")
    }

    var openAfterUnlock: Bool { bool("quickCapture.openAfterUnlock", true) }

    // MARK: Saved filters

    /// Saved views of the Tasks screen (LRN-02 step 8), synced as JSON.
    var savedTaskViews: [SavedTaskView] {
        guard let json = raw("tasks.savedViews"), let data = json.data(using: .utf8),
              let views = try? JSONDecoder().decode([SavedTaskView].self, from: data) else { return [] }
        return views
    }

    func setSavedTaskViews(_ views: [SavedTaskView]) {
        guard let data = try? JSONEncoder().encode(views) else { return }
        store("tasks.savedViews", String(decoding: data, as: UTF8.self))
    }
}

/// A saved filter of the Tasks screen.
struct SavedTaskView: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var icon: String
    var filter: TaskQuery
    var showInSidebar: Bool
    var morningSummary: Bool
    /// Flow 9: the filters the app applies itself (sources, tags with their
    /// marks, priority as High/Medium/Low/None). Older views have none.
    var sources: [String]? = nil
    var tags: [String]? = nil
    var priorities: [String]? = nil
}
