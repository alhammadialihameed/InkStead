// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// A scratch page for the handwriting block editor (MD-18), reached from
// Settings > Pen and canvas in debug builds. It makes a block for a scratch
// note and puts the editor between paragraphs in a scroll view, the way a note
// will show it, so pen drawing, finger scrolling, growing, the resize handle
// and the delayed save can be tried without the Markdown side.

#if DEBUG
struct InkBlockDebugScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var block: InkBlockFile?
    @State private var problem: String?
    @State private var svgSize: Int?

    private static let notePath = "Inkstead scratch/Handwriting block test.md"

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(verbatim: Self.filler)
                        .font(.body)
                    if let block, let library = store.backend {
                        InkBlockEditor(
                            library: library,
                            notePath: Self.notePath,
                            svgPath: block.svgPath,
                            inkjPath: block.inkjPath,
                            width: max(200, proxy.size.width - 2 * Tokens.Spacing.s4)
                        )
                        .id(block.inkjPath)
                        details(block)
                    } else if let problem {
                        Text(verbatim: problem)
                            .foregroundStyle(colors.danger)
                    } else {
                        ProgressView()
                    }
                    Text(verbatim: Self.filler)
                        .font(.body)
                    Text(verbatim: Self.filler)
                        .font(.body)
                }
                .padding(Tokens.Spacing.s4)
                .foregroundStyle(colors.onSurface)
            }
        }
        .background(colors.surface)
        .navigationTitle(CanvasL10n.tr("Handwriting block test page"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                InkBarButton(CanvasL10n.tr("New block")) { create() }
                    .accessibilityIdentifier("inkBlockDebug.new")
            }
        }
        .onAppear { if block == nil { create() } }
    }

    private func details(_ block: InkBlockFile) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            Text(verbatim: block.embed)
            Text(verbatim: block.inkjPath)
            Text(verbatim: block.svgPath)
            InkButton(CanvasL10n.tr("Check the SVG"), variant: .secondary) { svgSize = readSVGSize(block) }
            if let svgSize {
                Text(verbatim: "SVG: \(svgSize) bytes")
            }
        }
        .font(.caption.monospaced())
        .foregroundStyle(colors.onSurfaceMuted)
        .textSelection(.enabled)
    }

    private func create() {
        guard let canvas = store.backend as? CanvasLibraryBackend else {
            problem = CanvasL10n.tr("This handwriting block can't be edited here.")
            return
        }
        do {
            block = try canvas.createInkBlock(
                notePath: Self.notePath, width: 600, height: 200,
                background: CanvasSettings.shared.inkBlockBackground
            )
            problem = nil
            svgSize = nil
        } catch {
            problem = error.userMessage
        }
    }

    /// The SVG's size on disk, to see the save happen; the stub writes none.
    private func readSVGSize(_ block: InkBlockFile) -> Int? {
        // The library is the app's Documents folder.
        guard let root = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return nil }
        let url = block.svgPath.hasPrefix("/") ? URL(fileURLWithPath: block.svgPath) : root.appendingPathComponent(block.svgPath)
        return (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
    }

    private static let filler = """
        This is a scratch note. Write in the block below with the pen, scroll the page with a finger, \
        draw near the bottom edge to make the block grow, and drag the handle to change its height.
        """
}
#endif
