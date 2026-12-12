// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import UIKit

/// The state behind the voice notes screen (AUD-07): the conversations, the
/// messages of the open one and the transcripts loaded for playback.
@Observable
final class VoiceNotesModel {
    private(set) var conversations: [InkVoiceConversation] = []
    private(set) var current = ""
    private(set) var messages: [InkVoiceMessage] = []
    /// Transcripts with word times, by audio path, loaded on play.
    private(set) var transcripts: [String: InkTranscript] = [:]
    private(set) var isLoaded = false
    var searchQuery = ""
    var notice: String?

    var trimmedSearchQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @ObservationIgnored let library: SpeechLibraryBackend
    @ObservationIgnored let backend: LibraryBackend

    init?(backend: LibraryBackend?) {
        guard let backend, let library = backend as? SpeechLibraryBackend else { return nil }
        self.backend = backend
        self.library = library
    }

    var currentConversation: InkVoiceConversation? {
        conversations.first { $0.path == current }
    }

    private var recordingGeneration = 0

    func openRecording(in path: String, messages: [InkVoiceMessage]) {
        recordingGeneration += 1
        VoicePlayer.shared.stop()
        current = path
        searchQuery = ""
        self.messages = messages
    }

    // MARK: Loading

    func load() async {
        let library = library
        let wanted = current
        let generation = recordingGeneration
        let (list, path, items) = await Task.detached(priority: .userInitiated) { () -> ([InkVoiceConversation], String, [InkVoiceMessage]) in
            let inbox = (try? library.voiceInbox()) ?? "Voice notes/Inbox.md"
            let list = (try? library.voiceConversations()) ?? []
            let path = list.contains { $0.path == wanted } ? wanted : inbox
            return (list, path, (try? library.voiceMessages(conversation: path)) ?? [])
        }.value
        guard generation == recordingGeneration else { return }
        conversations = list
        current = path
        messages = items
        isLoaded = true
        for message in items where transcripts[message.audioPath ?? ""] != nil {
            reloadTranscript(message)
        }
    }

    /// The inbox conversation, where a recording from the library goes.
    func selectInbox() async {
        let library = library
        let inbox = await Task.detached { (try? library.voiceInbox()) ?? "Voice notes/Inbox.md" }.value
        await select(inbox)
    }

    func select(_ path: String) async {
        guard path != current else { return }
        current = path
        VoicePlayer.shared.stop()
        await load()
    }

    func reloadTranscript(_ message: InkVoiceMessage) {
        guard let audio = message.audioPath else { return }
        transcripts[audio] = (try? library.transcript(audioPath: audio, pauseMs: SpeechSettings.shared.pauseMs)) ?? nil
    }

    func fileURL(_ path: String?) -> URL? {
        path.flatMap { library.audioFileURL(for: $0) }
    }

    // MARK: Messages

    func createConversation(_ title: String) async {
        do {
            let made = try library.createVoiceConversation(title: title)
            current = made.path
            await load()
        } catch {
            notice = error.userMessage
        }
    }

    func addText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            messages.append(try library.addVoiceText(conversation: current, text: trimmed))
        } catch {
            notice = error.userMessage
        }
    }

    func addPhoto(_ data: Data, ext: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("voice-photo-\(UUID().uuidString).\(ext)")
        do {
            try data.write(to: url)
            defer { try? FileManager.default.removeItem(at: url) }
            messages.append(try library.addVoicePhoto(conversation: current, sourcePath: url.path, caption: ""))
        } catch {
            notice = error.userMessage
        }
    }

    /// A voice note was sent: show it at once.
    func appendSent(_ message: InkVoiceMessage) {
        guard !messages.contains(where: { $0.id == message.id }) else { return }
        messages.append(message)
    }

    func edit(_ message: InkVoiceMessage, text: String) {
        do {
            let edited = try library.editVoiceMessage(conversation: current, id: message.id, text: text)
            if let i = messages.firstIndex(where: { $0.id == message.id }) { messages[i] = edited }
            reloadTranscript(edited)
        } catch {
            notice = error.userMessage
        }
    }

    func delete(_ message: InkVoiceMessage) {
        do {
            if VoicePlayer.shared.messageID == message.id { VoicePlayer.shared.stop() }
            try library.deleteVoiceMessage(conversation: current, id: message.id)
            messages.removeAll { $0.id == message.id }
        } catch {
            notice = error.userMessage
        }
    }

    func transcribeAgain(_ message: InkVoiceMessage, language: String? = nil, model: String? = nil) {
        guard let audio = message.audioPath else { return }
        var options = SpeechSettings.shared.jobOptions(again: true)
        if let language { options.lang = language }
        if let model { options.model = model }
        SpeechQueue.shared.queue(audioPath: audio, options: options, user: true)
        if let i = messages.firstIndex(where: { $0.id == message.id }) { messages[i].transcript = .queued }
    }

    /// "Move to note": returns the note's path.
    func move(_ message: InkVoiceMessage, to notePath: String?, newTitle: String) -> String? {
        do {
            if VoicePlayer.shared.messageID == message.id { VoicePlayer.shared.stop() }
            let path = try library.moveVoiceMessage(conversation: current, id: message.id, notePath: notePath, newTitle: newTitle)
            messages.removeAll { $0.id == message.id }
            return path
        } catch {
            notice = error.userMessage
            return nil
        }
    }

    /// "Make task": a line in todo.txt (see 06-study-and-tasks.md).
    func makeTask(_ message: InkVoiceMessage) -> Bool {
        let text = message.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, let knowledge = backend as? KnowledgeBackend else { return false }
        do {
            try knowledge.todoAdd("todo.txt", text: text)
            return true
        } catch {
            notice = error.userMessage
            return false
        }
    }

    /// Markdown notes to move a message into, newest first.
    func recentNotes() -> [LibraryEntry] {
        ((try? backend.recent(limit: 30)) ?? []).filter { $0.kind == .note && !$0.path.hasPrefix("Voice notes/") }
    }

    // MARK: Days

    /// The messages filtered by `searchQuery` across transcript text, date, conversation title, and folder.
    var filteredMessages: [InkVoiceMessage] {
        let title = currentConversation.map { $0.isInbox ? SpeechL10n.tr("Inbox") : $0.title } ?? ""
        return Self.filter(
            messages: messages,
            query: searchQuery,
            conversationTitle: title,
            conversationPath: current
        )
    }

    /// Pure voice-note search filter: matches transcript/body text, localized date/day label,
    /// conversation title, and folder path.
    static func filter(
        messages: [InkVoiceMessage],
        query: String,
        conversationTitle: String,
        conversationPath: String,
        now: Date = Date()
    ) -> [InkVoiceMessage] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return messages }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if conversationTitle.range(of: needle, options: options) != nil
            || conversationPath.range(of: needle, options: options) != nil {
            return messages
        }
        let calendar = Calendar.current
        let isoFormatter = DateFormatter()
        isoFormatter.calendar = calendar
        isoFormatter.locale = Locale(identifier: "en_US_POSIX")
        isoFormatter.dateFormat = "yyyy-MM-dd"
        let displayFormatter = DateFormatter()
        displayFormatter.locale = AppSettings.shared.locale
        displayFormatter.dateStyle = .medium
        displayFormatter.timeStyle = .none
        return messages.filter { message in
            if message.text.range(of: needle, options: options) != nil { return true }
            let day = calendar.startOfDay(for: message.date)
            if dayTitle(day, now: now).range(of: needle, options: options) != nil { return true }
            if isoFormatter.string(from: message.date).range(of: needle, options: options) != nil { return true }
            if displayFormatter.string(from: message.date).range(of: needle, options: options) != nil { return true }
            return false
        }
    }

    /// The messages grouped by local day, oldest first.
    var days: [(day: Date, messages: [InkVoiceMessage])] {
        Self.groupedByDay(messages)
    }

    /// The search-filtered messages grouped by local day, oldest first.
    var filteredDays: [(day: Date, messages: [InkVoiceMessage])] {
        Self.groupedByDay(filteredMessages)
    }

    private static func groupedByDay(_ list: [InkVoiceMessage]) -> [(day: Date, messages: [InkVoiceMessage])] {
        let calendar = Calendar.current
        var out: [(day: Date, messages: [InkVoiceMessage])] = []
        for message in list.sorted(by: { $0.atMs < $1.atMs }) {
            let day = calendar.startOfDay(for: message.date)
            if out.last?.day == day {
                out[out.count - 1].messages.append(message)
            } else {
                out.append((day, [message]))
            }
        }
        return out
    }

    static func dayTitle(_ day: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        if calendar.isDate(day, inSameDayAs: now) { return SpeechL10n.tr("Today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) {
            return SpeechL10n.tr("Yesterday")
        }
        let formatter = DateFormatter()
        formatter.locale = AppSettings.shared.locale
        formatter.setLocalizedDateFormatFromTemplate(calendar.isDate(day, equalTo: now, toGranularity: .year) ? "EEEEMMMMd" : "yMMMMd")
        return formatter.string(from: day)
    }

    static func time(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = AppSettings.shared.locale
        formatter.setLocalizedDateFormatFromTemplate("HHmm")
        return formatter.string(from: date)
    }
}
