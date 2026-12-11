// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The places in the app sidebar (design/app-frame.md), in sidebar order.
/// Folders are listed between All notes and Tags once the library has some.
enum LibrarySection: String, CaseIterable, Identifiable, Hashable {
    case search
    /// Today in the Lumen shell's sidebar (LumenShellPlaces); the old sidebar shows Today among the knowledge places.
    case today
    case recent
    case pinned
    case allNotes
    case tags
    case voiceNotes
    case study
    case tasks
    case trash

    var id: String { rawValue }

    /// Top group of the sidebar: Recent, Pinned, All notes.
    static let libraryGroup: [LibrarySection] = [.recent, .pinned, .allNotes]
    /// Bottom group of the sidebar: Voice notes, Study, Tasks. Today, todo.txt
    /// and calendar.txt follow Tasks, and Trash comes last, as on Android.
    static let toolGroup: [LibrarySection] = [.voiceNotes, .study, .tasks]

    var title: LocalizedStringKey {
        switch self {
        case .search: "Search"
        case .today: "Today"
        case .recent: "Recent"
        case .pinned: "Pinned"
        case .allNotes: "All notes"
        case .tags: "Tags"
        case .voiceNotes: "Voice notes"
        case .study: "Study"
        case .tasks: "Tasks"
        case .trash: "Trash"
        }
    }

    var systemImage: String {
        switch self {
        case .search: "magnifyingglass"
        // The design's Today icon is the calendar (chrome.js TABS), as the iPhone's Today tab.
        case .today: "calendar"
        case .recent: "clock"
        case .pinned: "pin"
        // The design's tab icons as SF Symbols (chrome.js TABS: notebook, book, task, mic; HIG: SF Symbols). SF
        // Symbols has no "notebook": a closed book with lines of text is the nearest, and not a single notebook's
        // book.closed (run 1: "no SF Symbol named notebook").
        case .allNotes: "text.book.closed"
        case .tags: "tag"
        case .voiceNotes: "mic"
        // Not a second book beside Notes: tab icons must be easy to tell apart (HIG: Tab bars).
        case .study: "graduationcap"
        case .tasks: "checklist"
        case .trash: "trash"
        }
    }

    /// What the empty place says (UI-16).
    var placeholderMessage: LocalizedStringKey {
        switch self {
        case .search: "Search finds typed text and handwriting in every note."
        case .today: "Nothing for today yet"
        case .recent: "Notes you open show up here."
        case .pinned: "Pin notes to see them here."
        case .allNotes: "Notebooks, markdown notes, PDFs and ePubs show up here."
        case .tags: "Use #tags in your notes."
        case .voiceNotes: "Record while you write."
        case .study: "Flashcard decks and reviews show up here."
        case .tasks: "Open tasks from every note show up here."
        case .trash: "The trash is empty."
        }
    }
}
