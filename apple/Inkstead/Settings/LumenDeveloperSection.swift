// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

#if DEBUG
/// Settings › About › Developer (Debug builds only): the Lumen flags, one switch per area, on this device.
/// `-lumen.all` turns every design area on for one start, and those switches then show that; Extra places keeps its
/// own switch, as testers see the app without the places outside the first release.
struct LumenDeveloperSection: View {
    @State private var flags = LumenFlags.shared

    var body: some View {
        Section {
            ForEach(LumenArea.allCases) { area in
                InkToggle(isOn: Binding(get: { flags.isOn(area) }, set: { flags.set(area, $0) })) {
                    Text(verbatim: area.title)
                }
                // Held on by a launch argument for this start: the switch shows that and can't turn it off.
                .disabled(flags.isForced(area))
                .accessibilityIdentifier("developer.lumen.\(area.rawValue)")
            }
        } header: {
            Text(verbatim: LumenStrings.tr("Developer"))
        } footer: {
            Text(verbatim: flags.allOn
                ? LumenStrings.tr("Every design area is on for this start (-lumen.all). Extra places follows its own switch.")
                : LumenStrings.tr("Turns on the new design one area at a time, on this device only. Places outside the first release stay hidden under the Lumen shell until you turn them on."))
        }
    }
}
#endif
