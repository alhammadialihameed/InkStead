// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308 (Pop-up menu, with Button / Text field / Segmented control). Its final look
// comes when #308 is approved.

import SwiftUI

/// A pop-up menu that picks one of a list ("Deck"): the choice shows in the row, the list opens
/// on a tap.
public struct InkPicker<Value: Hashable>: View {
    let label: String
    let options: [InkOption<Value>]
    @Binding var selection: Value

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
        .pickerStyle(.menu)
        .frame(minHeight: 44)
    }
}
