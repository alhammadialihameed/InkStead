// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Knowledge in the Lumen design (boards iPad-Knowledge, iPhone-Knowledge; gen/read/knowledge.js), behind
// LumenFlags.knowledge. Only the look: the local graph, the tags, the daily-note bar and the database views read and
// do what they did; these are the pieces they draw with when the flag is on.

/// The area's own strings, in Lumen/Knowledge/LumenKnowledge.xcstrings (en, nl, ar), in the in-app language.
enum LumenKnowledgeStrings {
    static let table = "LumenKnowledge"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenKnowledge {
    /// Whether Knowledge draws its Lumen look (`LumenFlags.knowledge`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.knowledge }
}

// MARK: - Graph

/// A node's mark on the Lumen graph (board `kg-n`): a note is a tint dot, a notebook an orange rounded square, a file a
/// gray square, a note not made yet a dashed ring. The centre is larger, with a soft tint ring. Each mark sits on a
/// card-coloured ring so edges stop short of it.
struct LumenGraphMark: View {
    let kind: NoteGraphNodeKind
    let isCentre: Bool
    var encrypted = false

    @Environment(\.inkColors) private var colors

    static func size(isCentre: Bool) -> CGFloat { isCentre ? 34 : 18 }

    var body: some View {
        let side = Self.size(isCentre: isCentre)
        ZStack {
            if isCentre {
                Circle().fill(colors.tintRing).frame(width: side + 14, height: side + 14)
            }
            shape
                .frame(width: side, height: side)
                .padding(isCentre ? 4 : 3)
                .background(background)
            if encrypted {
                Image(systemName: "lock.fill")
                    .font(.system(size: side * 0.45, weight: .semibold))
                    .foregroundStyle(colors.onAccent)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var shape: some View {
        switch kind {
        case .missing:
            Circle().strokeBorder(colors.onSurfaceMuted, style: StrokeStyle(lineWidth: 1.6, dash: [3, 2]))
                .background(Circle().fill(colors.surfaceRaised))
        case .notebook:
            RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Self.notebookColor)
        case .file:
            RoundedRectangle(cornerRadius: 4, style: .continuous).fill(colors.onSurfaceMuted)
        case .note:
            Circle().fill(colors.accent)
        }
    }

    @ViewBuilder
    private var background: some View {
        switch kind {
        case .notebook: RoundedRectangle(cornerRadius: 9, style: .continuous).fill(colors.surfaceRaised)
        case .file: RoundedRectangle(cornerRadius: 7, style: .continuous).fill(colors.surfaceRaised)
        default: Circle().fill(colors.surfaceRaised)
        }
    }

    /// The board's notebook orange, from the ink palette.
    static let notebookColor = Tokens.Ink.inkOrange
}

/// What the marks mean, for the kinds on the graph: Note, Notebook, File, Not made yet (board `kg-legend`).
struct LumenGraphLegend: View {
    let kinds: Set<NoteGraphNodeKind>

    @Environment(\.inkColors) private var colors

    private static let order: [NoteGraphNodeKind] = [.note, .notebook, .file, .missing]

    var body: some View {
        let shown = Self.order.filter(kinds.contains)
        if !shown.isEmpty {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { items(shown) }
                VStack(alignment: .leading, spacing: 6) { items(shown) }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("graph.legend")
        }
    }

    @ViewBuilder
    private func items(_ kinds: [NoteGraphNodeKind]) -> some View {
        ForEach(kinds, id: \.self) { kind in
            HStack(spacing: 5) {
                swatch(kind)
                Text(verbatim: Self.word(kind))
            }
        }
    }

    @ViewBuilder
    private func swatch(_ kind: NoteGraphNodeKind) -> some View {
        switch kind {
        case .note: Circle().fill(colors.accent).frame(width: 10, height: 10)
        case .notebook: RoundedRectangle(cornerRadius: 3).fill(LumenGraphMark.notebookColor).frame(width: 10, height: 10)
        case .file: RoundedRectangle(cornerRadius: 2).fill(colors.onSurfaceMuted).frame(width: 10, height: 10)
        case .missing:
            Circle().strokeBorder(colors.onSurfaceMuted, style: StrokeStyle(lineWidth: 1.4, dash: [2, 2]))
                .frame(width: 10, height: 10)
        }
    }

    static func word(_ kind: NoteGraphNodeKind) -> String {
        switch kind {
        case .note: LumenKnowledgeStrings.tr("Note")
        case .notebook: LumenKnowledgeStrings.tr("Notebook")
        case .file: LumenKnowledgeStrings.tr("File")
        case .missing: LumenKnowledgeStrings.tr("Not made yet")
        }
    }
}

/// The graph card's dot grid (board `kg-dots`, 22 pt apart). Decoration.
struct LumenDotGrid: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 22
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width {
                    context.fill(Path(ellipseIn: CGRect(x: x - 1, y: y - 1, width: 2, height: 2)), with: .color(colors.outline))
                    x += step
                }
                y += step
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Tools

/// A rounded tool button of the board (`kb-tool`): 36 high, the fill, the tint when on (with the accent edge, the one
/// selected look).
struct LumenToolPill<Label: View>: View {
    var isOn = false
    @ViewBuilder var label: () -> Label

    @Environment(\.inkColors) private var colors

    var body: some View {
        label()
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .inkSelected(isOn, in: Capsule(), unselectedFill: colors.surfaceSunken)
            .contentShape(Capsule())
    }
}

// MARK: - Tags

/// One tag of the tree in Lumen order, with how deep it sits.
struct LumenTagLine: Identifiable, Equatable {
    let node: TagNode
    let depth: Int
    var id: String { node.tag }

    /// The tree as lines, each parent followed by its children.
    static func lines(_ tree: [TagNode], depth: Int = 0) -> [LumenTagLine] {
        tree.flatMap { node in [LumenTagLine(node: node, depth: depth)] + lines(node.children ?? [], depth: depth + 1) }
    }

    static func == (a: LumenTagLine, b: LumenTagLine) -> Bool { a.node.tag == b.node.tag && a.depth == b.depth }
}

/// A tag row of the board (`kg-tag`): 48 high, the name (a nested tag indented and lighter) and its count.
struct LumenTagRow: View {
    let line: LumenTagLine

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: line.depth == 0 ? "number" : "arrow.turn.down.right")
                // The arrow points into the name: mirrored right to left.
                .flipsForRightToLeftLayoutDirection(true)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.accent)
                .frame(width: 18)
                .accessibilityHidden(true)
            Text(verbatim: line.depth == 0 ? "#" + line.node.name : line.node.name)
                .font(.body.weight(line.depth == 0 ? .semibold : .medium))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
            Spacer(minLength: Tokens.Spacing.s2)
            Text(verbatim: L10n.number(line.node.count))
                .font(.subheadline.weight(.medium).monospacedDigit())
                .foregroundStyle(colors.onSurfaceMuted)
            Image(systemName: "chevron.forward")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
        }
        .padding(.leading, 14 + CGFloat(min(line.depth, 3)) * 24)
        .padding(.trailing, 14)
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "#" + line.node.tag))
        .accessibilityValue(Text(verbatim: L10n.number(line.node.count)))
    }
}

/// The card shadow (or edge) only when `on`, for a view that is a Lumen card with the flag and plain without it.
struct LumenCardShadowIf<S: InsettableShape>: ViewModifier {
    let on: Bool
    let shape: S

    func body(content: Content) -> some View {
        if on { content.lumenCardShadow(in: shape) } else { content }
    }
}

// MARK: - Rating

/// Which table columns read as a rating under the Lumen look: one named "rating" whose filled values are all whole
/// numbers from 0 to 5. Anything else stays the number it is.
enum LumenRating {
    static func isRating(key: String, values: [String]) -> Bool {
        guard BaseColumns.plainKey(key).lowercased() == "rating" else { return false }
        let filled = values.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return !filled.isEmpty && filled.allSatisfy { stars($0) != nil }
    }

    /// The stars of a value ("4" is 4); nil when it is not a whole number from 0 to 5.
    static func stars(_ value: String) -> Int? {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let number = Int(trimmed), (0...5).contains(number) else { return nil }
        return number
    }
}

/// Five stars, the rated ones filled (board `kb-stars`), read as "4 of 5 stars".
struct LumenRatingStars: View {
    let value: Int

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { index in
                Image(systemName: index < value ? "star.fill" : "star")
                    .font(.caption2)
                    .foregroundStyle(index < value ? Tokens.Ink.inkOrange : colors.outlineStrong)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: LumenKnowledgeStrings.tr("\(L10n.number(value)) of 5 stars")))
        .accessibilityIdentifier("base.rating")
    }
}
