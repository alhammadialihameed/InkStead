// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

#if DEBUG
/// Settings › About › Developer (Debug builds only): the Lumen flags, one switch per area, on this device.
/// `-lumen.all` holds every switch on for one launch without changing the saved choices.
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
                ? LumenStrings.tr("All Lumen areas and places are on for this launch (-lumen.all).")
                : LumenStrings.tr("Choose which parts of Lumen to use on this device. Extra places adds Study, Tasks, Voice, Graph and Tags."))
        }
    }
}
#endif
