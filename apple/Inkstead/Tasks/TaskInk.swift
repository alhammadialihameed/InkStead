// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// A handwritten task as ink (flow 9, the prototype's Tasks list and panel):
// the line of the page beside the checkbox, drawn from the page's saved
// preview, with "Read as “…”" under it. The app knows where the task sits
// from its checkbox on the page; where it can't draw it (a locked
// notebook, a box that is gone) the recognized words stay, with the reason.

/// Where the line of a checkbox task is on its page, in page points.
enum TaskInkGeometry {
    /// The strip from the box to the end of the ink beside it on its line.
    static func line(box: CGRect, ink: [CGRect], page: CGSize) -> CGRect {
        let mid = box.midY
        let pad = max(box.height * 0.5, 4)
        let beside = ink.filter { r in
            r.minY - pad <= mid && mid <= r.maxY + pad && r.minX >= box.minX - 2 && r.minX <= box.maxX + 160
        }
        // Words further on the line, each within reach of the one before.
        var reach = box.maxX
        var union = box
        for r in beside.sorted(by: { $0.minX < $1.minX }) where r.minX <= reach + 160 {
            union = union.union(r)
            reach = max(reach, r.maxX)
        }
        var strip = union.insetBy(dx: -8, dy: -6)
        strip.origin.x = max(0, strip.minX)
        strip.origin.y = max(0, strip.minY)
        strip.size.width = min(strip.width, page.width - strip.minX)
        strip.size.height = min(strip.height, page.height - strip.minY)
        return strip
    }

    /// The part of the page around a task for the panel: the line with a
    /// line of writing above and below it, across the page.
    static func context(line: CGRect, page: CGSize) -> CGRect {
        let height = min(page.height, max(line.height * 3.4, 120))
        var y = line.midY - height / 2
        y = min(max(0, y), max(0, page.height - height))
        let width = min(page.width, max(line.width + 120, 360))
        var x = line.minX - 40
        x = min(max(0, x), max(0, page.width - width))
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

/// A drawn part of a page and where the task's line sits in it.
struct TaskInkImage {
    var image: UIImage
    /// The line, in the image's points.
    var line: CGRect
    /// The page's number in its notebook, from 1.
    var pageNumber: Int
}

enum TaskInkFailure: Error { case locked, missing }

/// Where a handwritten task's line sits: its page and the strip from the
/// box to the end of the ink beside it, in page points.
struct TaskInkPlace {
    let notebook: NotebookBackend
    let info: InkPageInfo
    /// The page's index in its notebook, from 0.
    let index: Int
    let box: CGRect
    let line: CGRect
}

enum TaskInkLoader {
    private static let cache = NSCache<NSString, UIImage>()

    /// Finds the task's checkbox and the ink of its line. Slow: call off the
    /// main thread. Locked notebooks are not opened.
    static func place(_ task: TaskEntry, library: LibraryBackend) -> Result<TaskInkPlace, TaskInkFailure> {
        guard task.source == .notebook, let pageID = task.pageID, let objectID = task.objectID else { return .failure(.missing) }
        guard let entry = try? library.item(task.path), entry.kind == .notebook else { return .failure(.missing) }
        // Locked and encrypted notebooks open only through their prompt.
        guard !entry.encrypted, !entry.locked, let id = entry.notebookID else { return .failure(.locked) }
        guard let notebook = try? library.openNotebook(id: id), let pages = try? notebook.pages(),
              let index = pages.firstIndex(where: { $0.id == pageID }) else { return .failure(.missing) }
        let info = pages[index]
        guard let page = try? notebook.openPage(id: pageID) as? CanvasPageBackend,
              let checkbox = (try? page.objects())?.first(where: { $0.id == objectID }) else { return .failure(.missing) }
        let boxRect = checkbox.rect
        let band = CGRect(x: boxRect.minX - 4, y: boxRect.midY - max(boxRect.height * 2, 30),
                          width: info.size.width - boxRect.minX + 4, height: max(boxRect.height * 4, 60))
        let ink = ((try? page.strokes(in: band)) ?? []).map(\.bbox)
            + ((try? page.objects(in: band)) ?? []).filter { $0.id != objectID && $0.kind == .text }.map(\.rect)
        let line = TaskInkGeometry.line(box: boxRect, ink: ink, page: info.size)
        return .success(TaskInkPlace(notebook: notebook, info: info, index: index, box: boxRect, line: line))
    }

    /// Draws the task's line (`context` false) or the page around it, `height` points tall.
    static func load(
        _ task: TaskEntry, library: LibraryBackend, height: CGFloat, context: Bool,
        background: UIColor, rule: UIColor
    ) async -> Result<TaskInkImage, TaskInkFailure> {
        guard task.source == .notebook, let pageID = task.pageID, let objectID = task.objectID else { return .failure(.missing) }
        let box = UncheckedSendable(library)
        return await Task.detached(priority: .userInitiated) { () -> Result<TaskInkImage, TaskInkFailure> in
            let library = box.value
            let found: TaskInkPlace
            switch TaskInkLoader.place(task, library: library) {
            case .success(let place): found = place
            case .failure(let reason): return .failure(reason)
            }
            let (notebook, info, index, boxRect, line) = (found.notebook, found.info, found.index, found.box, found.line)
            // The row shows the words beside the box; the panel the page around both.
            var words = line
            if !context, line.maxX > boxRect.maxX + 12 {
                words = CGRect(x: boxRect.maxX + 2, y: line.minY, width: line.maxX - boxRect.maxX - 2, height: line.height)
            }
            let crop = context ? TaskInkGeometry.context(line: line, page: info.size) : words
            let scale = height / max(crop.height, 1)
            let lineInImage = CGRect(x: (line.minX - crop.minX) * scale, y: (line.minY - crop.minY) * scale,
                                     width: line.width * scale, height: line.height * scale)
            let key = "\(task.path)#\(pageID)#\(objectID)#\(info.modifiedMs)#\(Int(height))#\(context)" as NSString
            if let cached = cache.object(forKey: key) {
                return .success(TaskInkImage(image: cached, line: lineInImage, pageNumber: index + 1))
            }
            guard let svg = try? notebook.pageSVG(pageID: pageID), let picture = SVGImage(svg) else { return .failure(.missing) }
            let size = CGSize(width: crop.width * scale, height: height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 3
            // On the row the ink sits on the card itself; the panel shows the paper.
            format.opaque = context
            let image = UIGraphicsImageRenderer(size: size, format: format).image { drawing in
                let ctx = drawing.cgContext
                if context {
                    background.setFill()
                    drawing.fill(CGRect(origin: .zero, size: size))
                }
                ctx.scaleBy(x: scale, y: scale)
                ctx.translateBy(x: -crop.minX, y: -crop.minY)
                if context { PaperTemplate.draw(info.template, in: ctx, size: info.size, line: rule.cgColor) }
                picture.draw(in: ctx, rect: CGRect(origin: .zero, size: info.size))
            }
            cache.setObject(image, forKey: key)
            return .success(TaskInkImage(image: image, line: lineInImage, pageNumber: index + 1))
        }.value
    }
}

/// The ink of a handwritten task on its row or in the panel.
struct TaskInkView: View {
    let task: TaskEntry
    let library: LibraryBackend
    /// The panel shows the page around the task, ringed.
    var context = false
    var height: CGFloat = 30
    /// Tells the row which page the task is on, for "p. 47".
    var onPage: (Int) -> Void = { _ in }

    @Environment(\.inkColors) private var colors
    @State private var drawn: TaskInkImage?
    @State private var failure: TaskInkFailure?

    var body: some View {
        Group {
            if let drawn {
                if context {
                    Image(uiImage: drawn.image)
                        .resizable()
                        .scaledToFit()
                        .overlay {
                            GeometryReader { geo in
                                let s = geo.size.width / max(drawn.image.size.width, 1)
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(colors.accent, lineWidth: 2)
                                    // The line's box, the accent at 8 % over the page.
                                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(colors.accent).opacity(0.08))
                                    .frame(width: drawn.line.width * s + 8, height: drawn.line.height * s + 6)
                                    .offset(x: drawn.line.minX * s - 4, y: drawn.line.minY * s - 3)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(colors.outline))
                } else {
                    Image(uiImage: drawn.image)
                        .resizable()
                        .frame(width: drawn.image.size.width, height: height)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .clipped()
                }
            } else if let failure {
                // The recognized words, and why there is no ink.
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: task.text.isEmpty ? CanvasL10n.tr("Checkbox") : task.text)
                        .font(.body)
                        .foregroundStyle(colors.onSurface)
                    Text(k: failure == .locked
                        ? "Recognized words: the notebook is locked, so its ink is not shown here."
                        : "Recognized words: where they sit on the page is not known.")
                        .font(.caption2)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Color.clear.frame(height: height)
            }
        }
        // Ink reads left to right whatever the layout.
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: task.text.isEmpty ? CanvasL10n.tr("Checkbox") : task.text))
        .accessibilityIdentifier("tasks.ink")
        .task(id: task.id + "\(context)") {
            let result = await TaskInkLoader.load(
                task, library: library, height: context ? 150 : height, context: context,
                background: UIColor(context ? colors.page : colors.surfaceRaised), rule: UIColor(colors.templateLine)
            )
            switch result {
            case .success(let image):
                drawn = image
                onPage(image.pageNumber)
            case .failure(let reason):
                failure = reason
            }
        }
    }
}
