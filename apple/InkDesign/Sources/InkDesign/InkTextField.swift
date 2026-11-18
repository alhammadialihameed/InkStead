// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import SwiftUI

/// A one-line text field with its label above it. Return runs `onSubmit`. `isFocused` lets the
/// screen move the focus (Return in one field moves to the next).
public struct InkTextField: View {
    public enum Submit: Sendable {
        /// Return goes on to the next field.
        case next
        /// Return finishes (adds, saves).
        case done
    }

    let label: String
    let placeholder: String
    @Binding var text: String
    @Binding var isFocused: Bool
    let submit: Submit
    let onSubmit: () -> Void
    @FocusState private var focus: Bool

    public init(
        _ label: String, placeholder: String = "", text: Binding<String>, isFocused: Binding<Bool> = .constant(false),
        submit: Submit = .done, onSubmit: @escaping () -> Void = {}
    ) {
        self.label = label
        self.placeholder = placeholder
        _text = text
        _isFocused = isFocused
        self.submit = submit
        self.onSubmit = onSubmit
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(label, text: $text, prompt: placeholder.isEmpty ? nil : Text(verbatim: placeholder))
                .textFieldStyle(.roundedBorder)
                .frame(minHeight: 44)
                .focused($focus)
                .submitLabel(submit == .next ? .next : .done)
                .onSubmit(onSubmit)
                .accessibilityLabel(Text(verbatim: label))
        }
        .onAppear { if isFocused { focus = true } }
        .onChange(of: isFocused) { _, now in if focus != now { focus = now } }
        .onChange(of: focus) { _, now in if isFocused != now { isFocused = now } }
    }
}
