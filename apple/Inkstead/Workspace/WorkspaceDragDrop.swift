// SPDX-License-Identifier: GPL-3.0-or-later

import ObjectiveC
import SwiftUI
import UIKit
import UniformTypeIdentifiers
#if canImport(InksteadCore)
import InksteadCore
#endif

// Dragging between two items side by side (M9): a lasso selection goes as
// its `.inkj` fragment (and a PNG for notes and other apps), text from a
// note as text, images as images, and an image embedded in a note as the
// image file itself (also to other apps). A notebook page takes all three at the
// drop point; a note takes text as usual and images as embedded files.

// MARK: - From a notebook

extension NotebookEditorModel {
    /// The selection as a drag item: the fragment for another page, a PNG
    /// for a note or another app. Each checks the lock of `window`, where the drag starts, when it's asked for.
    func selectionItemProvider(in window: String, lock: AppLockController = .shared) -> NSItemProvider {
        let pass = DragPass(window: window, lock: lock)
        let provider = NSItemProvider() // ink-share: every type below checks the DragPass when it's asked for
        guard let board, !canvasSelection.isEmpty, let fragment = try? board.copy(canvasSelection) else { return provider }
        UnlockedDrag.add(CanvasPasteboard.fragmentType, to: provider, visibility: .ownProcess, pass: pass, data: Data(fragment.utf8))
        if let png = Self.fragmentPNG(board: board, fragment: fragment) {
            UnlockedDrag.add(UTType.png, to: provider, pass: pass, data: png)
        }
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

    @Environment(\.inksteadWindow) private var window
    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: "hand.draw")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(colors.onSurface)
            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
            .onDrag { model.selectionItemProvider(in: window.id) }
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

// MARK: - Out of a note

/// An image embedded in a note: its link target and where the embed is in
/// the text (UTF-16), found by the core's rule.
struct NoteImageEmbed: Equatable {
    var target: String
    var range: NSRange

    /// The embed the caret at `offset` is on, if any.
    static func at(_ text: String, offset: Int) -> NoteImageEmbed? {
        #if canImport(InksteadCore)
        guard let e = imageEmbedAt(text: text, offset: UInt32(max(0, offset))) else { return nil }
        return NoteImageEmbed(target: e.target, range: NSRange(location: Int(e.start), length: Int(e.end - e.start)))
        #else
        let ns = text as NSString
        let pattern = #"!\[\[([^\]|#\n]+\.(?:png|jpe?g|gif|webp|heic|avif|bmp|svg))(?:[#|][^\]\n]*)?\]\]|!\[[^\]\n]*\]\(<?([^)>\n]+\.(?:png|jpe?g|gif|webp|heic|avif|bmp|svg))>?\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        where m.range.location <= offset && offset <= NSMaxRange(m.range) {
            let group = m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 2)
            return NoteImageEmbed(target: ns.substring(with: group), range: m.range)
        }
        return nil
        #endif
    }

    /// The first embed a dragged range touches: at its start, middle or end.
    static func touching(_ text: String, range: NSRange) -> NoteImageEmbed? {
        for offset in [range.location, range.location + range.length / 2, NSMaxRange(range)] {
            if let e = at(text, offset: offset), NSIntersectionRange(e.range, range).length > 0 || range.length == 0 {
                return e
            }
        }
        return nil
    }
}

extension MarkdownEditorModel {
    /// The image file an embed of this note points to.
    func imageFile(for embed: NoteImageEmbed) -> URL? {
        guard let resolved = try? library.resolveLink(embed.target, from: path) else { return nil }
        return library.fileURL(for: resolved)
    }
}

/// Dragging text of a note that holds an image embed drags the image (M9):
/// the file itself, for another app or the other side of a split, where a
/// notebook page makes it an image object and a note embeds a copy. Other
/// text drags as before. Both check the lock when they're asked for.
final class MarkdownImageDrags: NSObject, UITextDragDelegate {
    weak var model: MarkdownEditorModel?

    init(model: MarkdownEditorModel) {
        self.model = model
    }

    func textDraggableView(_ textDraggableView: UIView & UITextDraggable, itemsForDrag dragRequest: UITextDragRequest) -> [UIDragItem] {
        let url: URL? = MainActor.assumeIsolated {
            guard let view = textDraggableView as? UITextView, let model else { return nil }
            let start = view.offset(from: view.beginningOfDocument, to: dragRequest.dragRange.start)
            let end = view.offset(from: view.beginningOfDocument, to: dragRequest.dragRange.end)
            let range = NSRange(location: start, length: max(0, end - start))
            guard let embed = NoteImageEmbed.touching(view.text, range: range) else { return nil }
            return model.imageFile(for: embed)
        }
        let window = AppLockController.shared.windowID(of: textDraggableView.window?.windowScene)
        guard let url, let item = Self.dragItem(for: url, in: window) else {
            return UnlockedDrag.items(dragRequest.suggestedItems, in: window)
        }
        return [item]
    }

    /// The image file as a drag item, with the picture as its preview.
    static func dragItem(for url: URL, in window: String?, lock: AppLockController = .shared) -> UIDragItem? {
        guard let provider = UnlockedDrag.file(url, in: window, lock: lock) else { return nil }
        let item = UIDragItem(itemProvider: provider) // ink-share: its provider checks the DragPass
        if let image = UIImage(contentsOfFile: url.path(percentEncoded: false)) {
            item.previewProvider = {
                let view = UIImageView(image: image)
                view.contentMode = .scaleAspectFit
                let side: CGFloat = 160
                let scale = min(side / max(image.size.width, 1), side / max(image.size.height, 1), 1)
                view.frame = CGRect(x: 0, y: 0, width: image.size.width * scale, height: image.size.height * scale)
                return UIDragPreview(view: view)
            }
        }
        return item
    }
}
