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
            if TestSwitches.has("-library.reset"), TestSwitches.has("-demo.dashboard") {
                try seedDashboard(backend, today: today)
            }
        } catch {
            // Sample content is best effort.
        }
    }

    // Exercise the same history, colours, conversations and calendar reads as a normal library.
    private static func seedDashboard(_ backend: LibraryBackend, today: String) throws {
        for (path, color) in [("School", "orange"), ("Work", "blue"), ("Home", "green"),
                              ("Flashcards", "pink"), ("Quizzes", "yellow")] {
            _ = try backend.setFolderColor(path, color: color)
        }
        let arabic = AppSettings.shared.languageCode == "ar"
        if let knowledge = backend.knowledge {
            let entry = try knowledge.dailyNote(date: today)
            let note = try backend.openNote(entry.path)
            try note.setText(arabic
                ? "قارنّا زمن اهتزاز البندول عند ثلاثة أطوال مختلفة.\nراجع القياسات قبل الدرس.\nاتصل بسارة."
                : "Compare the period of the pendulum at three lengths.\nCheck the calibration before the lecture.\nCall Sara this evening.")
            try note.save()
            for event in ["09:00-11:00 Thermodynamics", "13:00-14:00 Optical trap", "15:30-16:30 Office hours"] {
                try knowledge.calendarAdd("calendar.txt", date: today, text: event)
            }
        }
        if let voice = backend as? SpeechLibraryBackend {
            let inbox = try voice.voiceInbox()
            for line in ["Ask Lena for the calibration file before the lab slot at one.",
                         "Start with a single bead as the smallest heat engine.", "Buy rye flour, 1 kilo."] {
                _ = try voice.addVoiceText(conversation: inbox, text: line)
            }
            for (name, line) in [("Kitchen", "Starter doubled in five hours."), ("Thesis", "Keep the diagram in the introduction."),
                                 ("Physics 201", "Ask about the efficiency calculation.")] {
                let conversation = try voice.createVoiceConversation(title: name)
                _ = try voice.addVoiceText(conversation: conversation.path, text: line)
            }
        }
        for item in AllNotes.newestFirst(backend).filter({ $0.kind == .note && $0.parent.hasPrefix("School") }).prefix(4) {
            try backend.markOpened(item.path)
            RecentActivity.touch(item.path)
        }
        guard let samples = backend as? SampleNotebookBackend,
              let json = SampleNotebook.json(language: AppSettings.shared.languageCode) else { return }
        let sample = try samples.addSampleNotebook(parent: "", sampleJSON: json)
        StarterContent.remember(sample)
        try backend.markOpened(sample.path)
        RecentActivity.touch(sample.path)
        if let audio = backend as? AudioLibraryBackend, let id = sample.notebookID,
           let encoded = ProcessInfo.processInfo.environment["DASHBOARD_TONE"], let data = Data(base64Encoded: encoded) {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".aac")
            try data.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            _ = try audio.importRecording(notebookID: id, path: url.path, title: "Calibration tone")
        }
    }
}
#endif
