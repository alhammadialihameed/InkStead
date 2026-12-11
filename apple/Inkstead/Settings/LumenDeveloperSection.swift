// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

#if DEBUG
/// Settings › About › Developer (Debug builds only): the Lumen flags, one switch per area, on this device.
/// `-lumen.all` turns them all on for one start, and the switches then show that.
struct LumenDeveloperSection: View {
    @State private var flags = LumenFlags.shared

    var body: some View {
        Section {
            ForEach(LumenArea.allCases) { area in
                InkToggle(isOn: Binding(get: { flags.isOn(area) }, set: { flags.set(area, $0) })) {
                    Text(verbatim: area.title)
                }
                .disabled(flags.allOn)
                .accessibilityIdentifier("developer.lumen.\(area.rawValue)")
            }
        } header: {
            Text(verbatim: LumenStrings.tr("Developer"))
        } footer: {
            Text(verbatim: flags.allOn
                ? LumenStrings.tr("Every Lumen area is on for this start (-lumen.all).")
                : LumenStrings.tr("Turns on the new design one area at a time, on this device only. Places outside the first release stay hidden under the Lumen shell until you turn them on."))
        }
    }
}
#endif
