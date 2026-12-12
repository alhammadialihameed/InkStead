// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Search field (design/elements/search-field.json, group 1 Controls), for a sheet or a picker that narrows the list
// below it. The page's Apple step is a UISearchBar in a representable, colored through its UISearchTextField; this is
// an own SwiftUI field instead, as InkTextField is: the same parts (sunken capsule, 1 pt edge, magnifier, placeholder,
// clear, Cancel while typing, ⌘K) from the element tokens, testable by its pixels, and the search field trait for
// VoiceOver ("Search notes and handwriting, search field"). The sidebar's `.searchable` keeps the system field.
// HIG: Search fields.

/// The design system's Search field: `InkSearchField(Text("Search templates"), text: $query)`.
public struct InkSearchField: View {
    @Binding private var text: String
    private let prompt: Text
    private let cancelLabel: Text
    private let shortcut: Bool
    private let softFill: Bool
    @Environment(\.inkSoftSearchFields) private var softSearchFields
    private let onSubmit: () -> Void
    private let focus: FocusState<Bool>.Binding?
    private let fieldIdentifier: String?

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkReduceMotionOff) private var appMotionOff
    @Environment(\.inkEInk) private var eink
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focused: Bool

    /// - Parameters:
    ///   - prompt: what is searched ("Search notes and handwriting"); also what VoiceOver reads.
    ///   - cancelLabel: the word beside the field while typing ("Cancel").
    ///   - shortcut: ⌘K focuses the field (the iPad sidebar).
    ///   - softFill: use a soft neutral fill without the resting edge. The keyboard focus ring stays.
    ///   - focus: the screen's own focus for the field (focus on open); nil keeps it inside.
    ///   - fieldIdentifier: the accessibility identifier of the text field itself, for UI tests that type into it.
    public init(
        _ prompt: Text,
        text: Binding<String>,
        cancelLabel: Text,
        shortcut: Bool = false,
        focus: FocusState<Bool>.Binding? = nil,
        fieldIdentifier: String? = nil,
        softFill: Bool = false,
        onSubmit: @escaping () -> Void = {}
    ) {
        self.focus = focus
        self.fieldIdentifier = fieldIdentifier
        _text = text
        self.prompt = prompt
        self.cancelLabel = cancelLabel
        self.shortcut = shortcut
        self.softFill = softFill
        self.onSubmit = onSubmit
    }

    /// Whether the field has the focus, its own or the screen's.
    private var isFocused: Bool { focus?.wrappedValue ?? focused }

    private func setFocus(_ value: Bool) {
        if let focus { focus.wrappedValue = value } else { focused = value }
    }

    private var motion: InkElementMotion {
        InkElementMotion(reduced: InkAccessibilityChoice.resolve(system: systemReduceMotion, on: appReduceMotion, off: appMotionOff), eink: eink)
    }

    public var body: some View {
        let look = InkSearchLook.of(enabled: isEnabled, colors)
        // One layout around one text field. ViewThatFits held two copies of the field, and when Clear appeared
        // after the first letter in a narrow place (the PDF reader's search panel) it changed to the other copy,
        // whose text field took over without the focus: typing stopped after one letter.
        let layout = Self.layout(for: typeSize)
        layout {
            field(look)
            cancel(look)
        }
        .animation(motion.change(Tokens.Motion.crossfade), value: isFocused)
    }

    /// Cancel beside the field; at large text sizes under it.
    static func layout(for typeSize: DynamicTypeSize) -> AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
    }

    private func field(_ look: InkSearchLook) -> some View {
        InkSearchBox(look: look, focused: isFocused, softFill: softFill || softSearchFields) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(look.icon)
                // The magnifier is not mirrored in right to left.
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            // Vertical axis: at large text the placeholder and the query wrap rather than being cut (search-field.json
            // large_text). A vertical field takes Return as a new line, so a line break is taken out and submits.
            TextField(text: $text, prompt: prompt.foregroundStyle(look.placeholder), axis: .vertical) { prompt }
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .foregroundStyle(look.value)
                .tint(SearchFieldTokens.caret(colors))
                .focused(focus ?? $focused)
                .submitLabel(.search)
                .onSubmit(onSubmit)
                .onChange(of: text) { _, value in
                    guard value.contains(where: \.isNewline) else { return }
                    text = value.filter { !$0.isNewline }
                    onSubmit()
                }
                .autocorrectionDisabled()
                .accessibilityLabel(prompt)
                .accessibilityIdentifier(fieldIdentifier ?? "")
                .accessibilityAddTraits(.isSearchField)
            if isFocused, !text.isEmpty {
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
                .padding(.vertical, -Tokens.Spacing.s2)
            } else if shortcut, text.isEmpty, !isFocused {
                Text(verbatim: "⌘K")
                    .font(.caption)
                    .foregroundStyle(look.shortcut)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { if isEnabled { setFocus(true) } })
        .background {
            if shortcut {
                Button("") { setFocus(true) }
                    .keyboardShortcut("k", modifiers: .command)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private func cancel(_ look: InkSearchLook) -> some View {
        if isFocused {
            Button {
                text = ""
                setFocus(false)
            } label: {
                cancelLabel
                    .foregroundStyle(look.action)
                    .frame(minHeight: motion.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(motion.moves ? .move(edge: .trailing).combined(with: .opacity) : .opacity)
        }
    }
}

/// The colors of the field in a state, each from its element token (`search-field-…`).
struct InkSearchLook: Equatable {
    let fill: Color
    let edge: Color
    let icon: Color
    let placeholder: Color
    let value: Color
    let clear: Color
    let shortcut: Color
    let action: Color
    let focus: Color

    static func of(enabled: Bool, _ c: Tokens.Color) -> InkSearchLook {
        let disabled = SearchFieldTokens.disabled(c)
        return InkSearchLook(
            fill: SearchFieldTokens.fill(c), edge: enabled ? SearchFieldTokens.edge(c) : disabled,
            icon: enabled ? SearchFieldTokens.icon(c) : disabled, placeholder: enabled ? SearchFieldTokens.placeholder(c) : disabled,
            value: enabled ? SearchFieldTokens.value(c) : disabled, clear: SearchFieldTokens.clear(c),
            shortcut: SearchFieldTokens.shortcut(c), action: SearchFieldTokens.action(c), focus: SearchFieldTokens.focus(c)
        )
    }
}

/// The sunken capsule with its 1 pt edge, and the focus ring while typing.
struct InkSearchBox<Content: View>: View {
    let look: InkSearchLook
    var focused = false
    var softFill = false
    @ViewBuilder let content: Content

    @Environment(\.inkEInk) private var eink

    var body: some View {
        let shape = Capsule()
        HStack(spacing: Tokens.Spacing.s2) { content }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)
            .frame(maxWidth: .infinity, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, alignment: .leading)
            .background(shape.fill(softFill ? look.icon.opacity(0.10) : look.fill))
            .overlay {
                if !softFill { shape.strokeBorder(look.edge, lineWidth: 1) }
            }
            .modifier(InkFocusRing(shape: shape, color: look.focus, isFocused: focused))
    }
}
