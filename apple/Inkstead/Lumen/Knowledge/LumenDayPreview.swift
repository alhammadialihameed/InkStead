// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

struct LumenDay {
    enum Note: Equatable {
        case locked, missing, available(String, String)

        init(locked: Bool, path: String?, excerpt: String) {
            if locked { self = .locked }
            else if let path { self = .available(path, excerpt) }
            else { self = .missing }
        }
    }

    let note: Note
    let tasks, events: Int
    let agenda: [AgendaEntry]

    /// Calendar text can already include the time that the agenda returns separately.
    static func separateTime(_ entry: AgendaEntry) -> String? {
        guard let start = entry.start, !entry.title.hasPrefix(start) else { return nil }
        return start
    }

    static func read(_ backend: LibraryBackend, date: String) throws -> Self {
        #if canImport(InksteadCore)
        if let core = backend as? CoreLibraryBackend {
            let day = try core.library.dayPreview(date: date)
            return Self(note: Note(locked: day.locked, path: day.notePath, excerpt: day.excerpt),
                        tasks: Int(day.tasks), events: Int(day.events), agenda: day.agenda.map {
                AgendaEntry(date: $0.date, start: $0.start, end: $0.end, title: $0.title,
                            source: $0.source, path: $0.path, line: Int($0.line))
            })
        }
        #endif
        throw LumenReadError.unavailable
    }
}

struct LumenDaySummary: View {
    let day: LumenDay
    var showsAgenda = true
    @Environment(\.inkColors) private var colors
    private let tr = LumenKnowledgeStrings.tr

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            switch day.note {
            case .locked: Label(tr("Daily note locked"), systemImage: "lock")
            case .missing: EmptyView()
            case .available(_, let excerpt):
                if !excerpt.isEmpty {
                    Text(verbatim: excerpt).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("knowledge.excerpt")
                }
            }
            Text(verbatim: tr("Tasks: \(L10n.number(day.tasks)) · Events: \(L10n.number(day.events))"))
                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                .accessibilityIdentifier("knowledge.counts")
            if showsAgenda {
                ForEach(Array(day.agenda.enumerated()), id: \.offset) { _, entry in
                    HStack(alignment: .firstTextBaseline) {
                        if let start = LumenDay.separateTime(entry) { Text(verbatim: start).monospacedDigit() }
                        Text(verbatim: entry.title)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Only a deliberate tap can invoke dailyNote, which may create a file.
struct LumenDailyAction: View {
    let date: String
    let note: LumenDay.Note
    let primary: Bool
    let identifier: String
    @State private var opening = false
    @State private var failure: String?
    @Environment(LibraryStore.self) private var store

    var body: some View {
        if note != .locked {
            VStack(alignment: .leading) {
                InkButton(variant: primary ? .primary : .quiet) { opening = true } label: {
                    if note == .missing {
                        Label(LumenKnowledgeStrings.tr("Create daily note"), systemImage: "plus")
                    } else {
                        Text(verbatim: DayWords.tr("Open daily note"))
                    }
                }
                .disabled(opening)
                .accessibilityIdentifier(identifier)
                if let failure { Text(verbatim: failure).font(.footnote) }
            }
            .task(id: opening) {
                guard opening, !Task.isCancelled, let backend = store.backend else { return }
                defer { opening = false }
                let access = LumenAccess(store)
                guard !access.locked else { return }
                let day = date, target = note
                do {
                    let entry = try await Task.detached {
                        if case .available(let path, _) = target { return try backend.item(path) }
                        guard let knowledge = backend.knowledge else { throw LumenReadError.unavailable }
                        return try knowledge.dailyNote(date: day)
                    }.value
                    guard !Task.isCancelled, access == LumenAccess(store) else { return }
                    if target == .missing { store.changed() }
                    store.open(entry, from: TaskDates.display(day))
                } catch {
                    if !Task.isCancelled, access == LumenAccess(store) { failure = error.userMessage }
                }
            }
        }
    }
}

#if DEBUG
extension LumenDay {
    static func seedPreview(_ backend: LibraryBackend) {
        guard TestSwitches.has("-demo.dayPreview"), TestSwitches.has("-library.reset"),
              let knowledge = backend.knowledge else { return }
        let date = String(DayString.today.prefix(8)) + "08"
        let arabic = AppSettings.shared.locale.language.languageCode?.identifier == "ar"
        do {
            guard try read(backend, date: date).note == .missing else { return }
            let entry = try knowledge.dailyNote(date: date)
            let note = try backend.openNote(entry.path)
            try note.setText(arabic ? "قارنّا زمن اهتزاز البندول عند ثلاثة أطوال مختلفة." : "We compared the period of the pendulum at three different lengths.")
            try note.save()
            try knowledge.calendarAdd("calendar.txt", date: date, text: arabic ? "09:00 مختبر الفيزياء" : "09:00 Physics lab")
        } catch {
            // The UI test checks that the sample is present.
        }
    }
}
#endif
