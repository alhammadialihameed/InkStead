// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import UniformTypeIdentifiers

/// DOC-16: "Inkstead" in the share sheet of Safari and other apps, for a web link or text holding one. It leaves the
/// link for the app and closes; nothing is fetched here. The app opens "Save this web page" with it when it is next
/// in front (or saves it at once when "Remember my choice" is on).
final class ShareViewController: UIViewController {
    private var handled = false

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !handled else { return }
        handled = true
        Task { @MainActor in
            if let address = await firstAddress() {
                SharedWebPages.leave(address)
                extensionContext?.completeRequest(returningItems: nil)
            } else {
                extensionContext?.cancelRequest(withError: NSError(domain: "org.inkstead.share", code: 1))
            }
        }
    }

    /// The first web URL among the shared items, or a link inside shared text.
    private func firstAddress() async -> String? {
        let providers = (extensionContext?.inputItems as? [NSExtensionItem] ?? []).flatMap { $0.attachments ?? [] }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
            if let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL,
               let address = SharedWebPages.address(in: url.absoluteString) {
                return address
            }
        }
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
            if let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
               let address = SharedWebPages.address(in: text) {
                return address
            }
        }
        return nil
    }
}
