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
    private var threads: [String: [InkVoiceMessage]] = [:]
    private var generation = 0
    private(set) var recordings: [LumenRecording] = []
    private(set) var canCreate = false
    var drafts: [String: String] = [:]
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

    func openRecording(in path: String, messages: [InkVoiceMessage]) {
        generation += 1
        if !current.isEmpty { threads[current] = self.messages }
        threads[path] = messages
        VoicePlayer.shared.stop()
        current = path
        searchQuery = ""
        self.messages = messages
    }

    // MARK: Loading

    struct BrowserRow: Identifiable {
        let id: String
        let title: String
        let index: Int
        let message: InkVoiceMessage?
    }

    var browserRows: [BrowserRow] {
        let needle = trimmedSearchQuery
        return conversations.enumerated().compactMap { index, conversation in
            let title = conversation.isInbox ? SpeechL10n.tr("Inbox") : conversation.title
            let all = conversation.path == current ? messages : threads[conversation.path] ?? []
            let matches = Self.filter(messages: all, query: needle, conversationTitle: title, conversationPath: conversation.path)
            guard needle.isEmpty || !matches.isEmpty || title.localizedStandardContains(needle) else { return nil }
            return BrowserRow(id: conversation.path, title: title, index: index, message: matches.last)
        }
    }

    var matchingRecordings: [LumenRecording] {
        let needle = trimmedSearchQuery
        return recordings.filter { needle.isEmpty || $0.title.localizedStandardContains(needle) || $0.notebook.localizedStandardContains(needle) }
    }

    @MainActor
    func load(browse requested: Bool? = nil) async {
        let browse = requested ?? LumenVoice.isOn
        generation += 1
        let request = generation
        let library = library
        let backend = backend
        let wanted = current
        let snapshot = await Task.detached(priority: .userInitiated) {
            if !browse {
                let inbox = (try? library.voiceInbox()) ?? "Voice notes/Inbox.md"
                let list = (try? library.voiceConversations()) ?? []
                let path = list.contains { $0.path == wanted } ? wanted : inbox
                return (list, path, [path: (try? library.voiceMessages(conversation: path)) ?? []], true)
            }
            let privacy = LumenLibraryPrivacy(backend.encryptionInfo())
            let allowed = !privacy.hides("Voice notes")
            let list = allowed ? ((try? library.voiceConversations()) ?? []).filter {
                !privacy.hides($0.path)
            } : []
            let path = list.first { $0.path == wanted }?.path ?? list.first?.path ?? ""
            var threads: [String: [InkVoiceMessage]] = [:]
            for conversation in list {
                threads[conversation.path] = (try? library.voiceMessages(conversation: conversation.path)) ?? []
            }
            return (list, path, threads, allowed)
        }.value
        guard !Task.isCancelled, generation == request else { return }
        conversations = snapshot.0
        current = snapshot.1
        threads = snapshot.2
        messages = threads[current] ?? []
        canCreate = snapshot.3
        isLoaded = true
        for message in messages where transcripts[message.audioPath ?? ""] != nil {
            reloadTranscript(message)
        }
    }

    @MainActor
    func loadRecordings() async {
        let backend = backend
        let rows = await Task.detached(priority: .utility) {
            LumenRecording.read(backend, privacy: LumenLibraryPrivacy(backend.encryptionInfo()))
        }.value
        if !Task.isCancelled { recordings = rows }
    }

    /// The inbox conversation, where a recording from the library goes.
    @MainActor
    func selectInbox() async {
        let library = library
        let inbox = await Task.detached { (try? library.voiceInbox()) ?? "Voice notes/Inbox.md" }.value
        await select(inbox)
    }

    @MainActor
    func select(_ path: String) async {
        guard path != current else { return }
        VoicePlayer.shared.stop()
        if LumenVoice.isOn {
            guard let next = threads[path] else { return }
            generation += 1
            threads[current] = messages
            current = path
            messages = next
        } else {
            current = path
            await load()
        }
    }

    func reloadTranscript(_ message: InkVoiceMessage) {
        guard let audio = message.audioPath else { return }
        transcripts[audio] = (try? library.transcript(audioPath: audio, pauseMs: SpeechSettings.shared.pauseMs)) ?? nil
    }

    func fileURL(_ path: String?) -> URL? {
        path.flatMap { library.audioFileURL(for: $0) }
    }

    // MARK: Messages

    @MainActor
    func createConversation(_ title: String) async {
        do {
            let made = try library.createVoiceConversation(title: title)
            VoicePlayer.shared.stop()
            messages = []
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
