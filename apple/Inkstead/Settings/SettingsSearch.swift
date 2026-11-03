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

    /// The entries for `query`, in the order of the settings.
    static func results(_ query: String, in entries: [SettingsEntry] = index) -> [SettingsEntry] {
        var seen = Set<String>()
        return entries.filter { e in
            matches(query, "\(e.title) \(e.place) \(e.synonyms)") && seen.insert(e.title).inserted
        }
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

/// The results of a settings search: the setting's name and where it is.
struct SettingsSearchResults: View {
    let query: String
    let open: (SettingsEntry) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let hits = SettingsSearch.results(query)
        if hits.isEmpty {
            Section {
                Text(verbatim: L10n.tr("No settings match “\(query.trimmingCharacters(in: .whitespaces))”."))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("settings.search.none")
            }
        } else {
            Section {
                ForEach(hits) { hit in
                    Button {
                        open(hit)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: hit.title)
                                .foregroundStyle(colors.onSurface)
                            if !hit.place.isEmpty {
                                Text(verbatim: hit.place)
                                    .font(.footnote)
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
                Text("Results")
            }
        }
    }
}
