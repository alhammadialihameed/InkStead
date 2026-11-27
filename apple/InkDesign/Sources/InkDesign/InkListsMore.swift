// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 4 Lists and collections, the other five: Search result, Trash row, Version history, Quick capture and Template
// tile (design/elements/*.json). None has a system control: our own Buttons in the system's List and LazyVGrid.

// MARK: Search result

/// One hit inside a search result: typed text, handwriting or a spoken word, with its place.
public struct InkSearchHit: Identifiable {
    public enum Kind {
        case typed
        /// A hit in the ink, with the "Handwriting" label and the crop of the page.
        case handwriting(label: Text, crop: AnyView?)
        /// A hit in a recording, with Play from just before the word.
        case spoken(playLabel: Text, isPlaying: Bool, progress: Double, available: Bool, onPlay: () -> Void)
    }

    public let id: String
    let place: Text
    let snippet: String
    let match: String
    let kind: Kind
    let onOpen: () -> Void

    /// - Parameter match: the words that matched, marked in `snippet` wherever they occur (any case).
    public init(_ id: String, place: Text, snippet: String, match: String, kind: Kind = .typed, onOpen: @escaping () -> Void) {
        self.id = id
        self.place = place
        self.snippet = snippet
        self.match = match
        self.kind = kind
        self.onOpen = onOpen
    }

    /// The snippet with every match bold on its fill.
    static func marked(_ snippet: String, match: String, _ c: Tokens.Color) -> AttributedString {
        var text = AttributedString(snippet)
        text.foregroundColor = SearchResultTokens.snippet(c)
        guard !match.isEmpty else { return text }
        var from = text.startIndex
        while from < text.endIndex, let range = text[from...].range(of: match, options: .caseInsensitive) {
            text[range].foregroundColor = SearchResultTokens.match(c)
            text[range].backgroundColor = SearchResultTokens.matchFill(c)
            text[range].inlinePresentationIntent = .stronglyEmphasized
            from = range.upperBound
        }
        return text
    }
}

/// One item found by search: a card with its name, where it lives and each hit in a sunken box. The card opens the
/// item; each hit is its own button (and Play its own). VoiceOver: "Physics lab, notebook, Physics, 2 hits".
public struct InkSearchResult: View {
    private let title: Text
    private let kindWord: Text
    private let meta: Text
    private let hitsLabel: Text
    private let systemImage: String
    private let hits: [InkSearchHit]
    private let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, kindWord: Text, meta: Text, hitsLabel: Text, systemImage: String, hits: [InkSearchHit], onOpen: @escaping () -> Void) {
        self.title = title
        self.kindWord = kindWord
        self.meta = meta
        self.hitsLabel = hitsLabel
        self.systemImage = systemImage
        self.hits = hits
        self.onOpen = onOpen
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button(action: onOpen) {
                HStack(spacing: Tokens.Spacing.s3) {
                    Image(systemName: systemImage).foregroundStyle(SearchResultTokens.kindIcon(colors)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        title.font(.headline).foregroundStyle(SearchResultTokens.title(colors)).lineLimit(1)
                        meta.font(.footnote).foregroundStyle(SearchResultTokens.meta(colors)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title + Text(verbatim: ", ") + kindWord + Text(verbatim: ", ") + meta + Text(verbatim: ", ") + hitsLabel)
            ForEach(hits) { hit in InkSearchHitBox(hit: hit) }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(SearchResultTokens.card(colors)))
        .overlay(shape.strokeBorder(SearchResultTokens.cardEdge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

private struct InkSearchHitBox: View {
    let hit: InkSearchHit

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
            Button(action: hit.onOpen) {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    // The place and the Handwriting label on one line when both fit, else the label under the place:
                    // squeezed beside a long place it was cut off at large text (iPad audit batch 4).
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Tokens.Spacing.s2) {
                            place.fixedSize()
                            kindLabel?.fixedSize()
                        }
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                            place.fixedSize(horizontal: false, vertical: true)
                            kindLabel?.fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if case .handwriting(_, let crop?) = hit.kind {
                        crop
                            .frame(height: 44)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SearchResultTokens.inkPage(colors))
                            .accessibilityHidden(true)
                    }
                    Text(InkSearchHit.marked(hit.snippet, match: hit.match, colors)).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibilityText)
            .accessibilityAddTraits(.isButton)
            if case .spoken(let playLabel, let isPlaying, let progress, let available, let onPlay) = hit.kind {
                InkSearchPlay(label: playLabel, isPlaying: isPlaying, progress: progress, onPlay: onPlay)
                    .disabled(!available)
            }
        }
        .padding(Tokens.Spacing.s2)
        .background(shape.fill(SearchResultTokens.hit(colors)))
    }

    private var place: some View {
        hit.place.font(.caption.weight(.semibold)).foregroundStyle(SearchResultTokens.place(colors))
    }

    /// "Handwriting" on a hit read from ink.
    private var kindLabel: AnyView? {
        guard case .handwriting(let label, _) = hit.kind else { return nil }
        return AnyView(label.font(.caption2.weight(.semibold)).foregroundStyle(SearchResultTokens.label(colors))
            .padding(.horizontal, 6).padding(.vertical, 1)
            .overlay(Capsule().strokeBorder(SearchResultTokens.labelEdge(colors), lineWidth: 1)))
    }

    private var accessibilityText: Text {
        var text = hit.place
        if case .handwriting(let label, _) = hit.kind { text = text + Text(verbatim: ", ") + label }
        return text + Text(verbatim: ": ") + Text(verbatim: hit.snippet)
    }
}

private struct InkSearchPlay: View {
    let label: Text
    let isPlaying: Bool
    let progress: Double
    let onPlay: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: onPlay) {
            ZStack {
                Circle().stroke(SearchResultTokens.progressTrack(colors), lineWidth: 2.5)
                if isPlaying {
                    Circle().trim(from: 0, to: min(max(progress, 0), 1))
                        .stroke(SearchResultTokens.progress(colors), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                    .font(.footnote)
                    .foregroundStyle(isEnabled ? SearchResultTokens.playIcon(colors) : SearchResultTokens.disabled(colors))
            }
            .frame(width: 32, height: 32)
            .background(Circle().fill(SearchResultTokens.play(colors)))
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: Trash row

/// One deleted item: what it is, where it came from, who deleted it and when, the days left, Restore and Delete
/// permanently. VoiceOver reads the row as one element with both as actions: "Lab draft, from Physics, deleted 12
/// November on iPhone, 24 days left". The swipe actions are the app's (UIContextualAction, colors from `swipe`).
public struct InkTrashRow: View {
    private let name: Text
    private let systemImage: String
    private let detail: Text
    private let daysLeft: Text
    private let isSoon: Bool
    private let restoreLabel: Text
    private let deleteLabel: Text
    private let onRestore: () -> Void
    private let onDelete: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameters:
    ///   - detail: "from Physics, deleted 12 November on iPhone".
    ///   - isSoon: fewer than 7 days left: the days turn danger and semibold (the words still say it).
    public init(
        _ name: Text, systemImage: String, detail: Text, daysLeft: Text, isSoon: Bool, restoreLabel: Text, deleteLabel: Text,
        onRestore: @escaping () -> Void, onDelete: @escaping () -> Void
    ) {
        self.name = name
        self.systemImage = systemImage
        self.detail = detail
        self.daysLeft = daysLeft
        self.isSoon = isSoon
        self.restoreLabel = restoreLabel
        self.deleteLabel = deleteLabel
        self.onRestore = onRestore
        self.onDelete = onDelete
    }

    /// The swipe actions' fills and their on-colors (for UIContextualAction).
    public static func swipe(_ c: Tokens.Color) -> (restore: Color, restoreLabel: Color, delete: Color, deleteLabel: Color) {
        (TrashRowTokens.swipeRestore(c), TrashRowTokens.swipeRestoreLabel(c), TrashRowTokens.swipeDelete(c), TrashRowTokens.swipeDeleteLabel(c))
    }

    public var body: some View {
        // Large text: the buttons move under the words, then stack, Restore first (trash-row.json large_text). One
        // AnyLayout keyed on the text size, not a ViewThatFits: the texts stay the same views as they grow (the audit
        // read the texts a ViewThatFits rebuilt as text that can't grow).
        let row = typeSize < .xxLarge
        let layout = row
            ? AnyLayout(HStackLayout(alignment: .center, spacing: Tokens.Spacing.s3))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s1))
        layout {
            words
            buttons(stacked: typeSize.isAccessibilitySize)
                .frame(maxWidth: row ? nil : .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .frame(minHeight: 56)
        // In a List the row draws on its own fill, not the system's row color (which stays light in the dark themes).
        .listRowBackground(TrashRowTokens.fill(colors))
    }

    private var words: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: systemImage).foregroundStyle(isEnabled ? TrashRowTokens.icon(colors) : TrashRowTokens.disabled(colors))
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                name.foregroundStyle(isEnabled ? TrashRowTokens.name(colors) : TrashRowTokens.disabled(colors)).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                detail.font(.footnote).foregroundStyle(TrashRowTokens.meta(colors)).fixedSize(horizontal: false, vertical: true)
                daysLeft.font(.footnote.weight(isSoon ? .semibold : .regular))
                    .foregroundStyle(isSoon ? TrashRowTokens.daysSoon(colors) : TrashRowTokens.days(colors))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: restoreLabel, onRestore)
        .accessibilityAction(named: deleteLabel, onDelete)
    }

    private func buttons(stacked: Bool) -> some View {
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s1))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s1))
        return layout {
            Button(action: onRestore) { restoreLabel.fixedSize(horizontal: false, vertical: true) }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: TrashRowTokens.restore(colors), disabledFill: nil,
                                                 disabledLabel: TrashRowTokens.disabled(colors), focus: TrashRowTokens.focus(colors)))
            Button(action: onDelete) { deleteLabel.fixedSize(horizontal: false, vertical: true) }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: TrashRowTokens.delete(colors), disabledFill: nil,
                                                 disabledLabel: TrashRowTokens.disabled(colors), focus: TrashRowTokens.focus(colors)))
        }
    }
}

// MARK: Version history

/// A day heading on the version timeline: Today, Yesterday, then dates.
public struct InkVersionDay: View {
    private let title: Text

    @Environment(\.inkColors) private var colors

    public init(_ title: Text) {
        self.title = title
    }

    public var body: some View {
        title.font(.footnote.weight(.semibold)).foregroundStyle(VersionHistoryTokens.day(colors))
            .accessibilityAddTraits(.isHeader)
    }
}

/// One version on the timeline: its node on the line, the time, what changed, why and where, a name tag, Current.
/// Choosing it previews it. VoiceOver: "Today, 09:15, Before the exam, autosave, iPhone, button".
public struct InkVersionRow: View {
    private let time: Text
    private let detail: Text
    private let name: Text?
    private let currentLabel: Text?
    private let isChosen: Bool
    private let isLast: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - currentLabel: "Current" on the newest version, else nil.
    ///   - isLast: the last row draws no line below its node.
    public init(_ time: Text, detail: Text, name: Text? = nil, currentLabel: Text? = nil, isChosen: Bool, isLast: Bool = false,
                action: @escaping () -> Void) {
        self.time = time
        self.detail = detail
        self.name = name
        self.currentLabel = currentLabel
        self.isChosen = isChosen
        self.isLast = isLast
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                VStack(spacing: 0) {
                    Circle()
                        .fill(currentLabel != nil ? VersionHistoryTokens.node(colors) : VersionHistoryTokens.nodeFill(colors))
                        .overlay(Circle().strokeBorder(VersionHistoryTokens.node(colors), lineWidth: 2))
                        .frame(width: 12, height: 12)
                        .padding(.top, 4)
                    if !isLast {
                        Rectangle().fill(VersionHistoryTokens.line(colors)).frame(width: 2).frame(maxHeight: .infinity)
                    }
                }
                .frame(width: 12)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Tokens.Spacing.s2) {
                        time.font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(isChosen ? VersionHistoryTokens.chosenText(colors) : VersionHistoryTokens.time(colors))
                        if let currentLabel {
                            currentLabel.font(.caption.weight(.semibold)).foregroundStyle(VersionHistoryTokens.current(colors))
                        }
                    }
                    detail.font(.footnote).foregroundStyle(VersionHistoryTokens.detail(colors))
                        .fixedSize(horizontal: false, vertical: true)
                    if let name {
                        name.font(.caption.weight(.semibold)).foregroundStyle(VersionHistoryTokens.name(colors))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Capsule().fill(VersionHistoryTokens.nameFill(colors)))
                            .overlay(Capsule().strokeBorder(VersionHistoryTokens.nameEdge(colors), lineWidth: 1))
                    }
                }
                .padding(.vertical, Tokens.Spacing.s2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .background { if isChosen { shape.fill(VersionHistoryTokens.chosenFill(colors)) } }
            .overlay { if isChosen { shape.strokeBorder(VersionHistoryTokens.chosenEdge(colors), lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A Show changes mark on a page: added is a filled box with a solid edge, removed a box with a dashed edge and
/// hatching. Always with `InkChangesLegend`, which says it in words.
public struct InkChangeBox: View {
    public enum Kind: Sendable { case added, removed }

    private let kind: Kind

    @Environment(\.inkColors) private var colors

    public init(_ kind: Kind) {
        self.kind = kind
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        switch kind {
        case .added:
            shape.fill(VersionHistoryTokens.addedFill(colors))
                .overlay(shape.strokeBorder(VersionHistoryTokens.addedEdge(colors), lineWidth: 1.5))
        case .removed:
            InkHatching().stroke(VersionHistoryTokens.removedEdge(colors), lineWidth: 1).clipShape(shape)
                .overlay(shape.strokeBorder(VersionHistoryTokens.removedEdge(colors), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])))
        }
    }
}

/// Diagonal lines every 6 pt.
struct InkHatching: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        var x = rect.minX - rect.height
        while x < rect.maxX {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
            x += 6
        }
        return path
    }
}

/// The legend that says what the marks mean, in words.
public struct InkChangesLegend: View {
    private let addedLabel: Text
    private let removedLabel: Text

    @Environment(\.inkColors) private var colors

    public init(added: Text, removed: Text) {
        addedLabel = added
        removedLabel = removed
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s4) {
            HStack(spacing: 6) { InkChangeBox(.added).frame(width: 16, height: 12); addedLabel }
            HStack(spacing: 6) { InkChangeBox(.removed).frame(width: 16, height: 12); removedLabel }
        }
        .font(.footnote)
        .foregroundStyle(VersionHistoryTokens.legend(colors))
    }
}

public enum InkChanges {
    /// Typed text with Show changes: added words underlined, removed words struck through, in their tokens.
    public static func text(_ parts: [(String, InkChangeBox.Kind?)], _ c: Tokens.Color) -> AttributedString {
        parts.reduce(into: AttributedString()) { result, part in
            var piece = AttributedString(part.0)
            switch part.1 {
            case .added?:
                piece.foregroundColor = VersionHistoryTokens.addedText(c)
                piece.underlineStyle = .single
            case .removed?:
                piece.foregroundColor = VersionHistoryTokens.removedText(c)
                piece.strikethroughStyle = .single
            case nil:
                break
            }
            result += piece
        }
    }
}

// MARK: Quick capture

/// One of the three kinds of note at the top of the New sheet: Notebook, Note, Whiteboard. Put them in
/// `InkQuickCapture`, which stacks them as rows in a narrow window or at the largest text sizes.
/// VoiceOver: "Notebook, pages to write on, button".
public struct InkQuickCaptureTile: View {
    private let systemImage: String
    private let title: Text
    private let line: Text
    private let action: () -> Void

    public init(_ title: Text, systemImage: String, line: Text, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.line = line
        self.action = action
    }

    public var body: some View {
        InkQuickCaptureBody(systemImage: systemImage, title: title, line: line, action: action, asRow: false)
    }

    func asRow() -> some View {
        InkQuickCaptureBody(systemImage: systemImage, title: title, line: line, action: action, asRow: true)
    }
}

private struct InkQuickCaptureBody: View {
    let systemImage: String
    let title: Text
    let line: Text
    let action: () -> Void
    let asRow: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        Button(action: action) {
            Group {
                if asRow {
                    HStack(spacing: Tokens.Spacing.s3) { icon; words; Spacer(minLength: 0) }
                } else {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { icon; words; Spacer(minLength: 0) }
                }
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: asRow ? Tokens.Size.hitTarget : 120, alignment: .topLeading)
            .background(shape.fill(QuickCaptureTokens.tile(colors)))
            .overlay(shape.strokeBorder(QuickCaptureTokens.edge(colors), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(InkTileButtonStyle())
        .accessibilityElement(children: .combine)
    }

    private var icon: some View {
        Image(systemName: systemImage).font(.title2)
            .foregroundStyle(isEnabled ? QuickCaptureTokens.icon(colors) : QuickCaptureTokens.disabled(colors))
            .accessibilityHidden(true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            title.font(.headline).foregroundStyle(isEnabled ? QuickCaptureTokens.title(colors) : QuickCaptureTokens.disabled(colors))
            line.font(.footnote).foregroundStyle(isEnabled ? QuickCaptureTokens.line(colors) : QuickCaptureTokens.disabled(colors))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The New sheet's tiles side by side, or as rows when they don't fit.
public struct InkQuickCapture: View {
    private let tiles: [InkQuickCaptureTile]

    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ tiles: [InkQuickCaptureTile]) {
        self.tiles = tiles
    }

    public var body: some View {
        if typeSize.isAccessibilitySize {
            rows
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in tile.frame(minWidth: 104) }
                }
                rows
            }
        }
    }

    private var rows: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in tile.asRow() }
        }
    }
}

// MARK: Template tile

/// The paper a template tile draws: its real lines on the page color.
public enum InkPaper: String, CaseIterable, Sendable {
    case blank, lined, grid, dotted, cornell
}

/// One paper template to choose: a small page with its lines and its name; the chosen one has a ring and a check.
/// VoiceOver: "Lined, template, selected, 2 of 10".
public struct InkPaperTemplateTile: View {
    private let paper: InkPaper
    private let name: Text
    private let kindWord: Text
    private let position: Text
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ paper: InkPaper, name: Text, kindWord: Text, position: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.paper = paper
        self.name = name
        self.kindWord = kindWord
        self.position = position
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            VStack(spacing: Tokens.Spacing.s2) {
                InkPaperDrawing(paper: paper)
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .overlay(Rectangle().strokeBorder(TemplateTileTokens.edge(colors), lineWidth: 1))
                    .opacity(isEnabled ? 1 : 0.4)
                    .modifier(InkChosenMark(shape: RoundedRectangle(cornerRadius: 4.5, style: .continuous), isChosen: isSelected,
                                            checkInMiddle: false, ring: TemplateTileTokens.ring(colors), gap: TemplateTileTokens.checkFill(colors),
                                            check: TemplateTileTokens.check(colors), checkFill: TemplateTileTokens.checkFill(colors)))
                name.font(.footnote.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(!isEnabled ? TemplateTileTokens.disabled(colors)
                                     : isSelected ? TemplateTileTokens.selectedText(colors) : TemplateTileTokens.name(colors))
            }
        }
        .buttonStyle(InkTileButtonStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name + Text(verbatim: ", ") + kindWord)
        .accessibilityValue(position)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

/// A page with a paper's lines in the template-line token.
struct InkPaperDrawing: View {
    let paper: InkPaper

    @Environment(\.inkColors) private var colors

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(TemplateTileTokens.page(colors)))
            let line = GraphicsContext.Shading.color(TemplateTileTokens.line(colors))
            let step = max(size.width / 8, 6)
            func hline(_ y: CGFloat, from x0: CGFloat = 0) {
                var p = Path(); p.move(to: CGPoint(x: x0, y: y)); p.addLine(to: CGPoint(x: size.width, y: y))
                context.stroke(p, with: line, lineWidth: 0.75)
            }
            func vline(_ x: CGFloat, to y1: CGFloat? = nil) {
                var p = Path(); p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: y1 ?? size.height))
                context.stroke(p, with: line, lineWidth: 0.75)
            }
            switch paper {
            case .blank:
                break
            case .lined:
                var y = step * 1.5
                while y < size.height { hline(y); y += step }
            case .grid:
                var y = step / 2
                while y < size.height { hline(y); y += step }
                var x = step / 2
                while x < size.width { vline(x); x += step }
            case .dotted:
                var y = step / 2
                while y < size.height {
                    var x = step / 2
                    while x < size.width {
                        context.fill(Path(ellipseIn: CGRect(x: x - 0.8, y: y - 0.8, width: 1.6, height: 1.6)), with: line)
                        x += step
                    }
                    y += step
                }
            case .cornell:
                let cue = size.width * 0.3, summary = size.height * 0.78
                vline(cue, to: summary)
                hline(summary)
                var y = step * 1.5
                while y < summary { hline(y, from: cue); y += step }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A Markdown template in the New note gallery: its name and one line on what it asks; a template that can't be read
/// stays, dimmed, with the reason. VoiceOver: "Lecture notes, date, course and three questions, button, selected".
public struct InkTemplateCard: View {
    private let title: Text
    private let line: Text
    private let isSelected: Bool
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, line: Text, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.line = line
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.subheadline.weight(.semibold))
                        .foregroundStyle(!isEnabled ? TemplateTileTokens.disabled(colors)
                                         : isSelected ? TemplateTileTokens.selectedText(colors) : TemplateTileTokens.cardTitle(colors))
                    line.font(.footnote).foregroundStyle(isEnabled ? TemplateTileTokens.cardLine(colors) : TemplateTileTokens.disabled(colors))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if isSelected {
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(TemplateTileTokens.check(colors))
                        .frame(width: 20, height: 20).background(Circle().fill(TemplateTileTokens.checkFill(colors)))
                        .accessibilityHidden(true)
                }
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? TemplateTileTokens.selectedFill(colors) : TemplateTileTokens.card(colors)))
            .overlay(shape.strokeBorder(isSelected ? TemplateTileTokens.ring(colors) : TemplateTileTokens.edge(colors),
                                        lineWidth: isSelected ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(InkTileButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
