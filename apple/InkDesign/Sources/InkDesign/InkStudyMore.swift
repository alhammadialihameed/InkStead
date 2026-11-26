// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 7 Study and tasks, the other three: Card mark, Writing pad and Task row (design/elements/*.json). The card
// mark sits in the canvas's overlay and the writing pad holds the screen's ink canvas; the task row's box is the
// Checkbox element's InkCheckbox (iOS has no checkbox, #236), apart from the words that open the task. Colors only
// from the element tokens.

// MARK: Card mark

/// Card mark (group 7, element 8): the small mark in the page's margin next to strokes that became a flashcard, with
/// its ring while its popover is open. `untinted` (dark pages, e-ink) uses the lasso set so it never takes the page's
/// accent for ink. VoiceOver: "Flashcard, Physics, due tomorrow, button." (`spoken`).
public struct InkCardMark: View {
    let spoken: Text
    let isOpen: Bool
    let untinted: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public static let side: CGFloat = 22

    public init(spoken: Text, isOpen: Bool = false, untinted: Bool = false, action: @escaping () -> Void) {
        self.spoken = spoken
        self.isOpen = isOpen
        self.untinted = untinted
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        Button(action: action) {
            Image(systemName: "rectangle.on.rectangle").font(.system(size: 11, weight: .bold))
                .foregroundStyle(untinted ? CardMarkTokens.iconUntinted(colors) : CardMarkTokens.icon(colors))
                .frame(width: Self.side, height: Self.side)
                .background(shape.fill(untinted ? CardMarkTokens.fillUntinted(colors) : CardMarkTokens.fill(colors)))
                .overlay {
                    if isOpen {
                        shape.inset(by: -3).stroke(untinted ? CardMarkTokens.ringUntinted(colors) : CardMarkTokens.ring(colors), lineWidth: 2)
                    }
                }
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: untinted ? CardMarkTokens.focusUntinted(colors) : CardMarkTokens.focus(colors),
                               isFocused: isFocused))
        .accessibilityLabel(spoken)
    }
}

/// The card mark's popover: the deck, when the card is due and how the last review went, then Review now (dimmed for a
/// suspended card) and Open card.
public struct InkCardMarkPanel: View {
    let deck: Text
    let status: Text
    let reviewLabel: Text
    let openLabel: Text
    let canReview: Bool
    let onReview: () -> Void
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors

    public init(deck: Text, status: Text, reviewLabel: Text, openLabel: Text, canReview: Bool = true,
                onReview: @escaping () -> Void, onOpen: @escaping () -> Void) {
        self.deck = deck
        self.status = status
        self.reviewLabel = reviewLabel
        self.openLabel = openLabel
        self.canReview = canReview
        self.onReview = onReview
        self.onOpen = onOpen
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            deck.font(.headline).foregroundStyle(CardMarkTokens.title(colors))
            status.font(.footnote).foregroundStyle(CardMarkTokens.text(colors))
            HStack(spacing: Tokens.Spacing.s2) {
                Button(action: onReview) { reviewLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: CardMarkTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: CardMarkTokens.actionDisabled(colors), focus: CardMarkTokens.focus(colors)))
                    .disabled(!canReview)
                Button(action: onOpen) { openLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: CardMarkTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: CardMarkTokens.actionDisabled(colors), focus: CardMarkTokens.focus(colors)))
            }
        }
        .padding(Tokens.Spacing.s3)
    }
}

// MARK: Writing pad

/// Writing pad (group 7, element 9): ruled paper that saves nothing, its title with "Not saved", Clear (dimmed while
/// empty), the placeholder while empty and the screen's ink canvas (`canvas`). VoiceOver: "Scratch area, not saved.
/// Writing area." then "Clear, button."
public struct InkWritingPad<Canvas: View>: View {
    let title: Text
    let notSaved: Text
    let placeholder: Text
    let clearLabel: Text
    let isEmpty: Bool
    let onClear: () -> Void
    let canvas: Canvas

    @Environment(\.inkColors) private var colors

    public static var lineGap: CGFloat { 32 }

    public init(title: Text, notSaved: Text, placeholder: Text, clearLabel: Text, isEmpty: Bool, onClear: @escaping () -> Void,
                @ViewBuilder canvas: () -> Canvas) {
        self.title = title
        self.notSaved = notSaved
        self.placeholder = placeholder
        self.clearLabel = clearLabel
        self.isEmpty = isEmpty
        self.onClear = onClear
        self.canvas = canvas()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack {
                (title.foregroundColor(WritingPadTokens.title(colors)) + Text(verbatim: "  ")
                    + notSaved.foregroundColor(WritingPadTokens.note(colors)))
                    .font(.subheadline)
                Spacer()
                Button(action: onClear) { clearLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: WritingPadTokens.clear(colors), disabledFill: nil,
                                                     disabledLabel: WritingPadTokens.disabled(colors), focus: WritingPadTokens.focus(colors)))
                    .disabled(isEmpty)
            }
            ZStack {
                WritingPadTokens.paper(colors)
                InkRuledLines(gap: Self.lineGap).stroke(WritingPadTokens.line(colors), lineWidth: 1)
                if isEmpty {
                    placeholder.font(.body).foregroundStyle(WritingPadTokens.placeholder(colors)).accessibilityHidden(true)
                }
                canvas
            }
            .frame(minHeight: 120)
            .clipShape(shape)
            .overlay(shape.strokeBorder(WritingPadTokens.edge(colors), lineWidth: 1))
        }
    }
}

/// The ruled lines of a writing pad, `gap` apart.
struct InkRuledLines: Shape {
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y = gap
        while y < rect.height {
            p.move(to: CGPoint(x: rect.minX, y: rect.minY + y))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + y))
            y += gap
        }
        return p
    }
}

// MARK: Task row

/// Task row (group 7, element 10): the checkbox (the Checkbox element), the task's words (muted and struck through when
/// done) that open the task, and under them the date (overdue in danger with the word), priority and +projects and
/// @contexts. VoiceOver: the title then the meta, and "Checkbox, double-tap to mark as done" on the box.
public struct InkTaskRow: View {
    let title: Text
    @Binding var isDone: Bool
    let checkLabel: Text
    let date: Text?
    let isOverdue: Bool
    let priority: Text?
    let tags: [String]
    let onOpen: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ title: Text, isDone: Binding<Bool>, checkLabel: Text, date: Text? = nil, isOverdue: Bool = false,
                priority: Text? = nil, tags: [String] = [], onOpen: @escaping () -> Void) {
        self.title = title
        _isDone = isDone
        self.checkLabel = checkLabel
        self.date = date
        self.isOverdue = isOverdue
        self.priority = priority
        self.tags = tags
        self.onOpen = onOpen
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
            InkCheckbox(isOn: $isDone, label: checkLabel)
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.body).strikethrough(isDone)
                        .foregroundStyle(!isEnabled ? TaskRowTokens.disabled(colors) : isDone ? TaskRowTokens.titleDone(colors)
                                         : TaskRowTokens.title(colors))
                    if date != nil || priority != nil || !tags.isEmpty {
                        HStack(spacing: Tokens.Spacing.s2) {
                            if let date {
                                date.foregroundStyle(isOverdue && !isDone ? TaskRowTokens.overdue(colors) : TaskRowTokens.meta(colors))
                            }
                            if let priority { priority.foregroundStyle(TaskRowTokens.priority(colors)) }
                            ForEach(tags, id: \.self) { tag in
                                Text(verbatim: tag).foregroundStyle(TaskRowTokens.tag(colors))
                            }
                        }
                        .font(.footnote)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(InkPressButtonStyle())
            .accessibilityElement(children: .combine)
        }
    }
}
