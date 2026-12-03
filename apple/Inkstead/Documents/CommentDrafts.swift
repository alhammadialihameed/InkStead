// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// What saving a highlight's note did.
enum CommentSaveResult: Equatable {
    case saved
    /// The highlight was removed meanwhile: nothing was saved.
    case gone
    case failed(String)
}

/// Notes typed in a highlight editor that weren't saved yet, by document and highlight. They're in memory only: never
/// written to disk, synced or logged, so a note that couldn't be saved is gone when the app ends.
@MainActor
final class CommentDrafts {
    static let shared = CommentDrafts()

    private var texts: [String: String] = [:]

    private func key(_ path: String, _ highlightID: String) -> String {
        path + "\u{1F}" + highlightID
    }

    func text(path: String, highlightID: String) -> String? {
        texts[key(path, highlightID)]
    }

    func keep(_ text: String, path: String, highlightID: String) {
        texts[key(path, highlightID)] = text
    }

    func clear(path: String, highlightID: String) {
        texts[key(path, highlightID)] = nil
    }
}

/// The highlight editor's note, apart from SwiftUI: what it loaded, what's typed, and whether the person changed it.
///
/// Only a note the person changed is sent, so an editor that's made again never puts back older text. Done and every
/// other way of closing save the same way. "Saved" means the document has it; otherwise the text stays, here and as a
/// draft that the editor shows again the next time.
@MainActor
struct CommentEditing {
    let path: String
    let highlightID: String
    let loaded: String
    private(set) var text: String
    /// The person changed the note here, or it's a draft that wasn't saved before.
    private(set) var edited: Bool
    /// The text is a draft from an earlier try that wasn't saved.
    private(set) var fromBefore: Bool
    /// Why the last save didn't work.
    private(set) var problem: String?
    private let drafts: CommentDrafts

    init(path: String, highlightID: String, loaded: String, drafts: CommentDrafts) {
        self.path = path
        self.highlightID = highlightID
        self.loaded = loaded
        self.drafts = drafts
        if let kept = drafts.text(path: path, highlightID: highlightID) {
            text = kept
            edited = true
            fromBefore = true
        } else {
            text = loaded
            edited = false
            fromBefore = false
        }
    }

    /// The person typed.
    mutating func type(_ new: String) {
        guard new != text else { return }
        text = new
        edited = true
    }

    /// Sends the note if the person changed it, and keeps it when that didn't work. Nil: nothing was changed, so
    /// nothing was sent.
    @discardableResult
    mutating func save(_ send: (String) -> CommentSaveResult) -> CommentSaveResult? {
        guard edited else { return nil }
        let result = send(text)
        switch result {
        case .saved:
            drafts.clear(path: path, highlightID: highlightID)
            edited = false
            fromBefore = false
            problem = nil
        case .gone:
            drafts.keep(text, path: path, highlightID: highlightID)
            problem = L10n.tr("This highlight was removed, so the note wasn't saved. Copy it to keep it.")
        case .failed(let message):
            drafts.keep(text, path: path, highlightID: highlightID)
            problem = (text.isEmpty ? L10n.tr("The note wasn't cleared.") : L10n.tr("The note wasn't saved.")) + " " + message
        }
        return result
    }

    /// The person discarded the note that wasn't saved: the document's note comes back.
    mutating func discard() {
        drafts.clear(path: path, highlightID: highlightID)
        text = loaded
        edited = false
        fromBefore = false
        problem = nil
    }

    /// Delete ended: only a deleted highlight takes its draft along. A delete that failed keeps the note.
    func deleted(_ ok: Bool) {
        guard ok else { return }
        drafts.clear(path: path, highlightID: highlightID)
    }
}
