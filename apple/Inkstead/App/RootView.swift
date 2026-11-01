// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Picks the shell for the device: the sidebar layout on iPad (and on a Mac
/// running the iPad app), the tab bar on iPhone.
struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                TabletRootView()
            } else {
                PhoneRootView()
            }
        }
        .inkThemed()
        // M9: the eye comfort tint over the whole scene.
        .background(EyeComfortHost().allowsHitTesting(false))
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { EyeComfortOverlay.shared.refresh() }
        }
    }
}

#Preview {
    RootView()
}
