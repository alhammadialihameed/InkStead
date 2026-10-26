// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The places in the app sidebar (design/app-frame.md), in sidebar order.
/// Folders are listed between All notes and Tags once the library has some.
enum LibrarySection: String, CaseIterable, Identifiable, Hashable {
    case search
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
    /// Bottom group of the sidebar: Voice notes, Study, Tasks, Trash.
    static let toolGroup: [LibrarySection] = [.voiceNotes, .study, .tasks, .trash]

    var title: LocalizedStringKey {
        switch self {
        case .search: "Search"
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
        case .recent: "clock"
        case .pinned: "pin"
        case .allNotes: "book.closed"
        case .tags: "tag"
        case .voiceNotes: "mic"
        case .study: "rectangle.on.rectangle"
        case .tasks: "checkmark.square"
        case .trash: "trash"
        }
    }

    /// What the empty screen says until the feature exists.
    var placeholderMessage: LocalizedStringKey {
        switch self {
        case .search: "Search finds typed text and handwriting in every note."
        case .recent: "Notes you opened lately show up here."
        case .pinned: "Pin a note to keep it here."
        case .allNotes: "Notebooks, markdown notes, PDFs and ePubs show up here."
        case .tags: "Tags such as #physics from all your notes show up here."
        case .voiceNotes: "Recordings and their transcripts show up here."
        case .study: "Flashcard decks and reviews show up here."
        case .tasks: "Open tasks from every note show up here."
        case .trash: "Deleted notes stay here for 30 days."
        }
    }
}
