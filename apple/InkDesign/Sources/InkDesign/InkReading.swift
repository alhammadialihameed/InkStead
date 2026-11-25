// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 6 Notes and reading, batch B: Table view, Kanban board, Presenter bar, PDF selection menu, Highlight colors,
// Extra margin, Excerpt, PDF form field, ePub reader settings and Look up card (design/elements/*.json). iOS has no
// control for these (PDFKit's widgets keep their own editing; we draw the form field's edges around them), so they
// are our own views from the element tokens. The same names as on Android and HarmonyOS.

/// A button that draws only its label in the element's tokens (disabled colors included) with the press scale; unlike
/// `.plain` it doesn't fade a disabled button (#237: disabled uses on-surface-disabled, never opacity).
private struct InkReadingPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkReadingPressBody(configuration: configuration)
    }
}

private struct InkReadingPressBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.96 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
    }
}

// MARK: Table view

/// How a column is sorted.
public enum InkSortOrder: Sendable { case none, ascending, descending }

/// Table view (group 6, element 7), a column header: its name, and the sort arrow on the sorted column. A tap sorts.
/// VoiceOver: "Due, sorted ascending, button" (`sortedLabel`).
public struct InkTableHeader: View {
    let title: Text
    let order: InkSortOrder
    let sortedLabel: Text?
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, order: InkSortOrder = .none, sortedLabel: Text? = nil, action: @escaping () -> Void) {
        self.title = title
        self.order = order
        self.sortedLabel = sortedLabel
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                title.font(.footnote.weight(order == .none ? .regular : .semibold))
                if order != .none {
                    Image(systemName: order == .ascending ? "chevron.up" : "chevron.down").font(.caption2.weight(.bold))
                }
            }
            .foregroundStyle(order == .none ? TableViewTokens.header(colors) : TableViewTokens.headerSorted(colors))
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(TableViewTokens.headerLine(colors)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(InkReadingPressStyle())
        .accessibilityValue(sortedLabel ?? Text(verbatim: ""))
    }
}

/// A row of a table: its cells, the selected one on the accent container with its edge. A tap opens the note.
public struct InkTableRow: View {
    let cells: [Text]
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(_ cells: [Text], isSelected: Bool = false, action: @escaping () -> Void) {
        self.cells = cells
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                    cell.font(i == 0 ? .body : .subheadline)
                        .foregroundStyle(isSelected ? TableViewTokens.selectedText(colors) : i == 0 ? TableViewTokens.cell(colors)
                                         : TableViewTokens.meta(colors))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, Tokens.Spacing.s2)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(shape.fill(isSelected ? TableViewTokens.selectedFill(colors) : .clear))
            .overlay { if isSelected { shape.strokeBorder(TableViewTokens.selectedEdge(colors), lineWidth: 1.5) } }
            .overlay(alignment: .bottom) { if !isSelected { Rectangle().fill(TableViewTokens.divider(colors)).frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(InkReadingPressStyle())
        .modifier(InkFocusRing(shape: shape, color: TableViewTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Kanban board

/// Kanban board (group 6, element 8), a column's head: its icon, name and count.
public struct InkKanbanHeader: View {
    let systemImage: String
    let title: Text
    let count: Int

    @Environment(\.inkColors) private var colors

    public init(systemImage: String, title: Text, count: Int) {
        self.systemImage = systemImage
        self.title = title
        self.count = count
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: systemImage).foregroundStyle(KanbanBoardTokens.columnIcon(colors)).accessibilityHidden(true)
            title.font(.subheadline.weight(.semibold)).foregroundStyle(KanbanBoardTokens.columnTitle(colors))
            Text(verbatim: "\(count)").font(.footnote.monospacedDigit()).foregroundStyle(KanbanBoardTokens.count(colors))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One move a card offers to VoiceOver and Full Keyboard Access instead of a drag ("Move to In progress").
public struct InkKanbanMove {
    let label: Text
    let action: () -> Void

    public init(_ label: Text, action: @escaping () -> Void) {
        self.label = label
        self.action = action
    }
}

/// A card on the board: its title and meta, lifted with the accent edge while held. VoiceOver: "Exam summary, To do,
/// 2 of 2. Button." with Move to … as actions (`moves`).
public struct InkKanbanCard: View {
    let title: Text
    let meta: Text?
    let isLifted: Bool
    let moves: [InkKanbanMove]
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(_ title: Text, meta: Text? = nil, isLifted: Bool = false, moves: [InkKanbanMove] = [], action: @escaping () -> Void) {
        self.title = title
        self.meta = meta
        self.isLifted = isLifted
        self.moves = moves
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        var card = AnyView(
            Button(action: action) {
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.subheadline.weight(.semibold)).foregroundStyle(KanbanBoardTokens.cardTitle(colors))
                    if let meta { meta.font(.caption).foregroundStyle(KanbanBoardTokens.cardMeta(colors)) }
                }
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .padding(Tokens.Spacing.s3)
                .background(shape.fill(KanbanBoardTokens.card(colors)))
                .overlay(shape.strokeBorder(isLifted ? KanbanBoardTokens.liftedEdge(colors) : KanbanBoardTokens.cardEdge(colors),
                                            lineWidth: isLifted ? 2 : 1))
                .contentShape(shape)
            }
            .buttonStyle(InkReadingPressStyle())
            .modifier(InkFocusRing(shape: shape, color: KanbanBoardTokens.focus(colors), isFocused: isFocused))
            .accessibilityElement(children: .combine)
        )
        for move in moves {
            card = AnyView(card.accessibilityAction { move.action() } label: { move.label })
        }
        return card
    }
}

/// Where a lifted card will land in a column, and what will change, in words ("Status becomes In progress").
public struct InkKanbanDropPlace: View {
    let note: Text

    @Environment(\.inkColors) private var colors

    public init(_ note: Text) {
        self.note = note
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        note.font(.caption).foregroundStyle(KanbanBoardTokens.dropNote(colors))
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            .overlay(shape.strokeBorder(KanbanBoardTokens.dropEdge(colors), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
    }
}

// MARK: Presenter bar

/// Presenter bar (group 6, element 9), one of its buttons: previous, next, Export and End are actions; the pen and the
/// laser are tools, on the accent container with their edge while chosen. VoiceOver: "Pen, button, selected".
public struct InkPresenterButton: View {
    let systemImage: String
    let label: Text
    let isOn: Bool?
    let isEnd: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public init(systemImage: String, label: Text, isOn: Bool? = nil, isEnd: Bool = false, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.label = label
        self.isOn = isOn
        self.isEnd = isEnd
        self.action = action
    }

    public var body: some View {
        let on = isOn == true
        let color = !isEnabled ? PresenterBarTokens.disabled(colors) : on ? PresenterBarTokens.toolIcon(colors)
            : isEnd ? PresenterBarTokens.end(colors) : PresenterBarTokens.icon(colors)
        Button(action: action) {
            Image(systemName: systemImage).font(.title3).foregroundStyle(color)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .background(Circle().fill(on ? PresenterBarTokens.tool(colors) : .clear).padding(2))
                .overlay { if on { Circle().strokeBorder(PresenterBarTokens.toolEdge(colors), lineWidth: 1.5).padding(2) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(InkReadingPressStyle())
        .modifier(InkFocusRing(shape: Circle(), color: PresenterBarTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The bar itself: a capsule over the slide with the slide number and the screen's buttons. VoiceOver: "Presenter
/// controls" (`label`).
public struct InkPresenterBar<Content: View>: View {
    let slide: Text
    let label: Text
    let content: Content

    @Environment(\.inkColors) private var colors

    public init(slide: Text, label: Text, @ViewBuilder content: () -> Content) {
        self.slide = slide
        self.label = label
        self.content = content()
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            content
            slide.font(.footnote.monospacedDigit()).foregroundStyle(PresenterBarTokens.number(colors))
                .padding(.horizontal, Tokens.Spacing.s2)
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        .background(Capsule().fill(PresenterBarTokens.bar(colors)))
        .overlay(Capsule().strokeBorder(PresenterBarTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

// MARK: PDF selection menu and Highlight colors

/// A highlight color with its name (decision 2: every color is named).
public struct InkHighlightColor: Identifiable {
    public let id: String
    let name: Text
    let color: Color

    public init(_ id: String, name: Text, color: Color) {
        self.id = id
        self.name = name
        self.color = color
    }
}

/// An action of the selection menu: Copy, Add note, Look up, Clip to note, Flashcard.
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

/// PDF selection menu (group 6, element 10): the five highlight colors as named dots, then the actions and More (with
/// its open mark while open). VoiceOver: "Selection actions, toolbar. Yellow highlight, button …" (`label`,
/// `colorLabel`).
public struct InkSelectionMenu: View {
    let label: Text
    let colors: [InkHighlightColor]
    let colorLabel: (InkHighlightColor) -> Text
    let actions: [InkSelectionAction]
    let moreLabel: Text
    let isMoreOpen: Bool
    let onColor: (String) -> Void
    let onMore: () -> Void

    @Environment(\.inkColors) private var theme

    public init(label: Text, colors: [InkHighlightColor], colorLabel: @escaping (InkHighlightColor) -> Text,
                actions: [InkSelectionAction], moreLabel: Text, isMoreOpen: Bool = false, onColor: @escaping (String) -> Void,
                onMore: @escaping () -> Void) {
        self.label = label
        self.colors = colors
        self.colorLabel = colorLabel
        self.actions = actions
        self.moreLabel = moreLabel
        self.isMoreOpen = isMoreOpen
        self.onColor = onColor
        self.onMore = onMore
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        HStack(spacing: 0) {
            ForEach(colors) { color in
                Button { onColor(color.id) } label: {
                    Circle().fill(color.color).overlay(Circle().strokeBorder(PdfSelectionMenuTokens.colorEdge(theme), lineWidth: 1))
                        .frame(width: 22, height: 22)
                        .frame(width: 36, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(InkReadingPressStyle())
                .accessibilityLabel(colorLabel(color))
            }
            Rectangle().fill(PdfSelectionMenuTokens.divider(theme)).frame(width: 1, height: 24).padding(.horizontal, 4)
            ForEach(actions) { action in
                Button(action: action.action) {
                    Image(systemName: action.systemImage).font(.body).foregroundStyle(PdfSelectionMenuTokens.label(theme))
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(InkReadingPressStyle())
                .accessibilityLabel(action.label)
            }
            Button(action: onMore) {
                Image(systemName: "ellipsis").font(.body)
                    .foregroundStyle(isMoreOpen ? PdfSelectionMenuTokens.openLabel(theme) : PdfSelectionMenuTokens.label(theme))
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .overlay { if isMoreOpen { Circle().strokeBorder(PdfSelectionMenuTokens.openEdge(theme), lineWidth: 1.5).padding(6) } }
                    .contentShape(Rectangle())
            }
            .buttonStyle(InkReadingPressStyle())
            .accessibilityLabel(moreLabel)
            .accessibilityValue(Text(isMoreOpen ? "Expanded" : "Collapsed"))
        }
        .padding(.horizontal, Tokens.Spacing.s1)
        .background(shape.fill(PdfSelectionMenuTokens.bar(theme)))
        .overlay(shape.strokeBorder(PdfSelectionMenuTokens.edge(theme), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Highlight colors (group 6, element 11): the five colors as a named list with a check on the current one.
/// VoiceOver: "Yellow, selected, 1 of 5".
public struct InkHighlightColors: View {
    let label: Text
    let colors: [InkHighlightColor]
    let selected: String
    let onChoose: (String) -> Void

    @Environment(\.inkColors) private var theme
    @Environment(\.isEnabled) private var isEnabled

    public init(label: Text, colors: [InkHighlightColor], selected: String, onChoose: @escaping (String) -> Void) {
        self.label = label
        self.colors = colors
        self.selected = selected
        self.onChoose = onChoose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            label.font(.footnote).foregroundStyle(HighlightColorsTokens.label(theme)).padding(.bottom, Tokens.Spacing.s1)
            ForEach(Array(colors.enumerated()), id: \.element.id) { i, color in
                let chosen = color.id == selected
                Button { onChoose(color.id) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color.color)
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .strokeBorder(HighlightColorsTokens.edge(theme), lineWidth: 1))
                            .frame(width: 22, height: 22)
                        color.name.font(.body)
                            .foregroundStyle(isEnabled ? HighlightColorsTokens.name(theme) : HighlightColorsTokens.disabled(theme))
                        Spacer()
                        if chosen {
                            Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(HighlightColorsTokens.check(theme))
                        }
                    }
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(InkReadingPressStyle())
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityValue(Text(verbatim: "\(i + 1) / \(colors.count)"))
            }
        }
    }
}

// MARK: Extra margin

/// The numbers of an extra margin: the width as a share of the page, kept between 10 and 100 percent in 10 % steps.
public enum InkMarginWidth {
    public static func step(_ share: Double, up: Bool) -> Double {
        min(1, max(0.1, ((share * 10).rounded() + (up ? 1 : -1)) / 10))
    }
}

/// Extra margin (group 6, element 12), the pull handle on the page edge: its grip, adjustable for VoiceOver ("Extra
/// margin, 40 percent of the page, adjustable", `label` and `value`). The paper beside the page is `InkMarginPaper`.
public struct InkMarginHandle: View {
    let label: Text
    let value: Text
    let onAdjust: (_ wider: Bool) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public init(label: Text, value: Text, onAdjust: @escaping (_ wider: Bool) -> Void) {
        self.label = label
        self.value = value
        self.onAdjust = onAdjust
    }

    public var body: some View {
        let shape = Capsule()
        VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(isEnabled ? ExtraMarginTokens.grip(colors) : ExtraMarginTokens.disabled(colors)).frame(width: 10, height: 2)
            }
        }
        .frame(width: 20, height: 56)
        .background(shape.fill(ExtraMarginTokens.handle(colors)))
        .overlay(shape.strokeBorder(isEnabled ? ExtraMarginTokens.handleEdge(colors) : ExtraMarginTokens.disabled(colors), lineWidth: 1))
        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget + 16)
        .contentShape(Rectangle())
        .modifier(InkFocusRing(shape: shape, color: ExtraMarginTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            switch direction {
            case .increment: onAdjust(true)
            case .decrement: onAdjust(false)
            @unknown default: break
            }
        }
    }
}

/// The margin's own paper, its lines and the lasso line where it joins the page (on the leading edge).
public struct InkMarginPaper: View {
    let lineGap: CGFloat

    @Environment(\.inkColors) private var colors

    public init(lineGap: CGFloat = 28) {
        self.lineGap = lineGap
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            ExtraMarginTokens.paper(colors)
            InkMarginLines(gap: lineGap).stroke(ExtraMarginTokens.lines(colors), lineWidth: 1)
            Rectangle().fill(ExtraMarginTokens.join(colors)).frame(width: 2)
        }
        .accessibilityHidden(true)
    }
}

private struct InkMarginLines: Shape {
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y = gap
        while y < rect.height {
            p.move(to: CGPoint(x: rect.minX, y: y))
            p.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += gap
        }
        return p
    }
}

// MARK: Excerpt

/// Excerpt (group 6, element 13): the clipping as it is on the page's paper, and the footer that names the source
/// and opens it; a missing source is dimmed with the words. VoiceOver: "Excerpt, image: … From Mechanics, page 112,
/// link." (`spoken`).
public struct InkExcerpt: View {
    let clipping: Image
    let source: Text
    let isMissing: Bool
    let spoken: Text
    let onSource: () -> Void

    @Environment(\.inkColors) private var colors

    public init(clipping: Image, source: Text, isMissing: Bool = false, spoken: Text, onSource: @escaping () -> Void) {
        self.clipping = clipping
        self.source = source
        self.isMissing = isMissing
        self.spoken = spoken
        self.onSource = onSource
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        VStack(spacing: 0) {
            clipping.resizable().scaledToFit()
                .frame(maxWidth: .infinity)
                .background(ExcerptTokens.clip(colors))
                .accessibilityHidden(true)
            Button(action: onSource) {
                HStack(spacing: 4) {
                    Image(systemName: isMissing ? "link.badge.plus" : "link").font(.caption)
                    source.font(.caption)
                }
                .foregroundStyle(isMissing ? ExcerptTokens.disabled(colors) : ExcerptTokens.source(colors))
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .padding(.horizontal, Tokens.Spacing.s2)
                .background(ExcerptTokens.footer(colors))
                .contentShape(Rectangle())
            }
            .buttonStyle(InkReadingPressStyle())
            .disabled(isMissing)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(ExcerptTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isMissing ? [] : .isLink)
    }
}

// MARK: PDF form field

/// PDF form field (group 6, element 14): the edge we draw around one of PDFKit's widgets while Highlight fields is on,
/// the doubled edge with its ring on the focused field, and a signature field's dashed edge. PDFKit keeps the field's
/// own editing and accessibility; the field keeps the PDF's box.
public struct InkFormFieldFrame: View {
    let isFocused: Bool
    let isSignature: Bool
    let isShown: Bool

    @Environment(\.inkColors) private var colors

    public init(isFocused: Bool = false, isSignature: Bool = false, isShown: Bool = true) {
        self.isFocused = isFocused
        self.isSignature = isSignature
        self.isShown = isShown
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        ZStack {
            if isShown || isFocused {
                if isSignature {
                    shape.strokeBorder(PdfFormFieldTokens.disabled(colors), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                } else {
                    shape.strokeBorder(PdfFormFieldTokens.edge(colors), lineWidth: isFocused ? 2 : 1)
                }
            }
            if isFocused {
                shape.inset(by: -4).stroke(PdfFormFieldTokens.focus(colors), lineWidth: 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: ePub reader settings

/// ePub reader settings (group 6, element 15), a page color: the color with its Aa sample in the reading text color,
/// its edge, and the accent ring around the chosen one. VoiceOver: "Sepia, page color, selected, 2 of 4" (`label`).
public struct InkPageColorOption: View {
    let page: Color
    let ink: Color
    let label: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(page: Color, ink: Color, label: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.page = page
        self.ink = ink
        self.label = label
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        let shape = Circle()
        Button(action: action) {
            Text(verbatim: "Aa").font(.headline).foregroundStyle(ink)
                .frame(width: 48, height: 48)
                .background(shape.fill(page))
                .overlay(shape.strokeBorder(EpubReaderSettingsTokens.swatchEdge(colors), lineWidth: 1))
                .overlay { if isChosen { shape.inset(by: -4).stroke(EpubReaderSettingsTokens.chosen(colors), lineWidth: 2.5) } }
                .frame(width: 60, height: 60)
        }
        .buttonStyle(InkReadingPressStyle())
        .modifier(InkFocusRing(shape: shape, color: EpubReaderSettingsTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A reading choice (a typeface, columns): the sunken option, the chosen one with its accent edge. Dimmed where it
/// can't apply (two columns on a narrow screen).
public struct InkReaderOption: View {
    let label: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.label = label
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            label.font(.subheadline)
                .foregroundStyle(isEnabled ? EpubReaderSettingsTokens.text(colors) : EpubReaderSettingsTokens.disabled(colors))
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                .background(shape.fill(EpubReaderSettingsTokens.option(colors)))
                .overlay { if isChosen { shape.strokeBorder(EpubReaderSettingsTokens.chosen(colors), lineWidth: 2) } }
        }
        .buttonStyle(InkReadingPressStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: Look up card

/// A way on from a Look up card: Search this book (6 results), Your notes, Search the web; dimmed with why (offline).
public struct InkLookUpAction: Identifiable {
    public let id: String
    let label: Text
    let detail: Text?
    let isAvailable: Bool
    let action: () -> Void

    public init(_ id: String, label: Text, detail: Text? = nil, isAvailable: Bool = true, action: @escaping () -> Void) {
        self.id = id
        self.label = label
        self.detail = detail
        self.isAvailable = isAvailable
        self.action = action
    }
}

/// Look up card (group 6, element 16): the word and what it is, the meaning, the ways on and Close. A footnote or a
/// translation uses the same card with its own actions.
public struct InkLookUpCard: View {
    let word: Text
    let meta: Text?
    let text: Text
    let actions: [InkLookUpAction]
    let closeLabel: Text
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    public init(word: Text, meta: Text? = nil, text: Text, actions: [InkLookUpAction], closeLabel: Text, onClose: @escaping () -> Void) {
        self.word = word
        self.meta = meta
        self.text = text
        self.actions = actions
        self.closeLabel = closeLabel
        self.onClose = onClose
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    word.font(.title3.weight(.semibold)).foregroundStyle(LookUpCardTokens.word(colors))
                    if let meta { meta.font(.footnote).foregroundStyle(LookUpCardTokens.meta(colors)) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onClose) { Image(systemName: "xmark").font(.body.weight(.semibold)) }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: LookUpCardTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: LookUpCardTokens.disabled(colors), focus: LookUpCardTokens.focus(colors)))
                    .accessibilityLabel(closeLabel)
            }
            text.font(.body).foregroundStyle(LookUpCardTokens.text(colors))
            ForEach(actions) { action in
                Button(action: action.action) {
                    HStack {
                        action.label
                        Spacer()
                        if let detail = action.detail { detail.font(.footnote) }
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(action.isAvailable ? LookUpCardTokens.action(colors) : LookUpCardTokens.disabled(colors))
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .strokeBorder(LookUpCardTokens.actionEdge(colors), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(InkReadingPressStyle())
                .disabled(!action.isAvailable)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(LookUpCardTokens.card(colors)))
        .overlay(shape.strokeBorder(LookUpCardTokens.edge(colors), lineWidth: 1))
    }
}
