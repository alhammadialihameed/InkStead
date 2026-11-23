// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// AUD-26 "Save as recording" on iPad and iPhone: NoteSpeaker.write makes the spoken version as an
// M4A with the device's voices; this hands it to the core, which keeps it as a recording with
// `spoken: true` in a notebook, or as `<Note> (spoken).m4a` embedded at the end of a Markdown note.
// The temporary file is removed.

enum SpokenTarget: Equatable {
    case notebook(id: String, title: String)
    case note(path: String)
}

enum SpokenSave {
    /// Returns the recording's id or the audio file's path.
    static func keep(_ file: URL, as target: SpokenTarget, in library: AudioLibraryBackend) throws -> String {
        defer { try? FileManager.default.removeItem(at: file) }
        let path = file.path(percentEncoded: false)
        switch target {
        case .notebook(let id, let title):
            return try library.importSpokenRecording(notebookID: id, path: path, title: title).id
        case .note(let notePath):
            return try library.saveSpokenForNote(notePath, path: path)
        }
    }

    /// A file in the temporary folder for NoteSpeaker.write.
    static func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("spoken-\(UUID().uuidString).m4a")
    }
}
