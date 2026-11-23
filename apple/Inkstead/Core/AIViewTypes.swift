// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-23: note views, Markdown files in `<Note>.views/` next to the note.
// The core gathers every source of the note, builds the prompt, keeps the
// source numbers and writes the file; the app shows tabs (Phase 4).
//
// Privacy: views are made on this device only, by the local model or the
// system model (Apple Foundation Models). The core refuses an external
// engine for views.

struct AIViewSpec: Hashable, Identifiable {
    /// A built-in name (`overview`, `key-points`, …) or `custom`.
    var view: String
    /// The file and tab name.
    var name: String
    /// Empty for built-in views.
    var instruction: String = ""

    var id: String { view == "custom" ? "custom:" + name : view }
    var isCustom: Bool { view == "custom" }
}

struct AISavedView: Hashable, Identifiable {
    var name: String
    var path: String
    var view: String
    var made: String
    var from: String
    var engine: String
    /// "Out of date · Update".
    var outOfDate: Bool

    var id: String { path }
}

struct AIViewsSettings: Equatable {
    var keepUpToDate = true
    /// Default views for new notes, by `view` name.
    var defaults: [String] = []
}

protocol AIViewsService: AnyObject {
    /// The built-in views, then the person's own: what "Add view" lists.
    func viewSpecs() -> [AIViewSpec]
    func saveCustomView(name: String, instruction: String) throws -> AIViewSpec
    func removeCustomView(_ name: String) throws
    /// Blocking: gathers the note's sources. Run the plan, then `saveView`.
    func prepareView(path: String, spec: AIViewSpec) throws -> AIPlanBackend
    /// Writes the last answer of `plan`; returns the view's path.
    func saveView(_ plan: AIPlanBackend) throws -> String
    func viewsOf(_ path: String) throws -> [AISavedView]
    /// Blocking: updates the note's out-of-date views when the core's rule
    /// allows ("Keep views up to date"). Returns how many were updated.
    func updateStaleViews(path: String, quietMs: UInt64, charging: Bool) throws -> UInt32
    var viewsSettings: AIViewsSettings { get }
    func setViewsSettings(_ settings: AIViewsSettings) throws
}
