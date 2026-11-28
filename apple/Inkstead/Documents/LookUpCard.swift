// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Look up (flow 4, P5; the look-up-card element): our card under the words, a popover on iPad and a medium sheet on
// iPhone. Define opens the system dictionary (it works offline); Search this book and My notes open the search panel
// with the words; Search the web asks first, then Safari opens with the person's own search engine. The inline
// meaning comes later.

struct LookUpTerm: Identifiable {
    let id = UUID()
    let text: String
}

/// The reader Look up was asked from (PDF or ePub). The reader's call site builds the card from the words alone, so the
/// selection bar leaves its model here just before.
@MainActor
enum LookUpSource {
    static weak var reader: (any ReaderSelectionHost)?
}

/// The Look up card for a word or phrase.
struct LookUpView: View {
    let term: String
    private let model: (any ReaderSelectionHost)?

    @State private var bookCount: Int?
    /// Whether the system dictionary knows the words (Define shows only then).
    @State private var hasDefinition = false
    @State private var showsDefinition = false
    @State private var askingWeb = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @MainActor
    init(term: String, model: (any ReaderSelectionHost)? = nil) {
        self.term = term
        self.model = model ?? LookUpSource.reader
    }

    private var word: String { ReaderLinks.lookUpWord(term) }

    var body: some View {
        ScrollView {
            InkLookUpCard(
                word: Text(verbatim: ReaderLinks.shortened(word)),
                text: Text("The dictionary works offline. The web asks first."),
                actions: actions,
                closeLabel: Text("Close"),
                onClose: { dismiss() }
            )
            .padding(Tokens.Spacing.s3)
        }
        .scrollBounceBehavior(.basedOnSize)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("\(model?.selectionIDPrefix ?? "pdf").lookUp")
        .presentationDetents([.medium, .large])
        .inkThemed()
        .sheet(isPresented: $showsDefinition) {
            SystemDictionaryView(term: word)
                .ignoresSafeArea()
        }
        .inkAlert(
            Text("Search the web for “\(ReaderLinks.shortened(word))”?"),
            isPresented: $askingWeb,
            message: Text("Safari opens with your search engine. Inkstead sends nothing else."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Open Safari")) {
                    if let url = ReaderLinks.webSearchURL(word) { openURL(url) }
                    dismiss()
                },
            ]
        )
        .task(id: term) {
            hasDefinition = UIReferenceLibraryViewController.dictionaryHasDefinition(forTerm: word)
            await countInBook()
        }
    }

    private var actions: [InkLookUpAction] {
        var list: [InkLookUpAction] = []
        if hasDefinition {
            list.append(InkLookUpAction("define", label: Text("Define")) { showsDefinition = true })
        }
        list.append(InkLookUpAction(
            "book", label: Text("Search this book"), detail: bookCount.map { Text(verbatim: L10n.number($0)) },
            isAvailable: model != nil
        ) { searchBook() })
        let notes = model?.notesMatching(word).count ?? 0
        list.append(InkLookUpAction(
            "notes", label: Text("My notes"), detail: Text(verbatim: L10n.number(notes)), isAvailable: model != nil && notes > 0
        ) { searchBook() })
        list.append(InkLookUpAction("web", label: Text("Search the web")) { askingWeb = true })
        return list
    }

    private func searchBook() {
        model?.searchBook(word)
        dismiss()
    }

    /// How often the words are in the book, read off the main thread.
    private func countInBook() async {
        guard let backend = model?.backend else { return }
        let query = ReaderShare.searchQuery(word)
        guard !query.isEmpty else { bookCount = 0; return }
        let found = await Task.detached(priority: .userInitiated) {
            (try? backend.search(query, limit: 500))?.count ?? 0
        }.value
        bookCount = found
    }
}

/// The system dictionary for a word or phrase (Define on the Look up card).
struct SystemDictionaryView: UIViewControllerRepresentable {
    let term: String

    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController {
        UIReferenceLibraryViewController(term: String(term.prefix(200)))
    }

    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}

/// Leaving the app from the reader: which links ask first, what the question shows, and the web search.
enum ReaderLinks {
    /// Web links ask before Safari opens (pdf-link-confirm); mail and other apps' links open as before.
    static func asksFirst(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    /// "en.wikipedia.org" in "Safari opens en.wikipedia.org."
    static func shownAddress(_ url: URL?) -> String {
        guard let url else { return "" }
        return url.host() ?? url.absoluteString
    }

    /// Safari with the person's own search engine, searching for the words.
    static func webSearchURL(_ text: String) -> URL? {
        let query = ReaderShare.searchQuery(text)
        guard !query.isEmpty else { return nil }
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        guard let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: "x-web-search://?" + encoded)
    }

    /// The words to look up: the selection on one line, without the punctuation a selection often takes along.
    static func lookUpWord(_ text: String) -> String {
        ReaderShare.searchQuery(text).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
    }

    /// A long selection as the card's title: the first 60 characters and "…".
    static func shortened(_ text: String, limit: Int = 60) -> String {
        text.count > limit ? String(text.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…" : text
    }

    /// A Pencil that moved more than 3 pt writes; less is a tap.
    static func isStroke(from start: CGPoint, to point: CGPoint) -> Bool {
        hypot(point.x - start.x, point.y - start.y) > 3
    }
}
