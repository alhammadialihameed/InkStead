// SPDX-License-Identifier: GPL-3.0-or-later

// Provisional: a thin wrapper around the platform control with its default look, pending the
// element page in #308. Its final look comes when #308 is approved.

import SwiftUI

/// A switch with its words ("Use for every note") and, below them, an optional line that says
/// what it does.
public struct InkToggle: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool

    public init(_ title: String, detail: String? = nil, isOn: Binding<Bool>) {
        self.title = title
        self.detail = detail
        _isOn = isOn
    }

    public var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                if let detail {
                    Text(verbatim: detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(minHeight: 44)
    }
}
