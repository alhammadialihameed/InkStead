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
    /// A notebook's page versions when the view was made, in page order; empty for other notes and older views.
    var pageVersions: [AIPageVersion] = []

    var id: String { path }
}

struct AIPageVersion: Hashable {
    var pageId: String
    var version: String
}

/// A source of a note's views (flow 14, "Note views: sources").
struct AINoteSource: Hashable, Identifiable {
    enum Kind: String {
        case note, page, pdf, recording, picture, web
    }

    /// `note`, `pdf`, `page:<page id>`, `recording:<audio path>`, `picture:<picture path>` or `web:<file name>`.
    var id: String
    /// Nil for a kind this build doesn't know yet.
    var kind: Kind?
    var title: String
    /// The note, the notebook, the recording's or picture's file, or the web source's file.
    var path: String
    var pageId: String?
    var url: String?
    var addedMs: Int64
}

/// One number of a view's legend: "1 · Pendulum lab, p. 2".
struct AIViewLegendEntry: Hashable, Identifiable {
    var n: UInt32
    var title: String
    var path: String
    var pageId: String?

    var id: UInt32 { n }
}

/// The numbers one line of a view cites; `line` counts from 0 after the view's properties.
struct AIViewLineRefs: Hashable {
    var line: UInt32
    var refs: [UInt32]
}

struct AIViewSourcesInfo: Hashable {
    var legend: [AIViewLegendEntry] = []
    var lines: [AIViewLineRefs] = []
}

/// "Page 3 changed".
struct AIViewChange: Hashable {
    enum Kind: String {
        case added, changed, removed
    }

    var pageId: String
    /// From 1: where the page is now, or where it was when removed.
    var pageNumber: UInt32
    var kind: Kind
}

/// Where "Copy to notes" put a view on a notebook page.
struct AIViewCopy {
    var pageId: String
    /// It went on a new page (no room on the page asked for, or none given).
    var newPage: Bool
    /// What to redraw when the page is open.
    var change: InkPageChange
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

    // Flow 14: the views' sources, their numbers, which page changed, and Copy to notes.

    /// The note, or a notebook's pages, the file, recordings and pictures, then the web pages added to the views.
    func noteSources(_ path: String) throws -> [AINoteSource]
    /// Blocking, up to 30 s: NEVER on the main thread. Only right after the person's own Add under "Add a web page"
    /// (DOC-16 step 1); never on the app's own initiative.
    func addWebSource(path: String, url: String) throws -> AINoteSource
    /// A `web:` source only; its file goes to the trash.
    func removeSource(path: String, id: String) throws
    func viewSources(_ viewPath: String) throws -> AIViewSourcesInfo
    /// A Markdown note gets the view at its end (one undo step in the note) and this returns nil; a notebook gets a
    /// text box on `pageId`, or on a new page, as one undo step on that page.
    func copyViewToNote(viewPath: String, targetPath: String, pageId: String?, part: String?) throws -> AIViewCopy?
    func viewChanges(_ viewPath: String) throws -> [AIViewChange]
}
