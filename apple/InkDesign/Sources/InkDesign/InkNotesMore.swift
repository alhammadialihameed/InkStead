// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 6 Notes and reading, batch B: Table view, Kanban board, Presenter bar, PDF selection menu and Highlight colors
// (design/elements/*.json). The table itself is the system's Table on iPad (sort, resize, row selection and VoiceOver
// table navigation stay the system's); these are its pieces and the other views, from the element tokens.

// MARK: Table view

/// A base's title with Open, over its table (a base placed in a note).
public struct InkBaseHeader: View {
    private let title: Text
    private let openLabel: Text?
    private let onOpen: (() -> Void)?

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, openLabel: Text? = nil, onOpen: (() -> Void)? = nil) {
        self.title = title
        self.openLabel = openLabel
        self.onOpen = onOpen
    }

    public var body: some View {
        HStack {
            title.font(.headline).foregroundStyle(TableViewTokens.title(colors)).accessibilityAddTraits(.isHeader)
            Spacer()
            if let openLabel, let onOpen {
                Button(action: onOpen) { openLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: TableViewTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: TableViewTokens.disabled(colors), focus: TableViewTokens.focus(colors)))
            }
        }
    }
}

/// The background of a table or list row: nothing, or the selected fill with its edge.
public struct InkBaseRowBackground: View {
    private let isSelected: Bool

    @Environment(\.inkColors) private var colors

    public init(isSelected: Bool) {
        self.isSelected = isSelected
    }

    static func look(isSelected: Bool, _ c: Tokens.Color) -> (fill: Color, edge: Color)? {
        isSelected ? (TableViewTokens.selectedFill(c), TableViewTokens.selectedEdge(c)) : nil
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        ZStack {
            if let look = Self.look(isSelected: isSelected, colors) {
                shape.fill(look.fill)
                shape.strokeBorder(look.edge, lineWidth: 1.5)
            } else {
                Color.clear
            }
        }
    }
}

/// The tasks bar under a table: how many of the notes' tasks are done, in words and a bar.
public struct InkBaseTasksBar: View {
    private let label: Text
    private let done: Int
    private let total: Int

    @Environment(\.inkColors) private var colors

    public init(_ label: Text, done: Int, total: Int) {
        self.label = label
        self.done = done
        self.total = total
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            label.font(.footnote).foregroundStyle(TableViewTokens.meta(colors))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(TableViewTokens.track(colors))
                    Capsule().fill(TableViewTokens.progress(colors))
                        .frame(width: total > 0 ? proxy.size.width * CGFloat(done) / CGFloat(total) : 0)
                }
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A note in the Cards view: its name, first lines and key properties.
public struct InkBaseCard: View {
    private let title: Text
    private let lines: Text
    private let properties: [Text]
    private let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, lines: Text, properties: [Text], action: @escaping () -> Void) {
        self.title = title
        self.lines = lines
        self.properties = properties
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                title.font(.subheadline.weight(.semibold)).foregroundStyle(TableViewTokens.cell(colors))
                lines.font(.footnote).foregroundStyle(TableViewTokens.meta(colors)).lineLimit(3)
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(Array(properties.enumerated()), id: \.offset) { _, property in
                        property.font(.caption).foregroundStyle(TableViewTokens.meta(colors))
                    }
                }
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(TableViewTokens.container(colors)))
            .overlay(shape.strokeBorder(TableViewTokens.cardEdge(colors), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(InkTileButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: Kanban board

/// A card on the board: the note's name and its meta (tag, date); lifted while dragged. Move to … are VoiceOver actions
/// (and Full Keyboard Access). VoiceOver: "Exam summary, To do, 2 of 2. Button."
public struct InkKanbanCard: View {
    private let title: Text
    private let meta: Text?
    private let lifted: Bool
    private let moves: [(Text, () -> Void)]
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, meta: Text? = nil, lifted: Bool = false, moves: [(Text, () -> Void)] = [], action: @escaping () -> Void) {
        self.title = title
        self.meta = meta
        self.lifted = lifted
        self.moves = moves
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let card = Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                title.font(.subheadline.weight(.semibold))
                    .foregroundStyle(isEnabled ? KanbanBoardTokens.cardTitle(colors) : KanbanBoardTokens.disabled(colors))
                if let meta { meta.font(.caption).foregroundStyle(KanbanBoardTokens.cardMeta(colors)) }
            }
            .padding(Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(KanbanBoardTokens.card(colors)).shadow(color: .black.opacity(lifted ? 0.18 : 0), radius: 8, y: 4))
            .overlay(shape.strokeBorder(lifted ? KanbanBoardTokens.liftedEdge(colors) : KanbanBoardTokens.cardEdge(colors), lineWidth: lifted ? 2 : 1))
            .offset(y: lifted ? -3 : 0)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        return moves.reduce(AnyView(card)) { view, move in AnyView(view.accessibilityAction(named: move.0, move.1)) }
    }
}

/// A column of the board: its icon, name and count, its cards, the dashed place where a dragged card will land with
/// what will change in words, and New at the foot.
public struct InkKanbanColumn<Cards: View>: View {
    private let title: Text
    private let systemImage: String
    private let count: Text
    private let dropNote: Text?
    private let newLabel: Text
    private let onNew: () -> Void
    private let cards: Cards

    @Environment(\.inkColors) private var colors

    /// - Parameter dropNote: while a card is dragged over this column, what will change ("Status becomes In progress").
    public init(_ title: Text, systemImage: String, count: Text, dropNote: Text? = nil, newLabel: Text, onNew: @escaping () -> Void,
                @ViewBuilder cards: () -> Cards) {
        self.title = title
        self.systemImage = systemImage
        self.count = count
        self.dropNote = dropNote
        self.newLabel = newLabel
        self.onNew = onNew
        self.cards = cards()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: systemImage).foregroundStyle(KanbanBoardTokens.columnIcon(colors)).accessibilityHidden(true)
                title.font(.subheadline.weight(.semibold)).foregroundStyle(KanbanBoardTokens.columnTitle(colors))
                count.font(.footnote).monospacedDigit().foregroundStyle(KanbanBoardTokens.count(colors))
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            cards
            if let dropNote {
                dropNote.font(.footnote).foregroundStyle(KanbanBoardTokens.dropNote(colors))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .strokeBorder(KanbanBoardTokens.dropEdge(colors), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
            }
            Button(action: onNew) { Label { newLabel } icon: { Image(systemName: "plus") } }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: KanbanBoardTokens.new(colors), disabledFill: nil,
                                                 disabledLabel: KanbanBoardTokens.disabled(colors), focus: KanbanBoardTokens.focus(colors)))
        }
        .padding(Tokens.Spacing.s3)
        .frame(width: 260, alignment: .top)
        .background(shape.fill(KanbanBoardTokens.column(colors)))
    }
}

/// The dots under the title on iPhone that say which column shows.
public struct InkKanbanDots: View {
    private let count: Int
    private let current: Int

    @Environment(\.inkColors) private var colors

    public init(count: Int, current: Int) {
        self.count = count
        self.current = current
    }

    public var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Circle().fill(i == current ? KanbanBoardTokens.dotOn(colors) : KanbanBoardTokens.dot(colors)).frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityValue(Text("\(current + 1) of \(count)"))
    }
}

// MARK: Presenter bar

/// The bar over a slide while a note is presented: previous and next, the slide number, the pen and the laser as
/// toggles, Export as PDF and End. Liquid Glass on iOS 26, solid otherwise. VoiceOver: "Presenter controls, slide 4 of
/// 12". The caller hides it after 3 s (not while VoiceOver is on).
public struct InkPresenterBar: View {
    @Binding private var pen: Bool
    @Binding private var laser: Bool
    private let label: Text
    private let number: Text
    private let labels: Labels
    private let canGoBack: Bool
    private let canGoOn: Bool
    private let onPrevious: () -> Void
    private let onNext: () -> Void
    private let onExport: () -> Void
    private let onEnd: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff
    /// The system's Reduce Transparency, or Inkstead's own On / Off (flow 8): the solid token instead of glass.
    private var reduceTransparency: Bool {
        InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
    }

    /// The bar's words.
    public struct Labels {
        let previous: Text, next: Text, pen: Text, laser: Text, export: Text, end: Text

        public init(previous: Text, next: Text, pen: Text, laser: Text, export: Text, end: Text) {
            self.previous = previous
            self.next = next
            self.pen = pen
            self.laser = laser
            self.export = export
            self.end = end
        }
    }

    public init(_ label: Text, number: Text, pen: Binding<Bool>, laser: Binding<Bool>, labels: Labels, canGoBack: Bool, canGoOn: Bool,
                onPrevious: @escaping () -> Void, onNext: @escaping () -> Void, onExport: @escaping () -> Void, onEnd: @escaping () -> Void) {
        self.label = label
        self.number = number
        _pen = pen
        _laser = laser
        self.labels = labels
        self.canGoBack = canGoBack
        self.canGoOn = canGoOn
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.onExport = onExport
        self.onEnd = onEnd
    }

    public var body: some View {
        let row = HStack(spacing: Tokens.Spacing.s1) {
            icon("chevron.backward", labels.previous, onPrevious).disabled(!canGoBack)
            number.font(.subheadline.monospacedDigit()).foregroundStyle(PresenterBarTokens.number(colors)).accessibilityHidden(true)
            icon("chevron.forward", labels.next, onNext).disabled(!canGoOn)
            InkFormatSeparator()
            Toggle(isOn: $pen) { Label { labels.pen } icon: { Image(systemName: "pencil.tip") } }.toggleStyle(.inkToolToggle)
            Toggle(isOn: $laser) { Label { labels.laser } icon: { Image(systemName: "dot.radiowaves.forward") } }.toggleStyle(.inkToolToggle)
            InkFormatSeparator()
            icon("square.and.arrow.up", labels.export, onExport)
            Button(action: onEnd) { labels.end }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: PresenterBarTokens.end(colors), disabledFill: nil,
                                                 disabledLabel: PresenterBarTokens.disabled(colors), focus: PresenterBarTokens.focus(colors)))
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        Group {
            if #available(iOS 26, macOS 26, *), !reduceTransparency {
                row.glassEffect(.regular, in: Capsule())
            } else {
                row.background(Capsule().fill(PresenterBarTokens.bar(colors)))
                    .overlay(Capsule().strokeBorder(PresenterBarTokens.edge(colors), lineWidth: 1))
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label + Text(verbatim: ", ") + number)
    }

    private func icon(_ systemImage: String, _ label: Text, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage).font(.body.weight(.semibold))
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget).contentShape(Rectangle())
        }
        .buttonStyle(InkPresenterIconStyle())
        .accessibilityLabel(label)
    }
}

private struct InkPresenterIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkPresenterIconBody(configuration: configuration)
    }
}

private struct InkPresenterIconBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(isEnabled ? PresenterBarTokens.icon(colors) : PresenterBarTokens.disabled(colors))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: PDF selection menu

/// One highlight color: its stored color and its spoken name.
public struct InkHighlightColor: Identifiable, Sendable {
    public var id: String { name }
    let name: String
    let color: Color

    public init(_ name: String, color: Color) {
        self.name = name
        self.color = color
    }
}

/// One action of the selection menu.
public struct InkSelectionAction: Identifiable {
    public let id: String
    let label: Text
    let systemImage: String
    let action: () -> Void

    public init(_ id: String, label: Text, systemImage: String, action: @escaping () -> Void) {
        self.id = id
        self.label = label
        self.systemImage = systemImage
        self.action = action
    }
}

/// The bar over selected text on a PDF or in a book (in place of the system edit menu): the five highlight colors as
/// named dots, then the actions and More. On iPhone the colors make the top row and the actions an even 3 × 2 grid.
/// VoiceOver: "Selection actions, toolbar. Yellow highlight, button …"
public struct InkSelectionMenu<More: View>: View {
    private let label: Text
    private let colors: [InkHighlightColor]
    private let colorWord: (String) -> Text
    private let actions: [InkSelectionAction]
    private let moreLabel: Text
    private let more: More
    private let onColor: (String) -> Void

    @Environment(\.inkColors) private var ink
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// - Parameter colorWord: "Yellow highlight" for a color's name.
    public init(_ label: Text, colors: [InkHighlightColor], colorWord: @escaping (String) -> Text, actions: [InkSelectionAction],
                moreLabel: Text, onColor: @escaping (String) -> Void, @ViewBuilder more: () -> More) {
        self.label = label
        self.colors = colors
        self.colorWord = colorWord
        self.actions = actions
        self.moreLabel = moreLabel
        self.more = more()
        self.onColor = onColor
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        Group {
            if sizeClass == .compact {
                VStack(spacing: 0) {
                    HStack(spacing: 0) { dots }
                    Rectangle().fill(PdfSelectionMenuTokens.divider(ink)).frame(height: 1).accessibilityHidden(true)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) { actionButtons; moreButton }
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { dots; divider; actionButtons; moreButton }
                    VStack(spacing: 0) {
                        HStack(spacing: 0) { dots; divider; moreButton }
                        HStack(spacing: 0) { actionButtons }
                    }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.s1)
        .background(shape.fill(PdfSelectionMenuTokens.bar(ink)))
        .overlay(shape.strokeBorder(PdfSelectionMenuTokens.edge(ink), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var divider: some View {
        Rectangle().fill(PdfSelectionMenuTokens.divider(ink)).frame(width: 1, height: 24).padding(.horizontal, 4).accessibilityHidden(true)
    }

    private var dots: some View {
        ForEach(colors) { color in
            Button { onColor(color.name) } label: {
                Circle().fill(color.color)
                    .overlay(Circle().strokeBorder(PdfSelectionMenuTokens.colorEdge(ink), lineWidth: 1))
                    .frame(width: 22, height: 22)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(colorWord(color.name))
            .accessibilityShowsLargeContentViewer { colorWord(color.name) }
        }
    }

    private var actionButtons: some View {
        ForEach(actions) { item in
            Button(action: item.action) {
                Label { item.label } icon: { Image(systemName: item.systemImage) }
                    .labelStyle(.titleOnly)
                    .font(.subheadline)
                    .foregroundStyle(PdfSelectionMenuTokens.label(ink))
                    .padding(.horizontal, Tokens.Spacing.s2)
                    .frame(maxWidth: sizeClass == .compact ? .infinity : nil, minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(InkSelectionActionStyle())
        }
    }

    private var moreButton: some View {
        Menu { more } label: {
            Text(verbatim: "···").font(.subheadline.weight(.bold)).foregroundStyle(PdfSelectionMenuTokens.label(ink))
                .frame(minWidth: Tokens.Size.hitTarget, maxWidth: sizeClass == .compact ? .infinity : nil, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel(moreLabel)
    }
}

private struct InkSelectionActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkSelectionActionBody(configuration: configuration)
    }
}

private struct InkSelectionActionBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(isEnabled ? PdfSelectionMenuTokens.label(colors) : PdfSelectionMenuTokens.disabled(colors))
            .background { if configuration.isPressed { PdfSelectionMenuTokens.highlight(colors) } }
    }
}

// MARK: Highlight colors

/// How a highlight colors the words: a fill, or a line (Underline, Strike).
public enum InkHighlightStyle: Sendable { case fill, line }

/// One highlight color as a row: its swatch (a fill, or a short line for Underline and Strike), its name and a check
/// on the current one. VoiceOver: "Yellow, selected, 1 of 5".
public struct InkHighlightColorRow: View {
    private let color: InkHighlightColor
    private let style: InkHighlightStyle
    private let isSelected: Bool
    private let position: Text
    private let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ color: InkHighlightColor, style: InkHighlightStyle = .fill, isSelected: Bool, position: Text, action: @escaping () -> Void) {
        self.color = color
        self.style = style
        self.isSelected = isSelected
        self.position = position
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                ZStack {
                    switch style {
                    case .fill:
                        RoundedRectangle(cornerRadius: 4).fill(color.color)
                            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(HighlightColorsTokens.edge(colors), lineWidth: 1))
                    case .line:
                        Capsule().fill(color.color).frame(height: 3)
                    }
                }
                .frame(width: 24, height: 18)
                .opacity(isEnabled ? 1 : 0.4)
                .accessibilityHidden(true)
                Text(verbatim: color.name).foregroundStyle(isEnabled ? HighlightColorsTokens.name(colors) : HighlightColorsTokens.disabled(colors))
                Spacer()
                Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(HighlightColorsTokens.check(colors))
                    .opacity(isSelected ? 1 : 0).accessibilityHidden(true)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: color.name))
        .accessibilityValue(position)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
