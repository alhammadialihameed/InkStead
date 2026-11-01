// SPDX-License-Identifier: GPL-3.0-or-later

import ObjectiveC
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// Dragging between two items side by side (M9): a lasso selection goes as
// its `.inkj` fragment (and a PNG for notes and other apps), text from a
// note as text, images as images. A notebook page takes all three at the
// drop point; a note takes text as usual and images as embedded files.

// MARK: - From a notebook

extension NotebookEditorModel {
    /// The selection as a drag item: the fragment for another page, a PNG
    /// for a note or another app.
    func selectionItemProvider() -> NSItemProvider {
        let provider = NSItemProvider()
        guard let board, !canvasSelection.isEmpty, let fragment = try? board.copy(canvasSelection) else { return provider }
        let data = Data(fragment.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: CanvasPasteboard.fragmentType, visibility: .ownProcess) { done in
            done(data, nil)
            return nil
        }
        if let png = Self.fragmentPNG(board: board, fragment: fragment) {
            provider.registerDataRepresentation(forTypeIdentifier: UTType.png.identifier, visibility: .all) { done in
                done(png, nil)
                return nil
            }
        }
        provider.suggestedName = CanvasL10n.format("%lld strokes", canvasSelection.strokes.count)
        return provider
    }

    private static func fragmentPNG(board: CanvasPageBackend, fragment: String) -> Data? {
        guard let svg = try? board.fragmentSVG(fragment), let image = SVGImage(svg) else { return nil }
        let size = image.viewBox.size
        guard size.width > 0, size.height > 0 else { return nil }
        return image.image(size: size, background: .clear, scale: 3).pngData()
    }

    /// Ink, an image or text dropped on the page at a page point.
    func drop(_ providers: [NSItemProvider], at point: CGPoint) {
        guard board != nil, !isReadOnly else { return }
        for (i, provider) in providers.enumerated() {
            let at = CGPoint(x: point.x + CGFloat(i) * 24, y: point.y + CGFloat(i) * 24)
            if provider.hasItemConformingToTypeIdentifier(CanvasPasteboard.fragmentType) {
                provider.loadDataRepresentation(forTypeIdentifier: CanvasPasteboard.fragmentType) { data, _ in
                    guard let data, let fragment = String(data: data, encoding: .utf8) else { return }
                    Task { @MainActor [weak self] in self?.pasteFragment(fragment, at: at) }
                }
            } else if provider.canLoadObject(ofClass: UIImage.self) {
                provider.loadObject(ofClass: UIImage.self) { object, _ in
                    guard let data = (object as? UIImage)?.pngData() else { return }
                    Task { @MainActor [weak self] in self?.insertImage(data: data, ext: "png", at: at) }
                }
            } else if provider.canLoadObject(ofClass: NSString.self) {
                _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                    guard let text = object as? String, !text.isEmpty else { return }
                    Task { @MainActor [weak self] in self?.addTextBox(at: at, width: 260, text: text, edit: false) }
                }
            }
        }
    }

    private func pasteFragment(_ fragment: String, at point: CGPoint) {
        guard let board else { return }
        do {
            let change = try board.paste(fragment, x: Float(point.x), y: Float(point.y))
            applyCanvasChange(change)
            reselect(InkSelection(strokes: change.added.map(\.id), objects: change.addedObjects.map(\.id)))
        } catch {
            report(error)
        }
    }

    /// Lets the canvas take drops; called when the canvas is attached.
    func installDropTarget(on canvas: InkCanvasView) {
        guard objc_getAssociatedObject(canvas, &CanvasDropTarget.key) == nil else { return }
        let target = CanvasDropTarget(model: self, canvas: canvas)
        objc_setAssociatedObject(canvas, &CanvasDropTarget.key, target, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        canvas.addInteraction(UIDropInteraction(delegate: target))
    }
}

/// Takes drops on a notebook page for the editor model.
private final class CanvasDropTarget: NSObject, UIDropInteractionDelegate {
    nonisolated(unsafe) static var key: UInt8 = 0

    weak var model: NotebookEditorModel?
    weak var canvas: InkCanvasView?

    init(model: NotebookEditorModel, canvas: InkCanvasView) {
        self.model = model
        self.canvas = canvas
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        session.hasItemsConforming(toTypeIdentifiers: [CanvasPasteboard.fragmentType, UTType.image.identifier, UTType.plainText.identifier])
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        let readOnly = MainActor.assumeIsolated { model?.isReadOnly ?? true }
        return UIDropProposal(operation: readOnly ? .forbidden : .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        MainActor.assumeIsolated {
            guard let model, let canvas else { return }
            let point = canvas.pageView.pagePoint(fromView: session.location(in: canvas.pageView))
            model.drop(session.items.map(\.itemProvider), at: point)
        }
    }
}

/// The handle on the lasso bar that drags the selection out (M9).
struct SelectionDragHandle: View {
    let model: NotebookEditorModel

    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: "hand.draw")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(colors.onSurface)
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
            .onDrag { model.selectionItemProvider() }
            .onTapGesture { model.toast = EditorToast(message: WSL.tr("Drag the selection to the other side")) }
            .accessibilityLabel(Text(verbatim: WSL.tr("Drag the selection")))
            .accessibilityIdentifier("selection.drag")
    }
}

// MARK: - Into a note

/// Turns images pasted or dropped into a note into files next to it,
/// embedded with `![[name]]`. Text pastes and drops as before.
final class MarkdownImageDrops: NSObject, UITextPasteDelegate {
    weak var model: MarkdownEditorModel?

    /// What a note's text view accepts: text as before, and images.
    static let pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [
        UTType.plainText.identifier, UTType.utf8PlainText.identifier, UTType.text.identifier,
        UTType.url.identifier, UTType.image.identifier, UTType.png.identifier, UTType.jpeg.identifier,
    ])

    init(model: MarkdownEditorModel) {
        self.model = model
    }

    func textPasteConfigurationSupporting(
        _ textPasteConfigurationSupporting: UITextPasteConfigurationSupporting,
        transform item: UITextPasteItem
    ) {
        let provider = item.itemProvider
        let isText = provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier)
            || provider.hasItemConformingToTypeIdentifier(UTType.url.identifier)
        guard !isText, provider.canLoadObject(ofClass: UIImage.self) else {
            item.setDefaultResult()
            return
        }
        provider.loadObject(ofClass: UIImage.self) { [weak self] object, _ in
            let data = (object as? UIImage)?.pngData()
            Task { @MainActor in
                if let data, let embed = self?.model?.embedImage(data) {
                    item.setResult(string: embed)
                } else {
                    item.setNoResult()
                }
            }
        }
    }
}

extension MarkdownEditorModel {
    /// Saves an image next to the note and returns the embed for it.
    func embedImage(_ png: Data) -> String? {
        let stamp = Date().formatted(Date.ISO8601FormatStyle(dateTimeSeparator: .space, timeSeparator: .omitted, timeZone: .current).year().month().day().time(includingFractionalSeconds: false))
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Image \(stamp).png")
        do {
            try png.write(to: file)
            defer { try? FileManager.default.removeItem(at: file) }
            let entry = try library.importFile(at: file.path(percentEncoded: false), into: LibraryPath.parent(path))
            return "![[\(entry.fileName)]]"
        } catch {
            return nil
        }
    }
}
