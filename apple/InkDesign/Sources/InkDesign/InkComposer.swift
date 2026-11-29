// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Composer (design/elements/composer.json, group 1 Controls). Apple step: own style, a SwiftUI TextField(axis:
// .vertical) with .textFieldStyle(.plain) inside our capsule, with our microphone and Send. On iOS 26 the bar behind it
// is Liquid Glass; the field itself stays solid so its edge keeps 3:1. VoiceOver: "Ask about your notes, text field";
// "Dictate, button"; with text "Send, button". The quick-add bar (todo.txt, calendar.txt, New task) is a variant.
// HIG: Text fields, Buttons.

/// The chat field: type, or tap the microphone; the microphone becomes Send as soon as there is text.
public struct InkComposer: View {
    @Binding private var text: String
    private let prompt: Text
    private let sendLabel: Text
    private let dictateLabel: Text
    private let onSend: () -> Void
    private let onDictate: (() -> Void)?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @FocusState private var focused: Bool

    /// - Parameter onDictate: nil hides the microphone (Send shows, dimmed, until there is text).
    public init(
        _ prompt: Text,
        text: Binding<String>,
        sendLabel: Text,
        dictateLabel: Text,
        onSend: @escaping () -> Void,
        onDictate: (() -> Void)? = nil
    ) {
        _text = text
        self.prompt = prompt
        self.sendLabel = sendLabel
        self.dictateLabel = dictateLabel
        self.onSend = onSend
        self.onDictate = onDictate
    }

    private var hasText: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    public var body: some View {
        let motion = InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
        let target = motion.hitTarget
        HStack(alignment: .bottom, spacing: Tokens.Spacing.s2) {
            TextField(text: $text, prompt: prompt.foregroundStyle(ComposerTokens.placeholder(colors)), axis: .vertical) { prompt }
                .textFieldStyle(.plain)
                .lineLimit(1...6)
                .foregroundStyle(isEnabled ? ComposerTokens.value(colors) : ComposerTokens.disabled(colors))
                .tint(ComposerTokens.sendFill(colors))
                .focused($focused)
                .accessibilityLabel(prompt)
                .padding(.vertical, Tokens.Spacing.s2 + 2)
                .padding(.leading, Tokens.Spacing.s3)
            ZStack {
                if hasText || onDictate == nil {
                    Button(action: send) {
                        Image(systemName: "arrow.up")
                            .font(.body.weight(.bold))
                            .foregroundStyle(ComposerTokens.sendIcon(colors))
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(hasText && isEnabled ? ComposerTokens.sendFill(colors) : ComposerTokens.disabled(colors)))
                            .frame(width: target, height: target)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!hasText)
                    .accessibilityLabel(sendLabel)
                    .transition(.opacity)
                } else if let onDictate {
                    Button(action: onDictate) {
                        Image(systemName: "mic")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(isEnabled ? ComposerTokens.mic(colors) : ComposerTokens.disabled(colors))
                            .frame(width: target, height: target)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(dictateLabel)
                    .transition(.opacity)
                }
            }
            .animation(motion.change(Tokens.Motion.crossfade), value: hasText)
        }
        .background(InkComposerField.shape.fill(ComposerTokens.field(colors)))
        .overlay(InkComposerField.shape.strokeBorder(isEnabled ? ComposerTokens.edge(colors) : ComposerTokens.disabled(colors), lineWidth: 1))
        .modifier(InkFocusRing(shape: InkComposerField.shape, color: ComposerTokens.focus(colors), isFocused: focused && !eink))
        .contentShape(InkComposerField.shape)
        .simultaneousGesture(TapGesture().onEnded { if isEnabled { focused = true } })
    }

    private func send() {
        guard hasText else { return }
        onSend()
    }
}

/// The quick-add bar of todo.txt, calendar.txt and New task: a plus, the line as it will be written, and Add.
public struct InkQuickAddBar: View {
    @Binding private var text: String
    private let prompt: Text
    private let addLabel: Text
    private let onAdd: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.inkEInk) private var eink

    public init(_ prompt: Text, text: Binding<String>, addLabel: Text, onAdd: @escaping () -> Void) {
        _text = text
        self.prompt = prompt
        self.addLabel = addLabel
        self.onAdd = onAdd
    }

    public var body: some View {
        let empty = text.trimmingCharacters(in: .whitespaces).isEmpty
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "plus")
                .foregroundStyle(ComposerTokens.add(colors))
                .accessibilityHidden(true)
            TextField(text: $text, prompt: prompt.foregroundStyle(ComposerTokens.placeholder(colors))) { prompt }
                .textFieldStyle(.plain)
                .foregroundStyle(ComposerTokens.value(colors))
                .tint(ComposerTokens.add(colors))
                .onSubmit { if !empty { onAdd() } }
                .accessibilityLabel(prompt)
            Button(action: onAdd) {
                addLabel
                    .font(.body.weight(.semibold))
                    .foregroundStyle(empty || !isEnabled ? ComposerTokens.disabled(colors) : ComposerTokens.add(colors))
                    .frame(minWidth: Tokens.Size.hitTarget, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(empty)
        }
        .padding(.leading, Tokens.Spacing.s3)
        .background(InkComposerField.shape.fill(ComposerTokens.field(colors)))
        .overlay(InkComposerField.shape.strokeBorder(ComposerTokens.edge(colors), lineWidth: 1))
    }
}

enum InkComposerField {
    static let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
}
