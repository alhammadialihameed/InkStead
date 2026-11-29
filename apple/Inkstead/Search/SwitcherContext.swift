// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import SwiftUI

/// What the quick switcher can do with the item in front (flow 5 `quick-switcher-commands`, the owner's kept rows):
/// Export as PDF, Start recording and Summarize. The open editor runs them; the switcher only asks, through
/// `EditorCommandRequest`, so it never holds the editor.
enum SwitcherContextCommand: String, CaseIterable, Identifiable {
    case exportPDF, startRecording, summarize
    var id: String { rawValue }

    func title(notebook: Bool) -> String {
        switch self {
        case .exportPDF: KeptSearchL10n.tr("Export as PDF")
        case .startRecording: KeptSearchL10n.tr("Start recording")
        case .summarize: KeptSearchL10n.tr(notebook ? "Summarize this notebook" : "Summarize this note")
        }
    }

    var systemImage: String {
        switch self {
        case .exportPDF: "square.and.arrow.up"
        case .startRecording: "mic"
        case .summarize: "sparkles"
        }
    }

    /// The commands for the item in front: Start recording for a notebook that can record now (a note doesn't);
    /// Summarize only while AI and its Summaries switch are on (as the editors' own Summarize).
    static func available(notebook: Bool, summarizes: Bool, canRecord: Bool) -> [SwitcherContextCommand] {
        allCases.filter { command in
            switch command {
            case .exportPDF: true
            case .startRecording: notebook && canRecord
            case .summarize: summarizes
            }
        }
    }

    /// The commands whose title holds `query` (all of them for an empty one), as `SwitcherCommand.matching`.
    static func matching(_ query: String, in commands: [SwitcherContextCommand], notebook: Bool) -> [SwitcherContextCommand] {
        guard !query.isEmpty else { return commands }
        return commands.filter {
            $0.title(notebook: notebook).range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

/// The item in front of the library, for the switcher's context commands.
struct SwitcherFrontItem: Equatable {
    var path: String
    var isNotebook: Bool

    @MainActor
    static func current(_ store: LibraryStore) -> SwitcherFrontItem? {
        switch store.presented {
        case .notebook:
            guard let path = store.presentedPath, !path.isEmpty else { return nil }
            return SwitcherFrontItem(path: path, isNotebook: true)
        case .note(let path, _):
            return SwitcherFrontItem(path: store.presentedPath ?? path, isNotebook: false)
        default:
            return nil
        }
    }
}

/// The bridge from the switcher to the open editor: a notification with the item's path, so only the editor of that
/// item runs the command.
enum EditorCommandRequest {
    static let name = Notification.Name("org.inkstead.switcher.editorCommand")

    @MainActor
    static func post(_ command: SwitcherContextCommand, path: String) {
        NotificationCenter.default.post(name: name, object: nil, userInfo: ["command": command.rawValue, "path": path])
    }

    /// The command in `note` when it is for `path`.
    static func command(in note: Notification, for path: String?) -> SwitcherContextCommand? {
        guard let path, !path.isEmpty, note.userInfo?["path"] as? String == path,
              let raw = note.userInfo?["command"] as? String else { return nil }
        return SwitcherContextCommand(rawValue: raw)
    }
}

extension View {
    /// Runs the switcher's commands meant for the item at `path` (flow 5, kept rows).
    func onSwitcherCommand(for path: String?, perform: @escaping (SwitcherContextCommand) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: EditorCommandRequest.name)) { note in
            if let command = EditorCommandRequest.command(in: note, for: path) { perform(command) }
        }
    }
}
