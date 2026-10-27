// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Connects the handwriting block editor to the Markdown editor (MD-18).
/// Called once at app startup.
@MainActor
enum InkBlockSetup {
    /// The size of a new block in page points; the note scales it to its width.
    static let newWidth: Float = 600
    static let newHeight: Float = 200

    static func register() {
        InkBlockHost.makeEditor = { request, library in
            AnyView(InkBlockEditor(
                library: library, notePath: request.notePath, svgPath: request.svgPath,
                inkjPath: request.inkjPath, width: request.width
            ))
        }
        InkBlockHost.create = { notePath, library in
            guard let canvas = library as? CanvasLibraryBackend else {
                throw CocoaError(.featureUnsupported)
            }
            return try canvas.createInkBlock(notePath: notePath, width: newWidth, height: newHeight, background: "blank").embed
        }
    }
}
