// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if DEBUG
/// Sample tasks dated today, for screenshots of the Lumen Today's task list and its strike (`-demo.seed -demo.today`,
/// Debug builds only). Apart from the usual sample content so the UI tests that count its tasks keep their numbers.
enum LumenTodayDemo {
    static let argument = "-demo.today"
    static let folder = "Home"
    static let title = "Errands"

    /// The note's text: two open tasks due today and one done, in the Tasks plugin's date format the core reads.
    static func text(today: String) -> String {
        """
        # Errands

        - [ ] Hand in the pendulum lab report 📅 \(today)
        - [ ] Buy graph paper for the physics lab 📅 \(today)
        - [x] Book the lab room 📅 \(today)
        """
    }

    /// Writes the note once per library, when the argument is there.
    static func seed(_ backend: LibraryBackend, today: String = DayString.today) {
        guard TestSwitches.has(argument), (try? backend.item("\(folder)/\(title).md")) == nil else { return }
        do {
            if (try? backend.item(folder)) == nil { _ = try backend.createFolder(in: "", name: folder) }
            let entry = try backend.createNote(in: folder, title: title)
            let note = try backend.openNote(entry.path)
            try note.setText(text(today: today))
            try note.save()
        } catch {
            // Sample content is best effort.
        }
    }
}
#endif
