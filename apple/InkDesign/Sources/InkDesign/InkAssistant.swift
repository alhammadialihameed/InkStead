// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 8 Recording and assistant, the other four: Assistant messages, Recognition result, Ask card and Note views
// panel (design/elements/*.json). iOS has no control for them; they are our own views from the element tokens, with
// the system's TextField for typing. The same names as on Android and HarmonyOS.

// MARK: Assistant messages

/// Assistant messages (group 8, element 4), one message: yours on the accent tint, an answer raised with its edge and
/// its meta line ("Answered on this device, 10:42") and an optional "Leaves this device" badge for an answer from your
/// own key or server. `extra` holds sources, a voice note's player or a photo. VoiceOver reads `spoken`
/// ("You: What does the period depend on?" or "Answer: …").
public struct InkMessageBubble<Extra: View>: View {
    let text: Text
    let isMine: Bool
    let meta: Text?
    let badge: Text?
    let spoken: Text
    let extra: Extra

    @Environment(\.inkColors) private var colors

    public init(text: Text, isMine: Bool, meta: Text? = nil, badge: Text? = nil, spoken: Text,
                @ViewBuilder extra: () -> Extra) {
        self.text = text
        self.isMine = isMine
        self.meta = meta
        self.badge = badge
        self.spoken = spoken
        self.extra = extra()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: isMine ? .trailing : .leading, spacing: Tokens.Spacing.s2) {
            text.font(.body)
                .foregroundStyle(isMine ? AssistantMessagesTokens.mineText(colors) : AssistantMessagesTokens.text(colors))
            extra
            if meta != nil || badge != nil {
                HStack(spacing: Tokens.Spacing.s2) {
                    if let badge {
                        badge.font(.caption.weight(.semibold)).foregroundStyle(AssistantMessagesTokens.badge(colors))
                            .padding(.horizontal, Tokens.Spacing.s2).padding(.vertical, 2)
                            .background(Capsule().fill(AssistantMessagesTokens.badgeFill(colors)))
                    }
                    if let meta { meta.font(.caption).foregroundStyle(AssistantMessagesTokens.meta(colors)) }
                }
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(isMine ? AssistantMessagesTokens.mine(colors) : AssistantMessagesTokens.answer(colors)))
        .overlay { if !isMine { shape.strokeBorder(AssistantMessagesTokens.answerEdge(colors), lineWidth: 1) } }
        .frame(maxWidth: .infinity, alignment: isMine ? .trailing : .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(spoken)
    }
}

/// A numbered source in an answer or a note view: "1" on its tinted fill, a link that opens the spot or plays the
/// moment. VoiceOver: "Source 1, Lab 4, page 2, link." (`label`).
public struct InkSourceNumber: View {
    /// Where the source sits: an answer in Ask, or a note view.
    public enum Place: Sendable { case message, view }

    let number: Int
    let label: Text
    let place: Place
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    public init(_ number: Int, label: Text, place: Place = .message, action: @escaping () -> Void) {
        self.number = number
        self.label = label
        self.place = place
        self.action = action
    }

    public var body: some View {
        let fill = place == .message ? AssistantMessagesTokens.sourceFill(colors) : NoteViewsPanelTokens.sourceFill(colors)
        let word = place == .message ? AssistantMessagesTokens.source(colors) : NoteViewsPanelTokens.source(colors)
        let focus = place == .message ? AssistantMessagesTokens.focus(colors) : NoteViewsPanelTokens.focus(colors)
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Button(action: action) {
            Text(verbatim: "\(number)").font(.caption.weight(.semibold).monospacedDigit()).foregroundStyle(word)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(shape.fill(fill))
                .frame(minWidth: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget,
                       minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: focus, isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(.isLink)
    }
}

// MARK: Recognition result

/// The text of a recognition with its unsure word, by character offsets. Pure, for the tests.
public enum InkRecognitionText {
    /// `text` split at the unsure word (`start` up to `end`); out of range gives everything before.
    public static func split(_ text: String, start: Int, end: Int) -> (before: String, unsure: String, after: String) {
        let parts = InkTranscriptWord.split(text, start: start, end: end)
        return (parts.before, parts.word, parts.after)
    }
}

/// Recognition result (group 8, element 5): the recognized text with the unsure word on a wavy warning underline, the
/// hint and its alternatives as chips (the picked one with its fill, edge and check), then Insert into note and Copy.
/// Without text (`found` false) Insert and Copy are dimmed. VoiceOver: "Recognized text. …", the chips "length,
/// button, 1 of 3", picked "selected".
public struct InkRecognitionCard: View {
    let title: Text
    let text: String
    let unsure: (start: Int, end: Int)?
    let hint: Text?
    let alternatives: [String]
    let picked: Int?
    let insertLabel: Text
    let copyLabel: Text
    let found: Bool
    let onPick: (Int) -> Void
    let onInsert: () -> Void
    let onCopy: () -> Void

    @Environment(\.inkColors) private var colors

    public init(title: Text, text: String, unsure: (start: Int, end: Int)? = nil, hint: Text? = nil,
                alternatives: [String] = [], picked: Int? = nil, insertLabel: Text, copyLabel: Text, found: Bool = true,
                onPick: @escaping (Int) -> Void, onInsert: @escaping () -> Void, onCopy: @escaping () -> Void) {
        self.title = title
        self.text = text
        self.unsure = unsure
        self.hint = hint
        self.alternatives = alternatives
        self.picked = picked
        self.insertLabel = insertLabel
        self.copyLabel = copyLabel
        self.found = found
        self.onPick = onPick
        self.onInsert = onInsert
        self.onCopy = onCopy
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            title.font(.headline).foregroundStyle(RecognitionResultTokens.title(colors)).accessibilityAddTraits(.isHeader)
            recognized.font(.body)
            if let hint { hint.font(.footnote).foregroundStyle(RecognitionResultTokens.hint(colors)) }
            if !alternatives.isEmpty {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(Array(alternatives.enumerated()), id: \.offset) { i, word in
                        alternative(word, at: i)
                    }
                }
            }
            HStack(spacing: Tokens.Spacing.s2) {
                Button(action: onInsert) { insertLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: RecognitionResultTokens.insert(colors),
                                                     label: RecognitionResultTokens.insertLabel(colors),
                                                     disabledFill: RecognitionResultTokens.disabledFill(colors),
                                                     disabledLabel: RecognitionResultTokens.disabled(colors),
                                                     focus: RecognitionResultTokens.focus(colors)))
                Button(action: onCopy) { copyLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: RecognitionResultTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: RecognitionResultTokens.disabled(colors),
                                                     focus: RecognitionResultTokens.focus(colors)))
            }
            .disabled(!found)
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(RecognitionResultTokens.card(colors)))
        .overlay(shape.strokeBorder(RecognitionResultTokens.edge(colors), lineWidth: 1))
    }

    private var recognized: Text {
        let color = RecognitionResultTokens.text(colors)
        guard let unsure else { return Text(verbatim: text).foregroundColor(color) }
        let parts = InkRecognitionText.split(text, start: unsure.start, end: unsure.end)
        var word = AttributedString(parts.unsure)
        word.foregroundColor = color
        word.underlineStyle = Text.LineStyle(pattern: .dot, color: RecognitionResultTokens.unsure(colors))
        return Text(verbatim: parts.before).foregroundColor(color) + Text(word) + Text(verbatim: parts.after).foregroundColor(color)
    }

    private func alternative(_ word: String, at i: Int) -> some View {
        let chosen = picked == i
        return Button { onPick(i) } label: {
            HStack(spacing: Tokens.Spacing.s1) {
                if chosen { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                Text(verbatim: word)
            }
            .font(.subheadline)
            .foregroundStyle(chosen ? RecognitionResultTokens.pickedLabel(colors) : RecognitionResultTokens.altLabel(colors))
            .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
            .background(Capsule().fill(chosen ? RecognitionResultTokens.picked(colors) : .clear))
            .overlay(Capsule().strokeBorder(chosen ? RecognitionResultTokens.pickedEdge(colors) : RecognitionResultTokens.altEdge(colors),
                                            lineWidth: chosen ? 1.5 : 1))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .accessibilityValue(Text(verbatim: "\(i + 1) / \(alternatives.count)"))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

// MARK: Ask card

/// Ask card (group 8, element 6): next to a selection, its title, three suggestions, the field with Send, the line that
/// says what is read and where it runs, then the answer as it streams (with a caret) and its source, and Put on page.
/// Send is dimmed while the field is empty. VoiceOver: "Ask about this, dialog"; the answer is read when it is done.
/// `isModal` is off only where the card sits inline among other content (the gallery), as the alert card does there.
public struct InkAskCard: View {
    let title: Text
    let suggestions: [String]
    @Binding var question: String
    let placeholder: Text
    let sendLabel: Text
    let reads: Text
    let answer: String
    let isStreaming: Bool
    let source: Text?
    let primaryLabel: Text
    let onSuggestion: (String) -> Void
    let onSend: () -> Void
    let onPrimary: () -> Void
    let isModal: Bool

    @Environment(\.inkColors) private var colors
    @FocusState private var fieldFocused: Bool

    public init(title: Text, suggestions: [String], question: Binding<String>, placeholder: Text, sendLabel: Text, reads: Text,
                answer: String = "", isStreaming: Bool = false, source: Text? = nil, primaryLabel: Text,
                onSuggestion: @escaping (String) -> Void, onSend: @escaping () -> Void, onPrimary: @escaping () -> Void,
                isModal: Bool = true) {
        self.isModal = isModal
        self.title = title
        self.suggestions = suggestions
        _question = question
        self.placeholder = placeholder
        self.sendLabel = sendLabel
        self.reads = reads
        self.answer = answer
        self.isStreaming = isStreaming
        self.source = source
        self.primaryLabel = primaryLabel
        self.onSuggestion = onSuggestion
        self.onSend = onSend
        self.onPrimary = onPrimary
    }

    /// Send works once something is typed.
    public static func canSend(_ question: String) -> Bool {
        !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        let field = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            title.font(.headline).foregroundStyle(AskCardTokens.title(colors)).accessibilityAddTraits(.isHeader)
            if answer.isEmpty {
                ForEach(suggestions, id: \.self) { s in
                    Button { onSuggestion(s) } label: {
                        Text(verbatim: s).font(.subheadline).foregroundStyle(AskCardTokens.chipLabel(colors))
                            .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
                            .overlay(Capsule().strokeBorder(AskCardTokens.chipEdge(colors), lineWidth: 1))
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(InkPressButtonStyle())
                }
                HStack(spacing: Tokens.Spacing.s2) {
                    TextField(text: $question, prompt: placeholder.foregroundColor(AskCardTokens.placeholder(colors))) { placeholder }
                        .focused($fieldFocused)
                        .foregroundStyle(AskCardTokens.value(colors))
                        .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: Tokens.Size.hitTarget)
                        .background(field.fill(AskCardTokens.field(colors)))
                        .overlay(field.strokeBorder(AskCardTokens.fieldEdge(colors), lineWidth: fieldFocused ? 2 : 1))
                        .onSubmit { if Self.canSend(question) { onSend() } }
                    let ready = Self.canSend(question)
                    Button(action: onSend) {
                        Image(systemName: "arrow.up").font(.headline)
                            .foregroundStyle(ready ? AskCardTokens.sendIcon(colors) : AskCardTokens.sendDisabledIcon(colors))
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .background(Circle().fill(ready ? AskCardTokens.send(colors) : AskCardTokens.sendDisabled(colors)))
                    }
                    .buttonStyle(InkPressButtonStyle())
                    .disabled(!ready)
                    .accessibilityLabel(sendLabel)
                }
            } else {
                (Text(verbatim: answer) + Text(verbatim: isStreaming ? " ▍" : ""))
                    .font(.body).foregroundStyle(AskCardTokens.answer(colors))
                if let source { source.font(.footnote).foregroundStyle(AskCardTokens.source(colors)) }
                if !isStreaming {
                    Button(action: onPrimary) { primaryLabel }
                        .buttonStyle(InkTokenButtonStyle(fill: AskCardTokens.primary(colors), label: AskCardTokens.primaryLabel(colors),
                                                         disabledFill: AskCardTokens.sendDisabled(colors),
                                                         disabledLabel: AskCardTokens.sendDisabledIcon(colors),
                                                         focus: AskCardTokens.focus(colors)))
                }
            }
            reads.font(.caption).foregroundStyle(AskCardTokens.meta(colors))
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(AskCardTokens.card(colors)))
        .overlay(shape.strokeBorder(AskCardTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isModal ? .isModal : [])
    }
}

// MARK: Note views panel

/// Note views panel (group 8, element 7), a view tab: a capsule; the chosen one has its fill, mark and label.
/// VoiceOver: "Key points, tab, selected, 1 of 4" (`position`).
public struct InkViewTab: View {
    let label: Text
    let isSelected: Bool
    let position: Text?
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(_ label: Text, isSelected: Bool, position: Text? = nil, action: @escaping () -> Void) {
        self.label = label
        self.isSelected = isSelected
        self.position = position
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            label.font(.subheadline.weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? NoteViewsPanelTokens.tabSelectedLabel(colors) : NoteViewsPanelTokens.tab(colors))
                .padding(.horizontal, Tokens.Spacing.s3).frame(minHeight: 32)
                .background(Capsule().fill(isSelected ? NoteViewsPanelTokens.tabSelected(colors) : .clear))
                .overlay { if isSelected { Capsule().strokeBorder(NoteViewsPanelTokens.tabMark(colors), lineWidth: 1.5) } }
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Capsule(), color: NoteViewsPanelTokens.focus(colors), isFocused: isFocused))
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityValue(position ?? Text(verbatim: ""))
    }
}

/// An action item of a note view: its check box and text, struck through when done. VoiceOver: "Bring the stopwatch,
/// not done, button" (`state`).
public struct InkViewActionItem: View {
    let text: Text
    let isDone: Bool
    let state: Text
    let onToggle: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ text: Text, isDone: Bool, state: Text, onToggle: @escaping () -> Void) {
        self.text = text
        self.isDone = isDone
        self.state = state
        self.onToggle = onToggle
    }

    public var body: some View {
        let box = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Button(action: onToggle) {
            HStack(spacing: Tokens.Spacing.s3) {
                ZStack {
                    box.fill(isDone ? NoteViewsPanelTokens.check(colors) : .clear)
                    box.strokeBorder(isDone ? NoteViewsPanelTokens.check(colors) : NoteViewsPanelTokens.checkEdge(colors), lineWidth: 1.5)
                    if isDone {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(NoteViewsPanelTokens.checkIcon(colors))
                    }
                }
                .frame(width: 20, height: 20)
                text.font(.body).foregroundStyle(NoteViewsPanelTokens.text(colors)).strikethrough(isDone)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .accessibilityValue(state)
    }
}

/// The notice of a view whose notes changed: the icon, the words and Update.
public struct InkViewStaleNotice: View {
    let text: Text
    let actionLabel: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(_ text: Text, actionLabel: Text, action: @escaping () -> Void) {
        self.text = text
        self.actionLabel = actionLabel
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(NoteViewsPanelTokens.staleIcon(colors))
                .accessibilityHidden(true)
            text.font(.footnote).foregroundStyle(NoteViewsPanelTokens.staleText(colors)).frame(maxWidth: .infinity, alignment: .leading)
            Button(action: action) { actionLabel }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: NoteViewsPanelTokens.action(colors), disabledFill: nil,
                                                 disabledLabel: NoteViewsPanelTokens.disabled(colors),
                                                 focus: NoteViewsPanelTokens.focus(colors)))
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .background(shape.fill(NoteViewsPanelTokens.stale(colors)))
        .accessibilityElement(children: .contain)
    }
}
