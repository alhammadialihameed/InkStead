// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Text field (design/elements/text-field.json, group 1 Controls). Apple step: own style, a SwiftUI TextField with
// .textFieldStyle(.plain) inside InkTextField, our own view that draws the fill, edge, label, hint and error
// (TextFieldStyle can't be implemented publicly); SecureField for passwords. Kept from TextField: typing, selection,
// autocorrect, Dynamic Type and the text field trait. VoiceOver: "Server address, text field, sync.inkstead.org. The
// address of your own sync server." HIG: Text fields.

/// The strength of a new password, shown as a three-part bar with the strength in words beside it.
public enum InkPasswordStrength: Int, CaseIterable, Sendable {
    case weak = 1, fair, strong
}

/// The design system's Text field: the label above, always visible; a placeholder that only gives an example; a hint
/// under it, which an error replaces.
public struct InkTextField: View {
    public enum Kind: Sendable {
        /// One line; the clear button shows while typing when there is text.
        case plain
        /// Hidden characters with a show button.
        case password
        /// Grows with the text up to six lines, then scrolls.
        case multiline
    }

    @Binding private var text: String
    private let label: Text
    private let prompt: Text?
    private let hint: Text?
    private let error: Text?
    private let separateError: Bool
    private let kind: Kind
    private let optional: Text?
    private let strength: (InkPasswordStrength, Text)?
    private let leftToRight: Bool
    private let focus: FocusState<Bool>.Binding?
    private let labelHidden: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @FocusState private var focused: Bool
    @State private var showsPassword = false

    /// - Parameters:
    ///   - optional: "Optional", after the label, for a template field that may stay empty.
    ///   - strength: for a new password, its strength and the word for it.
    ///   - leftToRight: a value in a left-to-right script (an address, a password) stays left to right in Arabic.
    ///   - focus: the screen's own focus for this field, to move from field to field (`.onSubmit`); nil keeps it inside.
    public init(
        _ label: Text,
        text: Binding<String>,
        prompt: Text? = nil,
        hint: Text? = nil,
        error: Text? = nil,
        separateError: Bool = false,
        kind: Kind = .plain,
        optional: Text? = nil,
        strength: (InkPasswordStrength, Text)? = nil,
        leftToRight: Bool = false,
        focus: FocusState<Bool>.Binding? = nil,
        labelHidden: Bool = false
    ) {
        self.labelHidden = labelHidden
        _text = text
        self.label = label
        self.prompt = prompt
        self.hint = hint
        self.error = error
        self.separateError = separateError
        self.kind = kind
        self.optional = optional
        self.strength = strength
        self.leftToRight = leftToRight
        self.focus = focus
    }

    /// Whether the field has the focus, its own or the screen's.
    private var isFocused: Bool { focus?.wrappedValue ?? focused }

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    public var body: some View {
        let look = InkTextFieldLook.of(enabled: isEnabled, focused: isFocused, error: error != nil, colors)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            // An inline field (a pen's name in the pen box) hides the label; the field still carries it for VoiceOver.
            if !labelHidden {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s1) {
                    label.font(.subheadline.weight(.semibold)).foregroundStyle(look.label)
                        .fixedSize(horizontal: false, vertical: true)
                    if let optional {
                        optional.font(.subheadline).foregroundStyle(look.hint)
                    }
                }
                .accessibilityHidden(true)
            }
            InkTextFieldBox(look: look) {
                HStack(spacing: Tokens.Spacing.s2) {
                    field(look)
                        .environment(\.layoutDirection, leftToRight ? .leftToRight : layoutDirection)
                    trailing(look)
                }
            }
            // A tap anywhere in the box starts typing, not only on the line of text.
            .contentShape(Rectangle())
            // Beside the field's own tap, not instead of it (on the iPad an onTapGesture took the tap away).
            .simultaneousGesture(TapGesture().onEnded {
                guard isEnabled else { return }
                if let focus { focus.wrappedValue = true } else { focused = true }
            })
            .animation(motion.change(Tokens.Motion.crossfade), value: isFocused)
            .animation(motion.change(Tokens.Motion.crossfade), value: error != nil)
            if let strength, kind == .password {
                InkPasswordStrengthBar(strength: strength.0, words: strength.1)
            }
            below(look)
        }
    }

    @Environment(\.layoutDirection) private var layoutDirection

    @ViewBuilder
    private func field(_ look: InkTextFieldLook) -> some View {
        let placeholder = prompt.map { $0.foregroundStyle(look.placeholder) }
        Group {
            switch kind {
            case .plain:
                TextField(text: $text, prompt: placeholder) { label }
            case .multiline:
                TextField(text: $text, prompt: placeholder, axis: .vertical) { label }
                    .lineLimit(1...6)
            case .password:
                if showsPassword {
                    TextField(text: $text, prompt: placeholder) { label }
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                } else {
                    SecureField(text: $text, prompt: placeholder) { label }
                }
            }
        }
        .textFieldStyle(.plain)
        .foregroundStyle(look.value)
        .tint(TextFieldTokens.caret(colors))
        .focused(focus ?? $focused)
        .fixedSize(horizontal: false, vertical: true)
        // The label above is hidden from VoiceOver, so the field carries it: "Server address, text field, …".
        .accessibilityLabel(label)
        .accessibilityHint((separateError ? nil : error) ?? hint ?? Text(verbatim: ""))
    }

    @ViewBuilder
    private func trailing(_ look: InkTextFieldLook) -> some View {
        if kind == .password {
            Button {
                showsPassword.toggle()
            } label: {
                Label(showsPassword ? LocalizedStringKey("Hide password") : LocalizedStringKey("Show password"), systemImage: showsPassword ? "eye.slash" : "eye")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(look.clear)
                    .frame(width: motion.hitTarget, height: motion.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else if kind == .plain {
            // Always in place, shown while typing with text: inserting it as the field takes the focus dropped that
            // focus again on iOS 18 (found on the iPad simulator), and the text no longer shifts when it appears.
            let shows = isFocused && !text.isEmpty
            Button {
                text = ""
            } label: {
                Label("Clear text", systemImage: "xmark.circle.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(look.clear)
                    .frame(width: motion.hitTarget, height: motion.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(shows ? 1 : 0)
            .allowsHitTesting(shows)
            .accessibilityHidden(!shows)
        }
    }

    /// The error, with its icon, replaces the hint; nothing shakes.
    @ViewBuilder
    private func below(_ look: InkTextFieldLook) -> some View {
        if let error {
            Label { error } icon: { Image(systemName: "exclamationmark.circle") }
                .font(.footnote)
                .foregroundStyle(look.error)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
                .accessibilityHidden(!separateError)
        } else if let hint {
            hint
                .font(.footnote)
                .foregroundStyle(look.hint)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
                .accessibilityHidden(true)
        }
    }
}

/// The colors of the field in a state, each from its element token (`text-field-…`).
struct InkTextFieldLook: Equatable {
    let fill: Color
    let edge: Color
    let edgeWidth: CGFloat
    let label: Color
    let value: Color
    let placeholder: Color
    let clear: Color
    let hint: Color
    let error: Color

    static func of(enabled: Bool, focused: Bool, error: Bool, _ c: Tokens.Color) -> InkTextFieldLook {
        guard enabled else {
            let disabled = TextFieldTokens.disabled(c)
            return InkTextFieldLook(
                fill: TextFieldTokens.fillDisabled(c), edge: disabled, edgeWidth: InkTextFieldMetrics.edge, label: disabled,
                value: disabled, placeholder: disabled, clear: disabled, hint: disabled, error: TextFieldTokens.error(c)
            )
        }
        let edge = focused ? TextFieldTokens.focus(c) : error ? TextFieldTokens.error(c) : TextFieldTokens.edge(c)
        return InkTextFieldLook(
            fill: TextFieldTokens.fill(c), edge: edge,
            edgeWidth: focused ? InkTextFieldMetrics.focusEdge : InkTextFieldMetrics.edge,
            label: TextFieldTokens.label(c), value: TextFieldTokens.value(c), placeholder: TextFieldTokens.placeholder(c),
            clear: TextFieldTokens.clear(c), hint: TextFieldTokens.hint(c), error: TextFieldTokens.error(c)
        )
    }
}

enum InkTextFieldMetrics {
    static let edge: CGFloat = 1.5
    static let focusEdge: CGFloat = 2
    static var radius: CGFloat { Tokens.Radius.m }
}

/// The field's box: fill and edge, at least the touch target high. The gallery and the tests draw it on its own.
struct InkTextFieldBox<Content: View>: View {
    let look: InkTextFieldLook
    @ViewBuilder let content: Content

    @Environment(\.inkEInk) private var eink

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: InkTextFieldMetrics.radius, style: .continuous)
        content
            .padding(.leading, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)
            .frame(maxWidth: .infinity, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, alignment: .leading)
            .background(shape.fill(look.fill))
            .overlay(shape.strokeBorder(look.edge, lineWidth: look.edgeWidth))
    }
}

/// A new password's strength: three parts, filled up to the strength in its color, and the strength in words.
struct InkPasswordStrengthBar: View {
    let strength: InkPasswordStrength
    let words: Text

    @Environment(\.inkColors) private var colors

    static func color(_ strength: InkPasswordStrength, _ c: Tokens.Color) -> Color {
        switch strength {
        case .weak: TextFieldTokens.strengthWeak(c)
        case .fair: TextFieldTokens.strengthFair(c)
        case .strong: TextFieldTokens.strengthStrong(c)
        }
    }

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            HStack(spacing: 4) {
                ForEach(1...3, id: \.self) { part in
                    Capsule()
                        .fill(part <= strength.rawValue ? Self.color(strength, colors) : TextFieldTokens.strengthTrack(colors))
                        .frame(height: 4)
                }
            }
            .frame(maxWidth: 120)
            .accessibilityHidden(true)
            words.font(.footnote).foregroundStyle(TextFieldTokens.hint(colors))
        }
    }
}
