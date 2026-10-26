// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Picks the shell for the device: the sidebar layout on iPad (and on a Mac
/// running the iPad app), the tab bar on iPhone.
struct RootView: View {
    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                TabletRootView()
            } else {
                PhoneRootView()
            }
        }
        .inkThemed()
    }
}

#Preview {
    RootView()
}
