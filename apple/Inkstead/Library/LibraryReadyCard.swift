// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// "Your library is ready." (flow 1, `ready`; flow 11): a success banner at the top of the library home after the
/// first run made a new library on this device. It says where the library lives, in plain words, and Got it hides it
/// for good. The sample notebook's Open and Move to trash are in its own item menu, not here (decision 7,
/// 2026-11-26).
struct LibraryReadyBanner: View {
    let onHide: () -> Void

    private var message: LocalizedStringResource {
        UIDevice.current.userInterfaceIdiom == .pad
            ? "It lives in On My iPad › Inkstead, as plain files you can open with other apps."
            : "It lives in On My iPhone › Inkstead, as plain files you can open with other apps."
    }

    var body: some View {
        // Lumen (LumenFlags.library, off by default): the same words as a card; the banner as it was otherwise.
        if LumenFlags.shared.library {
            LumenReadyCard(message: message, onHide: onHide)
                .accessibilityIdentifier("library.ready")
        } else {
            InkBanner(.success, title: "Your library is ready.", message: message,
                      actionLabel: Text("Got it"), action: onHide)
                .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                .accessibilityIdentifier("library.ready")
        }
    }
}
