// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// DOC-16 (design f4-m12 "Save a web page", "Web page as a note", "Refresh from the web"): a web page kept as a
// Markdown note. The core fetches the page once, as an anonymous visitor (no cookies, no logins), keeps its readable
// part with its pictures and writes `source:`, `site:` and `saved:` at the top. "Save as PDF" stays DOC-12's.
//
// The page is fetched only on the person's own Save (or, for a link kept while offline, once the device is back
// online); never on the app's own initiative.

/// How a web page is kept: as a note or as a PDF.
enum WebSaveChoice: String, CaseIterable {
    case note, pdf

    static let rememberKey = "web.saveAs"
    static let alsoMarkdownKey = "web.alsoMarkdown"

    /// The choice kept with "Remember my choice"; nil when the sheet asks each time.
    static func remembered(_ defaults: UserDefaults = .standard) -> WebSaveChoice? {
        ProtectedSettings.string(rememberKey, in: defaults).flatMap(WebSaveChoice.init(rawValue:))
    }

    static func remember(_ choice: WebSaveChoice?, _ defaults: UserDefaults = .standard) {
        if let choice { defaults.set(choice.rawValue, forKey: rememberKey) } else { defaults.removeObject(forKey: rememberKey) }
    }

    /// Whether "Also save as a Markdown note" was kept alongside "Save as PDF".
    static func rememberedAlsoMarkdown(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: alsoMarkdownKey)
    }

    static func rememberAlsoMarkdown(_ value: Bool, _ defaults: UserDefaults = .standard) {
        if value {
            defaults.set(true, forKey: alsoMarkdownKey)
        } else {
            defaults.removeObject(forKey: alsoMarkdownKey)
        }
    }
}

/// The words and checks of a web note. Pure, for the tests.
enum WebNoteText {
    /// A note saved from the web: its properties name the page it came from.
    static func isWebNote(_ text: String) -> Bool {
        source(text).map { $0.hasPrefix("http://") || $0.hasPrefix("https://") || $0.contains(".") } ?? false
    }

    /// The `source:` property (the address without its scheme in the design: `en.wikipedia.org/wiki/Pendulum`).
    static func source(_ text: String) -> String? { property("source", in: text) }

    /// The `saved:` property, as the core wrote it (`2026-11-16`).
    static func saved(_ text: String) -> String? { property("saved", in: text) }

    private static func property(_ name: String, in text: String) -> String? {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" || trimmed == "..." { return nil }
            guard trimmed.hasPrefix(name + ":") else { continue }
            let value = trimmed.dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces)
            return value.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
        }
        return nil
    }

    /// One paragraph that differs, from the core's merge: what the note had and what the page has now (either can
    /// be empty: added or removed).
    struct Change: Equatable {
        var removed: String
        var added: String
    }

    /// The paragraphs that differ but aren't listed: the core lists at most 100 ("And 20 more paragraphs.").
    static func unlisted(differ: Int, listed: Int) -> Int {
        max(0, differ - listed)
    }

    /// Why saving as a note failed: the core's errors start with `no-readable-part` or `network:`.
    enum Failure: Equatable {
        /// Mostly script or pictures: offer Save as PDF.
        case noReadablePart
        /// No connection: the link is kept and saved once online.
        case offline
        case other(String)
    }

    static func failure(_ message: String) -> Failure {
        if message.contains("no-readable-part") { return .noReadablePart }
        if message.contains("network") { return .offline }
        return .other(message)
    }

    /// The address as the design shows it: no scheme, no `www.`.
    static func shown(_ address: String) -> String {
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["https://", "http://"] where text.lowercased().hasPrefix(prefix) { text = String(text.dropFirst(prefix.count)) }
        if text.lowercased().hasPrefix("www.") { text = String(text.dropFirst(4)) }
        return text
    }
}

/// Saving and refreshing through the core, off the main thread.
enum WebNoteSaver {
    /// Save as note: the readable part as a Markdown note in `folder` (or the Web folder when nil). Blocking work runs detached.
    static func save(_ address: String, into folder: String? = nil, backend: LibraryBackend) async throws -> LibraryEntry {
        guard let url = DocumentImporter.normalizedURL(address), let documents = backend.documents else {
            throw DocumentImportError.invalidAddress
        }
        let urlString = url.absoluteString
        return try await Task.detached(priority: .userInitiated) {
            let destination: String
            if let folder {
                destination = folder
            } else {
                destination = try DocumentImporter.webFolder(in: backend)
            }
            let saved = try documents.saveWebNote(url: urlString, into: destination)
            return try backend.item(saved.path)
        }.value
    }

    /// No connection: keeps the link to save once the device is online again.
    static func keepForLater(_ address: String, into folder: String? = nil, backend: LibraryBackend) async throws {
        guard let url = DocumentImporter.normalizedURL(address), let documents = backend.documents else { return }
        let urlString = url.absoluteString
        try await Task.detached(priority: .utility) {
            let destination: String
            if let folder {
                destination = folder
            } else {
                destination = try DocumentImporter.webFolder(in: backend)
            }
            try documents.queueWebPage(url: urlString, into: destination)
        }.value
    }

    /// Back online: saves the links kept while offline (the person asked for each one). Returns how many were saved.
    static func savePending(backend: LibraryBackend) async -> Int {
        guard let documents = backend.documents else { return 0 }
        return await Task.detached(priority: .utility) {
            ((try? documents.savePendingWebPages()) ?? []).count
        }.value
    }

    /// "Refresh from the web": the note's text with the page's changes merged in, to show before applying.
    static func merged(_ path: String, backend: LibraryBackend) async throws -> WebNoteMerge {
        guard let documents = backend.documents else { throw DocumentImportError.invalidAddress }
        return try await Task.detached(priority: .userInitiated) {
            try documents.mergeWebNote(path)
        }.value
    }
}

/// Under a web note (`f4-m12` "Web page as a note"): "Refresh from the web" and how the page was kept.
struct WebNoteRefreshBar: View {
    let refreshing: Bool
    let onRefresh: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // At the accessibility sizes the button and the line stack, so neither is squeezed.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            InkButton(Text("Refresh from the web"), variant: .secondary, action: onRefresh)
                .disabled(refreshing)
                .accessibilityIdentifier("web.refresh")
            if refreshing { ProgressView() }
            Text("Saved as text from the page; menus and ads left out.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
    }
}

/// "The page changed" (`f4-m12` "Refresh from the web"): what differs, Keep mine or Update the note.
struct WebNoteChangesSheet: View {
    let savedOn: String?
    /// "N paragraphs differ", as the core counted them.
    let count: Int
    let changes: [WebNoteText.Change]
    let onKeep: () -> Void
    let onUpdate: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
                    Text(verbatim: summary)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                    ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            if !change.removed.isEmpty {
                                Text(verbatim: "− " + change.removed)
                                    .foregroundStyle(colors.danger)
                                    .accessibilityLabel(Text(verbatim: L10n.tr("Saved:") + " " + change.removed))
                            }
                            if !change.added.isEmpty {
                                Text(verbatim: "+ " + change.added)
                                    .foregroundStyle(colors.success)
                                    .accessibilityLabel(Text(verbatim: L10n.tr("Now:") + " " + change.added))
                            }
                        }
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    // The core lists at most 100; the rest are counted.
                    let more = WebNoteText.unlisted(differ: count, listed: changes.count)
                    if more > 0 {
                        Text(verbatim: L10n.tr("And \(more) more paragraphs."))
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .accessibilityIdentifier("web.changes.more")
                    }
                    Text("Your highlights and handwriting stay where they are. The old text stays in version history.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Tokens.Spacing.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(colors.surface)
            .navigationTitle(Text("The page changed"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Keep mine", action: onKeep)
                        .accessibilityIdentifier("web.keepMine")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Update the note", action: onUpdate)
                        .accessibilityIdentifier("web.updateNote")
                }
            }
        }
        .accessibilityIdentifier("web.changes")
        .presentationDetents([.medium, .large])
        .inkThemed()
    }

    private var summary: String {
        if let savedOn {
            return L10n.tr("\(count) paragraphs differ from what you saved on \(savedOn).")
        }
        return L10n.tr("\(count) paragraphs differ from what you saved.")
    }
}
