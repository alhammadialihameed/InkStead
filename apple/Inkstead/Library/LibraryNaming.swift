// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The words of Rename and New folder by kind, and the name-clash check (flow 1 `rename`, `name-clash`): "Rename
/// notebook" with "Notebook name" as its example, and, when the name is taken in the same folder, "“Biology” is
/// already used" with "Use “Biology (2)”".
enum LibraryNaming {
    static func renameTitle(_ kind: EntryKind) -> String {
        switch kind {
        case .notebook: L10n.tr("Rename notebook")
        case .note: L10n.tr("Rename note")
        case .folder: L10n.tr("Rename folder")
        case .file: L10n.tr("Rename file")
        }
    }

    static func prompt(_ kind: EntryKind) -> String {
        switch kind {
        case .notebook: L10n.tr("Notebook name")
        case .note: L10n.tr("Note name")
        case .folder: L10n.tr("Folder name")
        case .file: L10n.tr("File name")
        }
    }

    /// When `name` is taken by another item of the same kind among `siblings`, the first free "name (n)", from 2.
    /// Names compare as the file system does on Apple devices: case and diacritics folded.
    static func clash(_ name: String, kind: EntryKind, renaming path: String?, siblings: [LibraryEntry]) -> String? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return nil }
        let taken = Set(siblings.filter { $0.kind == kind && $0.path != path }.map { fold($0.name) })
        guard taken.contains(fold(wanted)) else { return nil }
        var n = 2
        while taken.contains(fold("\(wanted) (\(n))")) { n += 1 }
        return "\(wanted) (\(n))"
    }

    static func clashTitle(_ name: String) -> String {
        L10n.tr("“\(name)” is already used")
    }

    /// "There is already a notebook with this name in Library. Use “Biology (2)” instead?"
    static func clashMessage(kind: EntryKind, place: String, suggestion: String) -> String {
        switch kind {
        case .notebook: L10n.tr("There is already a notebook with this name in \(place). Use “\(suggestion)” instead?")
        case .note: L10n.tr("There is already a note with this name in \(place). Use “\(suggestion)” instead?")
        case .folder: L10n.tr("There is already a folder with this name in \(place). Use “\(suggestion)” instead?")
        case .file: L10n.tr("There is already a file with this name in \(place). Use “\(suggestion)” instead?")
        }
    }

    static func useLabel(_ suggestion: String) -> String {
        L10n.tr("Use “\(suggestion)”")
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}

/// A rename that met a name already used beside it: the item, what was typed and the free "Name (2)".
struct NameClash {
    let entry: LibraryEntry
    let typed: String
    let suggestion: String
}
