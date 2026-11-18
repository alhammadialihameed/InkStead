// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Button / Text field / Segmented control). Its final look comes when #308
// is approved.

import SwiftUI

/// One choice of a segmented control or a picker: its value and the words shown.
public struct InkOption<Value: Hashable> {
    public let value: Value
    public let title: String

    public init(_ value: Value, _ title: String) {
        self.value = value
        self.title = title
    }
}

/// A segmented control: a few options side by side, one selected.
public struct InkSegmented<Value: Hashable>: View {
    let label: String
    let options: [InkOption<Value>]
    @Binding var selection: Value

    /// `label` names the control for VoiceOver; it is not shown.
    public init(_ label: String, options: [InkOption<Value>], selection: Binding<Value>) {
        self.label = label
        self.options = options
        _selection = selection
    }

    public var body: some View {
        Picker(label, selection: $selection) {
            ForEach(options, id: \.value) { option in
                Text(verbatim: option.title).tag(option.value)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
    }
}
