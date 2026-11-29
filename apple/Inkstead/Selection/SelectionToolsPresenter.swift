// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
#if canImport(Translation)
import Translation
#endif

// Look up, Translate and Search the web from a selection (UI-28, f3-m12 "Text selection: translate"): what a
// selection's menu asks for, shown over the editor that asked. Look up shows the system dictionary; Translate shows
// the system's translation on the device, with Replace only where the text is the person's own; Search the web asks
// first, as in the readers, then opens the person's browser and search engine.
//
// Privacy: the dictionary and the translation run on the device. Search the web hands only the selected text to the
// person's own browser, and only after they said yes.

/// One of the three, asked from a selection.
struct SelectionToolCall: Identifiable {
    enum Tool: Equatable {
        case lookUp
        case translate
        case searchWeb
    }

    let id = UUID()
    let tool: Tool
    /// The selected text, as the menu read it.
    let text: String
    /// Puts a translation in place of the selection; nil where the text isn't the person's own (handwriting,
    /// PDF and ePub).
    var replace: ((String) -> Void)?

    /// The text handed to the system: one line, white space collapsed, at most `max` characters cut at a word (the
    /// core's `clean_text`).
    static func clean(_ text: String, max: Int) -> String {
        let one = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard one.count > max else { return one }
        let cut = String(one.prefix(max))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > max / 2 {
            return String(cut[..<space])
        }
        return cut
    }

    /// Longest text handed to a search engine and to a translator (the core's MAX_SEARCH and MAX_TRANSLATE).
    static let maxSearch = 300
    static let maxTranslate = 5000
}

extension View {
    /// Shows the Look up, Translate or Search the web `call` asks for, and clears it when done.
    func selectionTools(_ call: Binding<SelectionToolCall?>) -> some View {
        modifier(SelectionToolsPresenter(call: call))
    }
}

private struct SelectionToolsPresenter: ViewModifier {
    @Binding var call: SelectionToolCall?
    @Environment(\.openURL) private var openURL

    private func showing(_ tool: SelectionToolCall.Tool) -> Binding<Bool> {
        Binding(get: { call?.tool == tool }, set: { if !$0, call?.tool == tool { call = nil } })
    }

    private var lookUpTerm: Binding<SelectionTerm?> {
        Binding(
            get: { call.flatMap { $0.tool == .lookUp ? SelectionTerm(text: ReaderLinks.lookUpWord($0.text)) : nil } },
            set: { if $0 == nil, call?.tool == .lookUp { call = nil } }
        )
    }

    private var webText: String { SelectionToolCall.clean(call?.text ?? "", max: SelectionToolCall.maxSearch) }

    func body(content: Content) -> some View {
        translating(content)
            .sheet(item: lookUpTerm) { term in
                SystemDictionaryView(term: term.text)
                    .ignoresSafeArea()
            }
            .inkAlert(
                Text("Search the web for “\(ReaderLinks.shortened(webText))”?"),
                isPresented: showing(.searchWeb),
                message: Text("Safari opens with your search engine. Inkstead sends nothing else."),
                actions: [
                    InkAlertAction(Text("Cancel"), role: .cancel),
                    InkAlertAction(Text("Open Safari")) { [webText] in
                        if let url = SelectionActions.webSearchURL(webText) { openURL(url) }
                    },
                ]
            )
    }

    @ViewBuilder
    private func translating(_ content: Content) -> some View {
        #if canImport(Translation)
        content.translationPresentation(
            isPresented: showing(.translate),
            text: SelectionToolCall.clean(call?.text ?? "", max: SelectionToolCall.maxTranslate),
            replacementAction: call?.tool == .translate ? call?.replace : nil
        )
        #else
        content
        #endif
    }
}

/// The words Look up shows the dictionary for.
private struct SelectionTerm: Identifiable {
    let text: String
    var id: String { text }
}

/// The text view menus (Markdown, text boxes): the system's own Look Up and Translate stay, and its web search is
/// replaced by ours, which asks first (UI-28).
enum SelectionEditMenu {
    /// `suggested` without the system's web search, with "Search the web" at the end when there is text.
    @MainActor
    static func menu(_ suggested: [UIMenuElement], selected: String, onSearchWeb: @escaping @MainActor (String) -> Void) -> UIMenu {
        var items = withoutWebSearch(suggested)
        let text = SelectionToolCall.clean(selected, max: SelectionToolCall.maxSearch)
        if text.contains(where: { $0.isLetter || $0.isNumber }) {
            items.append(UIAction(title: L10n.tr("Search the web"), image: UIImage(systemName: "magnifyingglass")) { _ in
                onSearchWeb(text)
            })
        }
        return UIMenu(children: items)
    }

    /// The menu without the system's own web search, at any depth.
    static func withoutWebSearch(_ elements: [UIMenuElement]) -> [UIMenuElement] {
        elements.compactMap { element in
            if let command = element as? UICommand, isWebSearch(command.action) { return nil }
            if let menu = element as? UIMenu { return menu.replacingChildren(withoutWebSearch(menu.children)) }
            return element
        }
    }

    static func isWebSearch(_ action: Selector) -> Bool {
        NSStringFromSelector(action).lowercased().contains("searchweb")
    }
}
