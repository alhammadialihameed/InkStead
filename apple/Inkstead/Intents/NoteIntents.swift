// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import Foundation

// ORG-20: New note, New notebook, Add to a note, Open a note, Find notes,
// Start a recording and Add a task, for Siri, Shortcuts and automations. The work is
// done by the core through `AssistantLibrary`; Open a note and Start a
// recording open the app (which asks to unlock when app lock is on).

struct NoteEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Note", table: "Knowledge"))
    static let defaultQuery = NoteQuery()

    let id: String
    let title: String
    let firstLine: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(title)", subtitle: "\(firstLine)")
    }

    init(_ note: AssistantNoteInfo) {
        id = note.path
        title = note.title
        firstLine = note.firstLine
    }
}

struct NoteQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [String]) async throws -> [NoteEntity] {
        let library = try AssistantLibrary.require()
        let locked = AssistantLock.now.appLocked
        return identifiers.compactMap { try? NoteEntity(library.assistantOpenNote($0, appLocked: locked)) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [NoteEntity] {
        try AssistantLibrary.require().assistantFindNotes(string, limit: 20, appLocked: AssistantLock.now.appLocked)
            .map(NoteEntity.init)
    }

    func suggestedEntities() async throws -> [NoteEntity] { [] }
}

struct NewNoteIntent: AppIntent {
    static let title = LocalizedStringResource("New note", table: "Knowledge")

    @Parameter(title: LocalizedStringResource("Text", table: "Knowledge"))
    var text: String?

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let path = try AssistantLibrary.require().assistantNewNote(text: text ?? "", lock: AssistantLock.now)
        return .result(value: path)
    }
}

struct NewNotebookIntent: AppIntent {
    static let title = LocalizedStringResource("New notebook", table: "Knowledge")

    @Parameter(title: LocalizedStringResource("Title", table: "Knowledge"))
    var name: String?

    /// Makes the notebook in the library's top folder and opens it when the app is in front (or next
    /// time it is); returns its path for Shortcuts.
    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let path = try AssistantLibrary.require().assistantNewNotebook(title: name ?? "", lock: AssistantLock.now)
        AssistantRequests.post(.open(path))
        return .result(value: path)
    }
}

struct AddToNoteIntent: AppIntent {
    static let title = LocalizedStringResource("Add to a note", table: "Knowledge")

    @Parameter(title: LocalizedStringResource("Note", table: "Knowledge"))
    var note: NoteEntity

    @Parameter(title: LocalizedStringResource("Text", table: "Knowledge"))
    var text: String

    @MainActor
    func perform() async throws -> some IntentResult {
        let lock = AppLockController.shared
        try AssistantLibrary.require().assistantAddToNote(
            note.id, text: text, appLocked: lock.isLockedNow, capturesWhileLocked: lock.capturesWhileLocked)
        return .result()
    }
}

struct FindNotesIntent: AppIntent {
    static let title = LocalizedStringResource("Find notes", table: "Knowledge")

    @Parameter(title: LocalizedStringResource("Search for", table: "Knowledge"))
    var query: String

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<[NoteEntity]> {
        .result(
            value: try AssistantLibrary.require()
                .assistantFindNotes(query, limit: 20, appLocked: AssistantLock.now.appLocked)
                .map(NoteEntity.init))
    }
}

struct OpenNoteIntent: AppIntent {
    static let title = LocalizedStringResource("Open a note", table: "Knowledge")
    static let openAppWhenRun = true

    @Parameter(title: LocalizedStringResource("Note", table: "Knowledge"))
    var note: NoteEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AssistantRequests.post(.open(note.id))
        return .result()
    }
}

/// The open intent the system needs for a note it found itself (visual search, NoteVisualSearch): a query whose
/// result is a NoteEntity must have an OpenIntent for that entity, or App Intents metadata fails the archive. It does
/// what Open a note does; it is not shown in Shortcuts, so Siri and Shortcuts keep Open a note and its phrases.
struct OpenNoteEntityIntent: OpenIntent {
    static let title = LocalizedStringResource("Open a note", table: "Knowledge")
    static let isDiscoverable = false

    @Parameter(title: LocalizedStringResource("Note", table: "Knowledge"))
    var target: NoteEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        AssistantRequests.post(.open(target.id))
        return .result()
    }
}

struct StartRecordingIntent: AppIntent {
    static let title = LocalizedStringResource("Start a recording", table: "Knowledge")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AssistantRequests.post(.record)
        return .result()
    }
}

struct AddTaskIntent: AppIntent {
    static let title = LocalizedStringResource("Add a task", table: "Knowledge")

    @Parameter(title: LocalizedStringResource("Task", table: "Knowledge"))
    var text: String

    @Parameter(title: LocalizedStringResource("Due", table: "Knowledge"))
    var due: Date?

    @MainActor
    func perform() async throws -> some IntentResult {
        try AssistantLibrary.require().assistantAddTask(text, due: AssistantLibrary.day(due), lock: AssistantLock.now)
        return .result()
    }
}

/// What an action that opens the app asks the app to do; the app's frame
/// handles it (Phase 4 shows the recording bar or the note).
enum AssistantRequest: Equatable {
    case open(String)
    case record
}

enum AssistantRequests {
    static let posted = Notification.Name("org.inkstead.assistantRequest")
    @MainActor private(set) static var pending: AssistantRequest?

    @MainActor
    static func post(_ request: AssistantRequest) {
        pending = request
        NotificationCenter.default.post(name: posted, object: nil)
    }

    /// Keeps `request` for later without telling the app now.
    @MainActor
    static func keep(_ request: AssistantRequest) {
        pending = request
    }

    @MainActor
    static func take() -> AssistantRequest? {
        defer { pending = nil }
        return pending
    }

    /// What the app's frame takes. Nothing while the app only hosts the unit
    /// tests: they post and take the request themselves, and the running
    /// app took it first (AssistantTests failed on both devices).
    @MainActor
    static func takeForApp() -> AssistantRequest? {
        guard !hostsUnitTests else { return nil }
        return take()
    }

    private static let hostsUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
}
