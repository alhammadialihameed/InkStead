// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

#if DEBUG
/// The areas included in this build. There is no per-device rollout switch.
struct LumenDeveloperSection: View {
    var body: some View {
        Section {
            ForEach(LumenArea.allCases) { area in
                Label(area.title, systemImage: "checkmark")
                    .accessibilityIdentifier("developer.lumen.\(area.rawValue)")
            }
        } header: {
            Text(verbatim: LumenStrings.tr("Developer"))
        }
    }
}
#endif
