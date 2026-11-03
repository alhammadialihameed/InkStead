// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Where a settings search result leads: a row of the first page, which
/// the list scrolls to, or a page of its own.
enum SettingsTarget: Hashable {
    case row(String)
    case page(SettingsPage)
}

/// One thing Settings search finds: its name, where it is, and extra words
/// it answers to.
struct SettingsEntry: Identifiable, Hashable {
    let title: String
    let place: String
    let synonyms: String
    let target: SettingsTarget

    var id: String { "\(title)|\(place)" }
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
        let general = L10n.tr("General"), appearance = L10n.tr("Appearance"), device = DL.tr("This device")
        let pen = CanvasL10n.tr("Pen and canvas"), notes = KL.tr("Notes and tasks"), audio = AudioL10n.tr("Audio")
        let ai = AIL10n.tr("Speech and AI"), sync = L10n.tr("Sync and devices"), privacy = L10n.tr("Privacy")
        let about = L10n.tr("About")
        let synPen = L10n.tr("pencil, stylus, Apple Pencil, shapes, lasso, eraser, ruler, handwriting")
        let synNotes = L10n.tr("markdown, tasks, templates, daily notes, todo, calendar, slides, formulas")
        let synAudio = L10n.tr("recording, microphone, sound, voice, transcription, speech, AI, model")
        let synAbout = L10n.tr("version, license, licence, source code, core")
        return [
            SettingsEntry(title: L10n.tr("Language"), place: general,
                          synonyms: L10n.tr("language, English, Dutch, Arabic, Nederlands, العربية, translation"), target: .row("settings.language")),
            SettingsEntry(title: L10n.tr("Show the welcome again"), place: general,
                          synonyms: L10n.tr("onboarding, first run, start, introduction"), target: .row("settings.welcome")),
            SettingsEntry(title: L10n.tr("Theme"), place: appearance,
                          synonyms: L10n.tr("dark, light, night, mode, colors, appearance"), target: .row("settings.theme")),
            SettingsEntry(title: L10n.tr("Pages in dark theme"), place: appearance,
                          synonyms: L10n.tr("dark, light, night, mode, colors, appearance"), target: .row("settings.darkPages")),
            SettingsEntry(title: DL.tr("Eye comfort"), place: appearance,
                          synonyms: L10n.tr("blue light, warm, night, filter, schedule"), target: .page(.eyeComfort)),
            SettingsEntry(title: DL.tr("Toolbar"), place: device,
                          synonyms: L10n.tr("tools, buttons, pen tray, layout"), target: .page(.toolbar)),
            SettingsEntry(title: DL.tr("E-ink mode"), place: device,
                          synonyms: L10n.tr("e-paper, epaper, kindle, boox, contrast, animations"), target: .row("settings.eink")),
            SettingsEntry(title: pen, place: "", synonyms: synPen, target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Hold for shape"), place: pen, synonyms: "", target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Scribble to erase"), place: pen, synonyms: "", target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Selection rule"), place: pen, synonyms: "", target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Ruler unit"), place: pen, synonyms: "", target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Double tap"), place: pen, synonyms: synPen, target: .page(.canvas)),
            SettingsEntry(title: CanvasL10n.tr("Squeeze"), place: pen, synonyms: synPen, target: .page(.canvas)),
            SettingsEntry(title: notes, place: "", synonyms: synNotes, target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("Formulas, diagrams and code"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("Templates and daily notes"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("Tasks and reminders"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("todo.txt and calendar.txt"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("Slides"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: KL.tr("Quick capture"), place: notes, synonyms: "", target: .row("settings.knowledge")),
            SettingsEntry(title: audio, place: "", synonyms: synAudio, target: .page(.audio)),
            SettingsEntry(title: AudioL10n.tr("Quality"), place: audio, synonyms: "", target: .page(.audio)),
            SettingsEntry(title: AudioL10n.tr("Lead-in when you tap a stroke"), place: audio, synonyms: "", target: .page(.audio)),
            SettingsEntry(title: AudioL10n.tr("Default speed"), place: audio, synonyms: "", target: .page(.audio)),
            SettingsEntry(title: ai, place: "", synonyms: synAudio, target: .page(.ai)),
            SettingsEntry(title: sync, place: "",
                          synonyms: L10n.tr("devices, pair, cloud, server, wifi, Google Drive, OneDrive, Dropbox, iCloud, recovery code"),
                          target: .page(.sync)),
            SettingsEntry(title: L10n.tr("Library location"), place: sync,
                          synonyms: L10n.tr("folder, storage, files, where"), target: .page(.location)),
            SettingsEntry(title: L10n.tr("Backup"), place: sync,
                          synonyms: L10n.tr("webdav, nextcloud, export, restore, copy"), target: .page(.backup)),
            SettingsEntry(title: EL.tr("Encrypted notes"), place: privacy,
                          synonyms: L10n.tr("password, private, secret, encrypt"), target: .page(.encryption)),
            SettingsEntry(title: EL.tr("App lock"), place: privacy,
                          synonyms: L10n.tr("passcode, PIN, Face ID, fingerprint, password, biometrics"), target: .page(.appLock)),
            SettingsEntry(title: CL.tr("Crash reports"), place: privacy,
                          synonyms: L10n.tr("diagnostics, bugs, reports, privacy, errors"), target: .page(.crashReports)),
            SettingsEntry(title: about, place: "", synonyms: synAbout, target: .page(.about)),
            SettingsEntry(title: L10n.tr("Version"), place: about, synonyms: synAbout, target: .page(.about)),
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
            Section {
                Text(SettingsSearchResults.nothingFound(colors: colors))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("settings.search.none")
            }
        } else {
            Section {
                ForEach(hits) { hit in
                    Button {
                        open(hit.entry)
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            if !hit.entry.place.isEmpty {
                                Text(verbatim: hit.entry.place)
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                            Text(SettingsSearchResults.title(hit))
                                .fontWeight(.medium)
                                .foregroundStyle(colors.onSurface)
                            if let synonym = hit.synonym {
                                Text(verbatim: L10n.tr("matches “\(synonym)”"))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.search.hit")
                }
            } header: {
                Text(verbatim: L10n.tr("\(hits.count) results for “\(trimmed)”"))
                    .font(.caption.weight(.semibold))
                    .textCase(nil)
                    .accessibilityIdentifier("settings.search.count")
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
