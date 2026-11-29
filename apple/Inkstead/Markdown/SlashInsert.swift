// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// "/" at the start of a line opens Insert at the caret (flow 3, Ali's M9), in Simple and in
// Advanced's Source view. The popover holds the Insert menu's blocks in its order
// (InsertBlockMenu.items), filtered by what follows the "/". Return or a tap inserts the block
// in place of the "/query"; Escape, a space, or deleting the "/" closes it; the arrow keys
// move the choice.

/// The "/query" before the caret: where the "/" is and what was typed after it.
struct SlashQuery: Equatable {
    /// The UTF-16 offset of the "/".
    let start: Int
    let query: String

    /// The "/query" text, which an insert replaces.
    var range: NSRange { NSRange(location: start, length: 1 + (query as NSString).length) }
}

enum SlashTrigger {
    /// The "/query" ending at `caret`, when the line before it is only whitespace, a "/", and a
    /// word without spaces; nil otherwise.
    static func query(in text: NSString, caret: Int) -> SlashQuery? {
        guard caret > 0, caret <= text.length else { return nil }
        let line = MarkdownText.lineRange(in: text, at: caret)
        guard caret >= line.location else { return nil }
        let before = text.substring(with: NSRange(location: line.location, length: caret - line.location))
        let typed = before.drop { $0 == " " || $0 == "\t" }
        guard typed.hasPrefix("/") else { return nil }
        let query = String(typed.dropFirst())
        guard !query.contains(where: { $0.isWhitespace || $0 == "/" }) else { return nil }
        return SlashQuery(start: caret - String(typed).utf16.count, query: query)
    }

    /// The items whose title (or id) holds `query`, in their order; all of them for an empty query.
    static func filter(_ items: [InsertBlockItem], query: String,
                       title: (InsertBlockItem) -> String = { $0.localizedTitle }) -> [InsertBlockItem] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return items }
        return items.filter { item in
            title(item).range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || item.title.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                || item.id.hasPrefix(q.lowercased())
        }
    }
}

/// The popover's list: the blocks that match, the chosen one marked.
struct SlashInsertPopover: View {
    let model: MarkdownEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        let items = model.slashItems
        VStack(alignment: .leading, spacing: 2) {
            if items.isEmpty {
                Text(k: "No blocks match")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(Tokens.Spacing.s3)
            }
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let chosen = index == model.slashSelected
                InkTapArea {
                    model.insertSlashItem(item)
                } label: {
                    Label {
                        Text(verbatim: item.localizedTitle)
                    } icon: {
                        Image(systemName: item.systemImage)
                    }
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(chosen ? LinkSuggestionsTokens.readyFill(colors) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier("markdown.slash.\(item.id)")
            }
        }
        .padding(6)
        .frame(minWidth: 240, idealWidth: 280, maxWidth: 320)
        .fixedSize(horizontal: false, vertical: true)
        .background(colors.surfaceRaised)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(k: "Insert"))
        .accessibilityIdentifier("markdown.slash")
        .onAppear {
            UIAccessibility.post(notification: .screenChanged, argument: KL.tr("Insert"))
        }
    }
}
