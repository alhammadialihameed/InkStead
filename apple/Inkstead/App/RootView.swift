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
        // M9: the app lock's window over the whole scene (UI-26).
        .background(AppLockHost().allowsHitTesting(false))
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active:
                EyeComfortOverlay.shared.refresh()
                AppLockController.shared.didBecomeActive()
            case .inactive:
                AppLockController.shared.willResignActive()
            case .background:
                AppLockController.shared.didEnterBackground()
            @unknown default:
                break
            }
        }
    }
}

#Preview {
    RootView()
}
