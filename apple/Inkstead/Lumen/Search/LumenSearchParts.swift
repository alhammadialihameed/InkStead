// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The small pieces of the Lumen Search place (`LumenFlags.search`, design: proto/lumen/gen/places/search.js): how the
// results arrive, the marked words of a title, the empty and no-results states with their ink drawing, the banners, and
// the place's own strings.

/// The Lumen Search place's own strings, in Lumen/Search/LumenSearch.xcstrings (en, nl, ar), in the in-app language
/// like `L10n`. The words it shares with the classic Search stay in Search.xcstrings (`SearchL10n`).
enum LumenSearchStrings {
    static let table = "LumenSearch"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

// MARK: Motion

/// How the results arrive (motion.js `mo-stagger`): each of the first six 35 ms after the one before it, from a blur to
/// sharp with `standard`, the rest with the sixth. Reduce Motion: they fade in together in the 160 ms reduced-fade.
/// E-ink: they are there at once.
enum LumenSearchMotion {
    /// The step between two results; the search place's own, tighter than the 40 ms list stagger token.
    static let step: TimeInterval = 0.035

    /// How long result `index` (from 0) waits before it arrives.
    static func delay(_ index: Int, _ mode: LumenMotionMode) -> TimeInterval {
        guard mode == .full, index > 0 else { return 0 }
        return Double(min(index, LumenMotion.staggerLimit - 1)) * step
    }

    /// Results that turn up this long after their search finished (scrolled to later) show at once.
    static let window: TimeInterval = 0.6
}

/// One result arriving: from transparent, 8 pt lower and blurred to where it sits, once, when it first shows.
struct LumenSearchArrival: ViewModifier {
    let index: Int
    @State private var shown: Bool

    /// - Parameter animates: false shows it at once (a result scrolled to long after its search).
    init(index: Int, animates: Bool) {
        self.index = index
        _shown = State(initialValue: !animates)
    }

    func body(content: Content) -> some View {
        let mode = InkMotion.lumenMode
        content
            .opacity(shown || mode == .off ? 1 : 0)
            .offset(y: shown || mode != .full ? 0 : Tokens.Spacing.s2)
            .blur(radius: LumenMotion.revealBlur(revealed: shown, mode))
            .onAppear {
                guard !shown else { return }
                withAnimation(InkMotion.lumen(LumenMotion.reveal)?.delay(LumenSearchMotion.delay(index, mode))) { shown = true }
            }
    }
}

// MARK: Marked words

/// The words of a query marked in a result's title, as the core marks them in a snippet: case and accents ignored.
enum LumenSearchHighlight {
    /// The words to look for: quotes and a trailing `*` taken off; operators (`in:`, `tag:`, `-word`, OR) left out.
    static func words(in query: String) -> [String] {
        query.split(whereSeparator: \.isWhitespace).compactMap { raw in
            var word = String(raw)
            if word.hasPrefix("-") || word.contains(":") || word == "OR" || word == "AND" { return nil }
            word = word.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”‘’'*"))
            return word.isEmpty ? nil : word
        }
    }

    /// `text` in parts, the found words marked.
    static func parts(_ text: String, query: String) -> [SnippetText.Part] {
        var marked: [Range<String.Index>] = []
        for word in words(in: query) {
            var start = text.startIndex
            while start < text.endIndex,
                  let found = text.range(of: word, options: [.caseInsensitive, .diacriticInsensitive], range: start..<text.endIndex) {
                marked.append(found)
                start = found.upperBound
            }
        }
        guard !marked.isEmpty else { return text.isEmpty ? [] : [SnippetText.Part(text: text, isMatch: false)] }
        // Overlapping words ("pen" and "pendulum") make one mark.
        marked.sort { $0.lowerBound < $1.lowerBound }
        var merged: [Range<String.Index>] = []
        for range in marked {
            if let last = merged.last, range.lowerBound <= last.upperBound {
                merged[merged.count - 1] = last.lowerBound..<max(last.upperBound, range.upperBound)
            } else {
                merged.append(range)
            }
        }
        var result: [SnippetText.Part] = []
        var cursor = text.startIndex
        for range in merged {
            if cursor < range.lowerBound { result.append(SnippetText.Part(text: String(text[cursor..<range.lowerBound]), isMatch: false)) }
            result.append(SnippetText.Part(text: String(text[range]), isMatch: true))
            cursor = range.upperBound
        }
        if cursor < text.endIndex { result.append(SnippetText.Part(text: String(text[cursor...]), isMatch: false)) }
        return result
    }

    /// Parts as one text: the marked words in dark ink on the yellow highlighter (`pl-hit`), in every theme.
    static func attributed(_ parts: [SnippetText.Part], bold: Bool = false) -> AttributedString {
        var result = AttributedString()
        for part in parts {
            var piece = AttributedString(part.text)
            if part.isMatch {
                piece.foregroundColor = Tokens.Ink.inkBlack
                piece.backgroundColor = Tokens.Ink.hlYellow
                if !bold { piece.inlinePresentationIntent = .stronglyEmphasized }
            }
            result.append(piece)
        }
        return result
    }
}

/// A hit's snippet: the text in the secondary label color, the matched words marked.
struct LumenSearchSnippet: View {
    let snippet: String
    var italic = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(LumenSearchHighlight.attributed(SnippetText.parts(snippet)))
            .font(.subheadline)
            .italic(italic)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Empty states

/// The ink drawing of the empty states (shell.js `emptyArt('search')`): a magnifier drawn as two pen strokes, a loop and
/// its handle, in the 120 pt box of the design scaled to `size`. Decoration only.
struct LumenSearchEmptyArt: View {
    var size: CGFloat = 96

    @Environment(\.inkColors) private var colors

    /// The loop and the handle, through the design's points.
    static let loop: [CGPoint] = [(44, 30), (24, 44), (26, 70), (48, 82), (70, 72), (74, 46), (56, 30), (44, 30)].map { CGPoint(x: $0.0, y: $0.1) }
    static let handle: [CGPoint] = [CGPoint(x: 70, y: 76), CGPoint(x: 94, y: 98)]

    var body: some View {
        let scale = size / 120
        ZStack {
            LumenInkStroke(points: Self.loop, scale: scale)
                .stroke(colors.accent, style: StrokeStyle(lineWidth: 3.2 * scale, lineCap: .round, lineJoin: .round))
            LumenInkStroke(points: Self.handle, scale: scale)
                .stroke(colors.accent, style: StrokeStyle(lineWidth: 4 * scale, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
        // A drawing, the same in right to left.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// A smooth pen stroke through points (Catmull-Rom, as the design's `K.catmull`).
struct LumenInkStroke: Shape {
    let points: [CGPoint]
    let scale: CGFloat

    func path(in rect: CGRect) -> Path {
        let p = points.map { CGPoint(x: $0.x * scale, y: $0.y * scale) }
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        guard p.count > 2 else {
            p.dropFirst().forEach { path.addLine(to: $0) }
            return path
        }
        for i in 0..<(p.count - 1) {
            let p0 = p[max(i - 1, 0)], p1 = p[i], p2 = p[i + 1], p3 = p[min(i + 2, p.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
        return path
    }
}

/// The empty state of the place (shell.js `emptyState`): the ink drawing, a title, what to try, and its buttons.
struct LumenSearchEmptyState<Actions: View>: View {
    let title: String
    let message: String
    @ViewBuilder let actions: () -> Actions

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: 0) {
            LumenSearchEmptyArt()
                .padding(.bottom, Tokens.Spacing.s5)
            Text(verbatim: title)
                .font(.title2.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: message)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
                .padding(.top, Tokens.Spacing.s2)
            HStack(spacing: 10) {
                actions()
            }
            .padding(.top, Tokens.Spacing.s5)
        }
        .padding(.horizontal, Tokens.Spacing.s6)
        .padding(.vertical, Tokens.Spacing.s6)
        .frame(maxWidth: .infinity)
    }
}

// MARK: Banners

/// A notice above the results (`pl-ban`): pages still being read (warning) or what was skipped (info).
struct LumenSearchBanner: View {
    enum Kind { case warning, info }

    let kind: Kind
    let systemImage: String
    let text: String

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline)
                .foregroundStyle(kind == .info ? colors.accent : colors.onSurface)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
            .fill(kind == .warning ? colors.warningContainer : colors.tintSoft))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Layout

/// Chips that wrap onto the next line when the row is full (recent searches), leading to trailing.
struct LumenSearchFlow: Layout {
    var spacing: CGFloat = Tokens.Spacing.s2

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for index in row.items {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.items.isEmpty ? size.width : row.width + spacing + size.width
            if !row.items.isEmpty, needed > width {
                rows.append(row)
                row = Row()
            }
            row.width = row.items.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.items.append(index)
        }
        if !row.items.isEmpty { rows.append(row) }
        return rows
    }
}
