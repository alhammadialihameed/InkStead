// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Where a settings search result leads: a row of the first page, which
/// the list scrolls to, or a page of its own.
enum SettingsTarget: Hashable {
    /// The group's page.
    case group
    /// A row on the group's page, scrolled to and marked for a moment.
    case row(String)
    /// A page opened on top of the group's page.
    case page(SettingsPage)
}

/// One thing Settings search finds: its name, the group it is in, and extra
/// words it answers to.
struct SettingsEntry: Identifiable, Hashable {
    let title: String
    let group: SettingsGroup
    let synonyms: String
    let target: SettingsTarget

    /// The group's name, shown above the name in the results.
    var place: String { group.title }
    var id: String { "\(title)|\(group.rawValue)" }
}

/// One result as the list shows it: the setting, the part of its name the
/// query matched, or else the other word it was found by.
struct SettingsHit: Identifiable {
    let entry: SettingsEntry
    let mark: Range<String.Index>?
    let synonym: String?

    var id: String { entry.id }
}

/// Settings search (UI-03 item 3), the same list as on Android and
/// HarmonyOS: every row of the first page, the pages, and the main settings
/// on them. Synonyms are translated, so "dark" finds Theme in English and
/// "donker" in Dutch.
enum SettingsSearch {
    /// Without case, accents or Arabic vowel marks.
    static func normalize(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// True when every word of `query` is somewhere in `text`.
    static func matches(_ query: String, _ text: String) -> Bool {
        let words = normalize(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return false }
        let hay = normalize(text)
        return words.allSatisfy { hay.contains($0) }
    }

    /// The entries for `query`, in the order of the settings, each name once.
    static func results(_ query: String, in entries: [SettingsEntry] = index) -> [SettingsEntry] {
        var seen = Set<String>()
        return entries.filter { e in
            matches(query, "\(e.title) \(e.place) \(e.synonyms)") && seen.insert(e.title).inserted
        }
    }

    /// The most results the list shows, as in the design (flow 8).
    static let maxHits = 8

    /// The results for `query` as the design shows them: names that start
    /// with it first, then names that hold it, then the ones found through
    /// another word; at most `maxHits`.
    static func hits(_ query: String, in entries: [SettingsEntry] = index) -> [SettingsHit] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        let words = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        let ranked = results(query, in: entries).map { entry -> (Int, SettingsHit) in
            let mark = mark(trimmed, in: entry.title) ?? words.lazy.compactMap { mark($0, in: entry.title) }.first
            let rank = mark.map { $0.lowerBound == entry.title.startIndex ? 0 : 1 } ?? 2
            let synonym = mark == nil ? synonymWord(words, in: "\(entry.synonyms), \(entry.place)") : nil
            return (rank, SettingsHit(entry: entry, mark: mark, synonym: synonym))
        }
        // A stable sort keeps the order of the settings within a rank.
        return ranked.enumerated()
            .sorted { ($0.element.0, $0.offset) < ($1.element.0, $1.offset) }
            .prefix(maxHits)
            .map(\.element.1)
    }

    /// Where `word` is in `title`, without case or accents.
    static func mark(_ word: String, in title: String) -> Range<String.Index>? {
        guard !word.isEmpty else { return nil }
        return title.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive])
    }

    /// The other word a result was found by, in lowercase as the prototype
    /// shows it: the first word in `text` that starts with a word of the
    /// query, or else holds one.
    static func synonymWord(_ words: [String], in text: String) -> String? {
        let candidates = text.lowercased()
            .components(separatedBy: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",،.()")))
            .filter { !$0.isEmpty }
        let query = words.map(normalize)
        return candidates.first { c in query.contains { normalize(c).hasPrefix($0) } }
            ?? candidates.first { c in query.contains { normalize(c).contains($0) } }
    }

    static var index: [SettingsEntry] {
        let synPen = L10n.tr("pencil, stylus, Apple Pencil, shapes, lasso, eraser, ruler, handwriting")
        let synNotes = L10n.tr("markdown, tasks, templates, daily notes, todo, calendar, slides, formulas")
        let synAudio = L10n.tr("recording, microphone, sound, voice, transcription, speech, AI, model")
        let synAbout = L10n.tr("version, license, licence, source code, core")
        let synDark = L10n.tr("dark, light, night, mode, colors, appearance")
        func entry(_ title: String, _ group: SettingsGroup, _ synonyms: String = "", _ target: SettingsTarget = .group) -> SettingsEntry {
            SettingsEntry(title: title, group: group, synonyms: synonyms, target: target)
        }
        return [
            entry(L10n.tr("Language"), .general, L10n.tr("language, English, Dutch, Arabic, Nederlands, العربية, translation"), .row("settings.language")),
            entry(L10n.tr("Library location"), .general, L10n.tr("folder, storage, files, where"), .page(.location)),
            entry(L10n.tr("Show the welcome again"), .general, L10n.tr("onboarding, first run, start, introduction"), .row("settings.welcome")),
            entry(L10n.tr("Theme"), .appearance, synDark, .row("settings.theme")),
            entry(L10n.tr("Pages in dark theme"), .appearance, synDark, .row("settings.darkPages")),
            entry(DL.tr("Eye comfort"), .appearance, L10n.tr("blue light, warm, night, filter, schedule"), .page(.eyeComfort)),
            entry(DL.tr("E-ink mode"), .appearance, L10n.tr("e-paper, epaper, kindle, boox, contrast, animations"), .row("settings.eink")),
            entry(SettingsGroup.pen.title, .pen, synPen),
            entry(CanvasL10n.tr("Hold for shape"), .pen),
            entry(CanvasL10n.tr("Scribble to erase"), .pen),
            entry(CanvasL10n.tr("Selection rule"), .pen),
            entry(CanvasL10n.tr("Ruler unit"), .pen),
            entry(CanvasL10n.tr("Double tap"), .pen, synPen),
            entry(CanvasL10n.tr("Squeeze"), .pen, synPen),
            entry(DL.tr("Toolbar"), .toolbar, L10n.tr("tools, buttons, pen tray, layout")),
            entry(L10n.tr("Keyboard shortcuts"), .gestures, L10n.tr("keys, hotkeys, command, keyboard")),
            entry(KL.tr("Notes and tasks"), .markdown, synNotes),
            entry(KL.tr("Formulas, diagrams and code"), .markdown),
            entry(KL.tr("Templates and daily notes"), .markdown),
            entry(KL.tr("Tasks and reminders"), .markdown),
            entry(KL.tr("todo.txt and calendar.txt"), .markdown),
            entry(KL.tr("Slides"), .markdown),
            entry(KL.tr("Quick capture"), .markdown),
            entry(L10n.tr("ePub theme"), .documents, L10n.tr("book, reading, sepia, night"), .row("settings.epubTheme")),
            entry(L10n.tr("Scroll instead of pages"), .documents, L10n.tr("book, page turn, swipe"), .row("settings.epubScroll")),
            entry(AudioL10n.tr("Audio"), .audio, synAudio),
            entry(AudioL10n.tr("Quality"), .audio),
            entry(AudioL10n.tr("Lead-in when you tap a stroke"), .audio),
            entry(AudioL10n.tr("Default speed"), .audio),
            entry(AIL10n.tr("Speech and AI"), .audio, synAudio, .page(.ai)),
            entry(SL.tr("Show scratch area"), .study, L10n.tr("flashcards, review, cards"), .row("settings.studyScratch")),
            entry(SL.tr("Show next interval on buttons"), .study, L10n.tr("flashcards, review, cards"), .row("settings.studyIntervals")),
            entry(L10n.tr("Sync and devices"), .sync,
                  L10n.tr("devices, pair, cloud, server, wifi, Google Drive, OneDrive, Dropbox, iCloud, recovery code")),
            entry(L10n.tr("Backup"), .backup, L10n.tr("webdav, nextcloud, export, restore, copy")),
            entry(EL.tr("App lock"), .privacy, L10n.tr("passcode, PIN, Face ID, fingerprint, password, biometrics"), .page(.appLock)),
            entry(EL.tr("Encrypted notes"), .privacy, L10n.tr("password, private, secret, encrypt"), .page(.encryption)),
            entry(CL.tr("Crash reports"), .privacy, L10n.tr("diagnostics, bugs, reports, privacy, errors"), .page(.crashReports)),
            entry(L10n.tr("Text size"), .accessibility, L10n.tr("font, bigger, smaller, zoom"), .row("settings.textSize")),
            entry(L10n.tr("Reduce motion"), .accessibility, L10n.tr("animation, movement"), .row("settings.reduceMotion")),
            entry(L10n.tr("About"), .about, synAbout),
            entry(L10n.tr("Version"), .about, synAbout),
        ]
    }
}

/// The results of a settings search, as in the design (flow 8): how many
/// there are, then per result where it is above its name, the part of the
/// name that matched marked, or the other word it was found by.
struct SettingsSearchResults: View {
    let query: String
    let open: (SettingsEntry) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let hits = SettingsSearch.hits(query)
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if hits.isEmpty {
            Text(SettingsSearchResults.nothingFound(colors: colors))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(Tokens.Spacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                .padding(.top, 10)
                .padding(.horizontal, 4)
                .accessibilityIdentifier("settings.search.none")
        } else {
            Text(verbatim: L10n.tr("\(hits.count) results for “\(trimmed)”"))
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(EdgeInsets(top: 2, leading: 4, bottom: 6, trailing: 4))
                .accessibilityIdentifier("settings.search.count")
            ForEach(hits) { hit in
                Button {
                    open(hit.entry)
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: hit.entry.place)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                        Text(SettingsSearchResults.title(hit))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                        if let synonym = hit.synonym {
                            Text(verbatim: L10n.tr("matches “\(synonym)”"))
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, Tokens.Spacing.s2)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("settings.search.hit")
            }
        }
    }

    /// The name with the matched part on the search highlight.
    static func title(_ hit: SettingsHit) -> AttributedString {
        var text = AttributedString(hit.entry.title)
        if let mark = hit.mark,
           let lower = AttributedString.Index(mark.lowerBound, within: text),
           let upper = AttributedString.Index(mark.upperBound, within: text) {
            text[lower..<upper].backgroundColor = Tokens.Ink.hlYellow.opacity(0.45)
        }
        return text
    }

    /// "Nothing found. Try another word, like dark, eraser or face id.", the
    /// three words in the primary text color.
    static func nothingFound(colors: Tokens.Color) -> AttributedString {
        let words = [L10n.tr("dark"), L10n.tr("eraser"), L10n.tr("face id")]
        var text = AttributedString(L10n.tr("Nothing found. Try another word, like \(words[0]), \(words[1]) or \(words[2])."))
        for word in words {
            if let range = text.range(of: word) {
                text[range].foregroundColor = colors.onSurface
                text[range].font = .subheadline.weight(.semibold)
            }
        }
        return text
    }
}
