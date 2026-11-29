// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if DEBUG
extension DemoContent {
    /// The password of the `-demo.encrypted` library.
    static let encryptedPassword = "inkstead"

    /// For the UI tests of encrypted notes and locked notebooks (`-demo.encrypted`): encrypted notes set up with the
    /// password "inkstead" and no recovery code, an encrypted note "Diary", and a notebook "Private journal" with a
    /// lock. Encrypted notes are locked again at the end, so the library opens as it does after the auto-lock:
    /// "Diary" asks for the password, "Private journal" for Face ID or the passcode.
    static func seedEncrypted(_ backend: LibraryBackend) {
        if !backend.encryptionInfo().isSetUp {
            _ = try? backend.setUpEncryption(password: encryptedPassword, recoveryCode: false)
        }
        if !backend.encryptionInfo().isUnlocked {
            try? backend.unlockEncryption(password: encryptedPassword)
        }
        if (try? backend.item("Diary.md.age")) == nil {
            if (try? backend.item("Diary.md")) == nil, let entry = try? backend.createNote(in: "", title: "Diary"),
               let note = try? backend.openNote(entry.path) {
                try? note.setText("# Diary\n\nWhat I don't want on the screen when someone looks over.\n")
                try? note.save()
            }
            _ = try? backend.encrypt("Diary.md")
        }
        if (try? backend.item("Private journal.ink")) == nil,
           let entry = try? backend.createNotebook(in: "", title: "Private journal") {
            _ = try? backend.lockNotebook(entry.path)
        }
        try? backend.lockEncryption()
    }
}
#endif
