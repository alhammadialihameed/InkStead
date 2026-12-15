// SPDX-License-Identifier: GPL-3.0-or-later

import CoreText
import SwiftUI
import UIKit

// Draws a page's content with Core Graphics: layers bottom to top, strokes and
// objects in one z-order per layer (PAG-19), fills, tape patterns, connectors,
// text boxes, tables, images, stickers and computed templates. The canvas
// draws into its bitmap with it, the zoom window and the minimap reuse it.
//
// A layer below 100 % opacity is drawn in its own transparency layer, the Core
// Graphics form of "its own texture" (PEN-20). Within a run of strokes with no
// object in between, highlighters go first so they sit under the ink (PEN-07).

/// What the renderer looks up besides the items.
struct CanvasRenderContext {
    /// The absolute path of an asset (`assets/...`).
    var assetPath: (String) -> String = { $0 }
    /// Tape strips opened on this device (PEN-22, never stored).
    var openTape: Set<String> = []
    /// The core's Markdown spans for text box content.
    var markdownSpans: ((String) -> [MarkdownSpan])?
    /// SVG for an `.inkj` sticker fragment.
    var fragmentSVG: ((String) -> String?)?
    /// Object ids whose links can't be resolved.
    var missingLinks: Set<String> = []
    /// Text boxes being edited are drawn by their editor.
    var editingObject: String?
    /// Items faded during audio playback (AUD-03), multiplied into their opacity.
    var replayOpacity: [String: Float] = [:]
    /// The page is dark: highlights are screened onto it, so they stay visible (Highlighter T3).
    var darkPage = false
    var boardFrameLabels = false
    /// How to draw a watercolor stroke (PEN-34), by its id, on a dark page or not.
    var watercolorPaint: ((String, Bool) -> InkWatercolorPaint?)?
    /// The paper under the watercolor, from the core.
    var watercolorTile = InkWatercolorTile.flat
}

enum CanvasItem {
    case stroke(InkStroke)
    case object(InkObject)

    var id: String {
        switch self {
        case .stroke(let stroke): stroke.id
        case .object(let object): object.id
        }
    }

    var z: String {
        switch self {
        case .stroke(let stroke): stroke.z
        case .object(let object): object.z
        }
    }

    var layer: String {
        switch self {
        case .stroke(let stroke): stroke.layer
        case .object(let object): object.layer
        }
    }
}

/// The items of one layer, in drawing order.
struct CanvasLayerGroup {
    var layer: InkLayer?
    var items: [CanvasItem]

    var opacity: CGFloat { CGFloat(layer?.opacity ?? 1) }
}

enum CanvasRenderer {
    // MARK: Order

    /// Groups the shown items by layer, bottom layer first, each sorted by z
    /// (then by arrival, for strokes from an M1 core without z).
    static func groups(
        strokes: [String: InkStroke], objects: [String: InkObject], sequence: [String: Int],
        layers: [InkLayer], hidden: Set<String>
    ) -> [CanvasLayerGroup] {
        var items: [CanvasItem] = []
        items.reserveCapacity(strokes.count + objects.count)
        for (id, stroke) in strokes where !hidden.contains(id) { items.append(.stroke(stroke)) }
        for (id, object) in objects where !hidden.contains(id) { items.append(.object(object)) }
        let ordered = items.sorted { a, b in
            if a.z != b.z { return a.z < b.z }
            return (sequence[a.id] ?? 0) < (sequence[b.id] ?? 0)
        }
        let live = layers.filter { !$0.isDeleted }.sorted { $0.order < $1.order }
        guard let bottom = live.first else { return [CanvasLayerGroup(layer: nil, items: ordered)] }
        let known = Set(live.map(\.id))
        var byLayer: [String: [CanvasItem]] = [:]
        for item in ordered {
            // Items without a known layer belong to the bottom layer (PEN-20: old notebooks).
            let layer = known.contains(item.layer) ? item.layer : bottom.id
            byLayer[layer, default: []].append(item)
        }
        return live.filter(\.isShown).map { CanvasLayerGroup(layer: $0, items: byLayer[$0.id] ?? []) }
    }

    // MARK: Drawing

    static func draw(_ groups: [CanvasLayerGroup], in ctx: CGContext, context: CanvasRenderContext, clip: CGRect? = nil) {
        for group in groups {
            let translucent = group.opacity < 0.999
            if translucent {
                ctx.saveGState()
                ctx.setAlpha(group.opacity)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            var run: [InkStroke] = []
            func faded(_ stroke: InkStroke) -> InkStroke {
                guard let opacity = context.replayOpacity[stroke.id] else { return stroke }
                var copy = stroke
                copy.opacity *= opacity
                return copy
            }
            func flush() {
                for stroke in run where stroke.style.tool == .highlighter { drawStroke(faded(stroke), in: ctx, context: context) }
                for stroke in run where stroke.style.tool != .highlighter { drawStroke(faded(stroke), in: ctx, context: context) }
                run.removeAll(keepingCapacity: true)
            }
            for item in group.items {
                switch item {
                case .stroke(let stroke):
                    if let clip, !stroke.bbox.intersects(clip) { continue }
                    run.append(stroke)
                case .object(let object):
                    if let clip, !object.bounds.insetBy(dx: -20, dy: -20).intersects(clip) { continue }
                    flush()
                    if let opacity = context.replayOpacity[object.id] {
                        ctx.saveGState()
                        ctx.setAlpha(CGFloat(opacity))
                        ctx.beginTransparencyLayer(auxiliaryInfo: nil)
                        drawObject(object, in: ctx, context: context)
                        ctx.endTransparencyLayer()
                        ctx.restoreGState()
                    } else {
                        drawObject(object, in: ctx, context: context)
                    }
                }
            }
            flush()
            if translucent {
                ctx.endTransparencyLayer()
                ctx.restoreGState()
            }
        }
    }

    static func cgColor(_ hex: String?, opacity: Double = 1, fallback: CGColor = UIColor.black.cgColor) -> CGColor { // ink-content: a stroke color the file cannot name is drawn black ink
        guard let hex, let color = InkColor(hex: hex) else { return fallback }
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * opacity)
    }

    // MARK: Strokes

    static func drawStroke(_ stroke: InkStroke, in ctx: CGContext, context: CanvasRenderContext) {
        if stroke.fillOutline.count >= 6, let fill = stroke.fillColor {
            ctx.addPath(InkGeometry.path(outline: stroke.fillOutline))
            ctx.setFillColor(cgColor(fill))
            ctx.fillPath(using: .winding)
        }
        guard stroke.outline.count >= 6 else { return }
        let path = InkGeometry.path(outline: stroke.outline)
        switch stroke.style.tool {
        case .tape:
            drawTape(stroke, path: path, open: context.openTape.contains(stroke.id), in: ctx)
        case .pencil:
            // The pencil's grain (pencil T3): the fill through the core's grain, cell by cell, so
            // the paper's tooth shows as it does in the PDF and on the other platforms.
            // A big stroke in pieces along the grain's blocks; past PencilGrain.maxSideBlocks a plain
            // fill, as the wet stroke was.
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip(using: .winding)
            let box = path.boundingBoxOfPath
            ctx.setFillColor(cgColor(stroke.style.color, opacity: Double(stroke.opacity)))
            if let pieces = PencilGrain.pieces(of: box) {
                for piece in pieces {
                    ctx.saveGState()
                    if pieces.count > 1 {
                        // Hard piece edges: two soft edges side by side would leave a faint seam.
                        ctx.setShouldAntialias(false)
                    }
                    if let grain = PencilGrain.mask(strokeId: stroke.id, box: piece) {
                        // The mask also keeps the fill inside its piece.
                        ctx.clip(to: grain.rect, mask: grain.image)
                    }
                    ctx.fill(piece)
                    ctx.restoreGState()
                }
            } else {
                ctx.fill(box)
            }
            ctx.restoreGState()
        case .watercolor:
            // The core's layers: bleed, body, rim, pools and paper (watercolor T2, T5).
            let dark = context.darkPage
            let key = "\(stroke.id)|\(stroke.style.color)|\(stroke.style.width)|\(stroke.bbox)|\(stroke.outline.count)|\(dark)|\(DisplaySettings.shared.eink)"
            WatercolorRenderer.draw(stroke, paint: { context.watercolorPaint?(stroke.id, dark) }, tile: context.watercolorTile, key: key, in: ctx)
        case .softpaint:
            // Feathered edge: the fill blurred outward by half the width.
            ctx.saveGState()
            let color = cgColor(stroke.style.color, opacity: Double(stroke.opacity))
            ctx.setShadow(offset: .zero, blur: max(2, CGFloat(stroke.style.width) * 0.6), color: color)
            ctx.addPath(path)
            ctx.setFillColor(color)
            ctx.fillPath(using: .winding)
            ctx.restoreGState()
        default:
            // One fill with the nonzero rule: a highlight that crosses itself has one color (Highlighter T2).
            ctx.saveGState()
            ctx.setBlendMode(highlightBlend(stroke, darkPage: context.darkPage))
            ctx.addPath(path)
            ctx.setFillColor(cgColor(stroke.style.color, opacity: Double(stroke.opacity)))
            ctx.fillPath(using: .winding)
            ctx.restoreGState()
        }
    }

    /// How a stroke meets the page: a highlight on a dark page is screened, so it stays visible
    /// there (Highlighter T3); everything else is drawn normally.
    static func highlightBlend(_ stroke: InkStroke, darkPage: Bool) -> CGBlendMode {
        stroke.style.tool == .highlighter && darkPage ? .screen : .normal
    }

    /// Tape: the strip with its pattern, or only its edge while it is open (PEN-22).
    static func drawTape(_ stroke: InkStroke, path: CGPath, open: Bool, in ctx: CGContext) {
        let base = InkColor(hex: stroke.style.color) ?? InkColor(red: 1, green: 0.91, blue: 0.66)
        ctx.saveGState()
        if open {
            ctx.addPath(path)
            ctx.setFillColor(CGColor(srgbRed: base.red, green: base.green, blue: base.blue, alpha: 0.12))
            ctx.fillPath(using: .winding)
            ctx.addPath(path)
            ctx.setStrokeColor(CGColor(srgbRed: base.red * 0.7, green: base.green * 0.7, blue: base.blue * 0.7, alpha: 0.8))
            ctx.setLineWidth(0.8)
            ctx.setLineDash(phase: 0, lengths: [3, 3])
            ctx.strokePath()
            ctx.restoreGState()
            return
        }
        ctx.addPath(path)
        ctx.setFillColor(CGColor(srgbRed: base.red, green: base.green, blue: base.blue, alpha: 1))
        ctx.fillPath(using: .winding)
        let ink = CGColor(srgbRed: base.red * 0.72, green: base.green * 0.72, blue: base.blue * 0.72, alpha: 0.55)
        let box = path.boundingBoxOfPath
        ctx.addPath(path)
        ctx.clip(using: .winding)
        ctx.setStrokeColor(ink)
        ctx.setFillColor(ink)
        switch stroke.pattern ?? "solid" {
        case "stripes":
            ctx.setLineWidth(2)
            var x = box.minX - box.height
            while x < box.maxX {
                ctx.move(to: CGPoint(x: x, y: box.maxY))
                ctx.addLine(to: CGPoint(x: x + box.height, y: box.minY))
                x += 7
            }
            ctx.strokePath()
        case "dots":
            var y = box.minY + 3
            while y < box.maxY {
                var x = box.minX + 3
                while x < box.maxX {
                    ctx.fillEllipse(in: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4))
                    x += 7
                }
                y += 7
            }
        case "checks":
            let step: CGFloat = 6
            var row = 0
            var y = box.minY
            while y < box.maxY {
                var x = box.minX + (row % 2 == 0 ? 0 : step)
                while x < box.maxX {
                    ctx.fill(CGRect(x: x, y: y, width: step, height: step))
                    x += step * 2
                }
                y += step
                row += 1
            }
        case "washi":
            ctx.setLineWidth(1)
            var x = box.minX + 4
            while x < box.maxX {
                ctx.strokeEllipse(in: CGRect(x: x - 2.5, y: box.midY - 2.5, width: 5, height: 5))
                ctx.move(to: CGPoint(x: x + 5, y: box.minY))
                ctx.addLine(to: CGPoint(x: x + 5, y: box.maxY))
                x += 12
            }
            ctx.strokePath()
        default:
            break
        }
        ctx.restoreGState()
    }

    // MARK: Objects

    static func drawObject(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        if object.isFill {
            // Fill within lines (PEN-32): the outline is already where the
            // object is, rotation included; nonzero rule.
            if let path = InkTools.path(object.fillRings) {
                let paint = object.fillPaint
                let color = InkColor(hex: paint.color) ?? InkColor(red: 1, green: 0.85, blue: 0.3)
                ctx.setFillColor(CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: paint.opacity))
                ctx.addPath(path)
                ctx.fillPath(using: .winding)
            }
            return
        }
        if object.kind != .connector, object.rot != 0 {
            ctx.concatenate(object.transform)
        }
        let rect = object.kind == .text ? TextBoxLayout.frame(of: object, spans: context.markdownSpans) : object.rect
        switch object.kind {
        case .text:
            guard object.id != context.editingObject else { break }
            drawTextBox(object, rect: rect, in: ctx, context: context)
        case .table:
            drawTable(object, in: ctx, context: context)
        case .image:
            drawImage(object, in: ctx, context: context)
        case .sticker:
            drawSticker(object, in: ctx, context: context)
        case .link:
            drawLinkArea(rect, missing: context.missingLinks.contains(object.id), in: ctx)
        case .linkCard:
            drawLinkCard(object, in: ctx)
        case .frame:
            drawFrame(object, in: ctx, context: context)
        case .connector:
            drawConnector(object, in: ctx)
        case .checkbox:
            drawCheckbox(object, in: ctx)
        case .unknown:
            // Formulas and graphs (M5) arrive as unknown kinds from the canvas API.
            if !drawMathObject(object, in: ctx), !drawStickyObject(object, in: ctx, context: context),
               !drawVideoObject(object, in: ctx, context: context) { drawUnknown(rect, in: ctx) }
        }
        if object.link != nil, object.kind != .link {
            drawLinkBadge(at: CGPoint(x: rect.maxX, y: rect.minY), missing: context.missingLinks.contains(object.id), in: ctx)
        }
    }

    private static func drawTextBox(_ object: InkObject, rect: CGRect, in ctx: CGContext, context: CanvasRenderContext) {
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let radius = CGFloat((style["radius"] as? NSNumber)?.doubleValue ?? 0)
        let shape = CGPath(roundedRect: rect, cornerWidth: min(radius, rect.width / 2), cornerHeight: min(radius, rect.height / 2), transform: nil)
        if let bg = style["bg"] as? String {
            ctx.addPath(shape)
            ctx.setFillColor(cgColor(bg))
            ctx.fillPath()
        }
        if let border = style["border"] as? [String: Any] {
            ctx.addPath(shape)
            ctx.setStrokeColor(cgColor(border["color"] as? String))
            ctx.setLineWidth(CGFloat((border["width"] as? NSNumber)?.doubleValue ?? 1))
            if (border["style"] as? String) == "dashed" { ctx.setLineDash(phase: 0, lengths: [4, 3]) }
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
        }
        let text = TextBoxLayout.attributed(object, spans: context.markdownSpans)
        let padding = TextBoxLayout.padding(object)
        UIGraphicsPushContext(ctx)
        text.draw(
            with: rect.insetBy(dx: padding, dy: padding),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        )
        UIGraphicsPopContext()
    }

    private static func drawTable(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) {
        let layout = TableLayout(object)
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let borders = style["borders"] as? String ?? "all"
        let line = cgColor(style["lineColor"] as? String ?? "#9AA5A7FF")
        let headerFill = cgColor(style["headerBg"] as? String ?? "#E8EEEFFF")
        let striped = (style["striped"] as? NSNumber)?.boolValue ?? false
        for (r, row) in layout.rows.enumerated() {
            for (c, column) in layout.columns.enumerated() {
                let cell = layout.cellRect(row: r, column: c)
                let key = "\(row.id):\(column.id)"
                if let bg = object.value(at: "cells.\(key).bg") as? String {
                    ctx.setFillColor(cgColor(bg))
                    ctx.fill(cell)
                } else if row.header {
                    ctx.setFillColor(headerFill)
                    ctx.fill(cell)
                } else if striped, r % 2 == 0 {
                    ctx.setFillColor(cgColor("#F4F7F7FF"))
                    ctx.fill(cell)
                }
                let md = object.value(at: "cells.\(key).md") as? String ?? ""
                guard !md.isEmpty else { continue }
                let font = UIFont.systemFont(ofSize: 13, weight: row.header ? .semibold : .regular)
                let paragraph = NSMutableParagraphStyle()
                paragraph.baseWritingDirection = .natural
                paragraph.alignment = .natural
                let text = TextBoxLayout.inline(md, font: font, color: UIColor(cgColor: cgColor(style["color"] as? String ?? "#1A1A1AFF")), paragraph: paragraph)
                UIGraphicsPushContext(ctx)
                text.draw(with: cell.insetBy(dx: 6, dy: 5), options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], context: nil)
                UIGraphicsPopContext()
            }
        }
        ctx.setStrokeColor(line)
        ctx.setLineWidth(0.75)
        let frame = layout.frame
        if borders == "all" || borders == "horizontal" {
            var y = frame.minY
            ctx.move(to: CGPoint(x: frame.minX, y: y))
            ctx.addLine(to: CGPoint(x: frame.maxX, y: y))
            for row in layout.rows {
                y += row.height
                ctx.move(to: CGPoint(x: frame.minX, y: y))
                ctx.addLine(to: CGPoint(x: frame.maxX, y: y))
            }
        }
        if borders == "all" {
            for x in layout.columnEdges {
                ctx.move(to: CGPoint(x: x, y: frame.minY))
                ctx.addLine(to: CGPoint(x: x, y: frame.maxY))
            }
        }
        ctx.strokePath()
    }

    private static func drawImage(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) {
        let rect = object.rect
        guard let src = object.string("src"), let image = ObjectImageCache.shared.image(atPath: context.assetPath(src)) else {
            drawLoading(rect, in: ctx)
            return
        }
        let radius = CGFloat(object.number("radius") ?? 0)
        let opacity = CGFloat(object.number("opacity") ?? 1)
        ctx.saveGState()
        ctx.setAlpha(opacity)
        if radius > 0 {
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: min(radius, rect.width / 2), cornerHeight: min(radius, rect.height / 2), transform: nil))
            ctx.clip()
        }
        // The apps write `flipH` and `flipV` (Flip in the image menu); the core
        // toggles `flip` when a mirror transform hits the image.
        let flipH = (object.bool("flipH") == true) != (object.bool("flip") == true)
        let flipV = object.bool("flipV") == true
        if flipH || flipV {
            ctx.translateBy(x: rect.midX, y: rect.midY)
            ctx.scaleBy(x: flipH ? -1 : 1, y: flipV ? -1 : 1)
            ctx.translateBy(x: -rect.midX, y: -rect.midY)
        }
        drawImage(image, crop: object.fields["crop"] as? [NSNumber], in: rect, ctx: ctx)
        ctx.restoreGState()
        if let border = object.fields["border"] as? [String: Any] {
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            ctx.setStrokeColor(cgColor(border["color"] as? String))
            ctx.setLineWidth(CGFloat((border["width"] as? NSNumber)?.doubleValue ?? 1))
            ctx.strokePath()
        }
    }

    /// Draws `image` (or its crop) filling `rect`. A crop of four values at most 1
    /// is a fraction of the image; larger values are pixels.
    static func drawImage(_ image: UIImage, crop: [NSNumber]?, in rect: CGRect, ctx: CGContext) {
        guard var cg = image.cgImage else { return }
        if let crop, crop.count == 4 {
            let values = crop.map { CGFloat($0.doubleValue) }
            let fraction = values.allSatisfy { $0 <= 1 }
            let w = CGFloat(cg.width), h = CGFloat(cg.height)
            let r = fraction
                ? CGRect(x: values[0] * w, y: values[1] * h, width: values[2] * w, height: values[3] * h)
                : CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
            if let cropped = cg.cropping(to: r.integral) { cg = cropped }
        }
        // The context is y-down; CGContext.draw expects y-up, so flip around the rect.
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.interpolationQuality = .high
        ctx.draw(cg, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    private static func drawSticker(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) {
        let rect = object.rect
        guard let src = object.string("src") else { return drawUnknown(rect, in: ctx) }
        let path = context.assetPath(src)
        ctx.saveGState()
        if object.bool("flip") == true {
            ctx.translateBy(x: rect.midX, y: 0)
            ctx.scaleBy(x: -1, y: 1)
            ctx.translateBy(x: -rect.midX, y: 0)
        }
        let ext = (path as NSString).pathExtension.lowercased()
        if ext == "svg" || ext == "inkj" {
            if let svg = ObjectImageCache.shared.svg(atPath: path, fragment: ext == "inkj" ? context.fragmentSVG : nil) {
                svg.draw(in: ctx, rect: rect)
            } else {
                drawLoading(rect, in: ctx)
            }
        } else if let image = ObjectImageCache.shared.image(atPath: path) {
            drawImage(image, crop: nil, in: rect, ctx: ctx)
        } else {
            drawLoading(rect, in: ctx)
        }
        ctx.restoreGState()
    }

    /// A light blue area with a link mark in its corner (PAG-12); gray when the target is gone.
    static func drawLinkArea(_ rect: CGRect, missing: Bool, in ctx: CGContext) {
        let color = missing ? UIColor.systemGray : UIColor(red: 0.25, green: 0.65, blue: 0.88, alpha: 1) // ink-content: the link area and its badge are drawn on the page, as the page prints them
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.setFillColor(color.withAlphaComponent(0.12).cgColor)
        ctx.fillPath()
        drawLinkBadge(at: CGPoint(x: rect.maxX, y: rect.minY), missing: missing, in: ctx)
    }

    static func drawLinkBadge(at corner: CGPoint, missing: Bool, in ctx: CGContext) {
        let color = missing ? UIColor.systemGray : UIColor(red: 0.12, green: 0.37, blue: 0.75, alpha: 1) // ink-content: the link area and its badge are drawn on the page, as the page prints them
        let badge = CGRect(x: corner.x - 7, y: corner.y - 7, width: 14, height: 14)
        ctx.setFillColor(UIColor.white.cgColor) // ink-content: the link area and its badge are drawn on the page, as the page prints them
        ctx.fillEllipse(in: badge)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: badge)
        // Two links of a chain.
        ctx.saveGState()
        ctx.translateBy(x: badge.midX, y: badge.midY)
        ctx.rotate(by: -.pi / 4)
        ctx.addPath(CGPath(roundedRect: CGRect(x: -4.5, y: -1.6, width: 5, height: 3.2), cornerWidth: 1.6, cornerHeight: 1.6, transform: nil))
        ctx.addPath(CGPath(roundedRect: CGRect(x: -0.5, y: -1.6, width: 5, height: 3.2), cornerWidth: 1.6, cornerHeight: 1.6, transform: nil))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawLinkCard(_ object: InkObject, in ctx: CGContext) {
        let rect = object.rect
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.setFillColor(UIColor(white: 0.97, alpha: 1).cgColor) // ink-content: link cards and frames are drawn on the page, as the page prints them
        ctx.fillPath()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.setStrokeColor(UIColor(white: 0.8, alpha: 1).cgColor) // ink-content: link cards and frames are drawn on the page, as the page prints them
        ctx.setLineWidth(1)
        ctx.strokePath()
        let title = object.string("title") ?? object.string("url") ?? ""
        let url = object.string("url") ?? ""
        UIGraphicsPushContext(ctx)
        NSAttributedString(string: title, attributes: [
            .font: UIFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: UIColor(white: 0.1, alpha: 1), // ink-content: link cards and frames are drawn on the page, as the page prints them
        ]).draw(with: CGRect(x: rect.minX + 12, y: rect.minY + 10, width: rect.width - 24, height: 20),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        NSAttributedString(string: url, attributes: [
            .font: UIFont.systemFont(ofSize: 12), .foregroundColor: UIColor(white: 0.42, alpha: 1), // ink-content: link cards and frames are drawn on the page, as the page prints them
        ]).draw(with: CGRect(x: rect.minX + 12, y: rect.minY + 32, width: rect.width - 24, height: 18),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], context: nil)
        UIGraphicsPopContext()
    }

    private static func drawFrame(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) {
        let rect = object.rect
        if context.boardFrameLabels {
            drawBoardFrame(rect, name: object.string("name") ?? "", dark: context.darkPage, in: ctx)
            return
        }
        ctx.addRect(rect)
        ctx.setStrokeColor(UIColor(white: 0.55, alpha: 1).cgColor) // ink-content: link cards and frames are drawn on the page, as the page prints them
        ctx.setLineWidth(1)
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
        let name = object.string("name") ?? ""
        guard !name.isEmpty else { return }
        UIGraphicsPushContext(ctx)
        NSAttributedString(string: name, attributes: [
            .font: UIFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: UIColor(white: 0.35, alpha: 1), // ink-content: link cards and frames are drawn on the page, as the page prints them
        ]).draw(at: CGPoint(x: rect.minX, y: rect.minY - 20))
        UIGraphicsPopContext()
    }

    /// The frame name belongs to the board bitmap. It moves with the frame
    /// without a view or a geometry pass per object during pan and zoom.
    private static func drawBoardFrame(_ rect: CGRect, name: String, dark: Bool, in ctx: CGContext) {
        let theme = dark ? Tokens.dark : Tokens.light
        let edge = UIBezierPath(roundedRect: rect, cornerRadius: 22)
        ctx.setStrokeColor(UIColor(theme.outlineStrong).cgColor)
        ctx.setLineWidth(2)
        ctx.setLineDash(phase: 0, lengths: [6, 4])
        ctx.addPath(edge.cgPath)
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
        guard !name.isEmpty, rect.width > 64 else { return }
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        paragraph.baseWritingDirection = .natural
        let title = NSAttributedString(string: name, attributes: [
            .font: UIFont.systemFont(ofSize: 16, weight: .semibold),
            .foregroundColor: UIColor(theme.surface), .paragraphStyle: paragraph
        ])
        let measured = title.size()
        let tab = CGRect(x: rect.minX + 18, y: rect.minY - 17, width: min(ceil(measured.width) + 28, rect.width - 36), height: 32)
        ctx.setFillColor(UIColor(theme.onSurface).cgColor)
        ctx.addPath(UIBezierPath(roundedRect: tab, cornerRadius: 10).cgPath)
        ctx.fillPath()
        UIGraphicsPushContext(ctx)
        title.draw(in: tab.insetBy(dx: 14, dy: max(0, floor((tab.height - measured.height) / 2))))
        UIGraphicsPopContext()
    }

    private static func drawConnector(_ object: InkObject, in ctx: CGContext) {
        // The core gives `path` as a polygon to fill (nonzero): the line and
        // its arrowheads, already styled. The centerline is the JSON's `line`.
        // Stroking `path` as if it were the line drew both edges of the
        // outline plus a stray arrowhead at the start.
        let line = connectorLine(object)
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let color = cgColor(style["color"] as? String ?? "#1A1A1AFF")
        if object.path.count >= 6 {
            ctx.addPath(InkGeometry.path(outline: object.path))
            ctx.setFillColor(color)
            ctx.fillPath(using: .winding)
        } else if line.count >= 2 {
            // No outline (the stub core): stroke the centerline, add the heads.
            let points = line
            let width = CGFloat((style["width"] as? NSNumber)?.doubleValue ?? 1.42)
            let radius = CGFloat(object.number("radius") ?? 6)
            let path = CGMutablePath()
            path.move(to: points[0])
            if (object.string("route") ?? "elbow") == "elbow", points.count > 2 {
                for i in 1..<(points.count - 1) {
                    path.addArc(tangent1End: points[i], tangent2End: points[i + 1], radius: radius)
                }
                path.addLine(to: points[points.count - 1])
            } else {
                path.addLines(between: points)
            }
            ctx.addPath(path)
            ctx.setStrokeColor(color)
            ctx.setLineWidth(width)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.strokePath()
            let heads = object.string("heads") ?? "end"
            if heads == "end" || heads == "both" {
                drawArrowhead(tip: points[points.count - 1], from: points[points.count - 2], width: width, color: color, in: ctx)
            }
            if heads == "start" || heads == "both" {
                drawArrowhead(tip: points[0], from: points[1], width: width, color: color, in: ctx)
            }
        }
        let points = line
        guard points.count >= 2 else { return }
        let label = object.string("label") ?? ""
        guard !label.isEmpty else { return }
        let mid = midpoint(of: points)
        let text = NSAttributedString(string: label, attributes: [
            .font: UIFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: UIColor(cgColor: color),
        ])
        let size = text.size()
        let box = CGRect(x: mid.x - size.width / 2 - 4, y: mid.y - size.height / 2 - 2, width: size.width + 8, height: size.height + 4)
        ctx.setFillColor(UIColor.white.cgColor) // ink-content: a connector label sits on white on the page, as it prints
        ctx.addPath(CGPath(roundedRect: box, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.fillPath()
        UIGraphicsPushContext(ctx)
        text.draw(at: CGPoint(x: box.minX + 4, y: box.minY + 2))
        UIGraphicsPopContext()
    }

    /// A connector's centerline: the core's computed `line`, else its two ends.
    static func connectorLine(_ object: InkObject) -> [CGPoint] {
        let fields = object.fields
        if let line = fields["line"] as? [NSNumber], line.count >= 4 {
            return InkGeometry.points(line.map(\.floatValue))
        }
        func end(_ key: String) -> CGPoint? {
            guard let end = fields[key] as? [String: Any], let p = end["point"] as? [NSNumber], p.count >= 2 else { return nil }
            return CGPoint(x: p[0].doubleValue, y: p[1].doubleValue)
        }
        guard let a = end("from"), let b = end("to") else { return [] }
        let waypoints = (fields["waypoints"] as? [[NSNumber]] ?? []).compactMap { $0.count >= 2 ? CGPoint(x: $0[0].doubleValue, y: $0[1].doubleValue) : nil }
        return [a] + waypoints + [b]
    }

    static func drawArrowhead(tip: CGPoint, from: CGPoint, width: CGFloat, color: CGColor, in ctx: CGContext) {
        let angle = atan2(tip.y - from.y, tip.x - from.x)
        let length = max(8, width * 4)
        let spread: CGFloat = .pi / 7
        let a = CGPoint(x: tip.x - length * cos(angle - spread), y: tip.y - length * sin(angle - spread))
        let b = CGPoint(x: tip.x - length * cos(angle + spread), y: tip.y - length * sin(angle + spread))
        ctx.move(to: tip)
        ctx.addLine(to: a)
        ctx.addLine(to: b)
        ctx.closePath()
        ctx.setFillColor(color)
        ctx.fillPath()
    }

    /// The point halfway along a polyline.
    static func midpoint(of points: [CGPoint]) -> CGPoint {
        let total = zip(points, points.dropFirst()).reduce(CGFloat(0)) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
        var left = total / 2
        for (a, b) in zip(points, points.dropFirst()) {
            let d = hypot(b.x - a.x, b.y - a.y)
            if d >= left, d > 0 {
                let t = left / d
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
            left -= d
        }
        return points.last ?? .zero
    }

    private static func drawCheckbox(_ object: InkObject, in ctx: CGContext) {
        let rect = object.rect
        let side = min(rect.width, rect.height)
        let box = CGRect(x: rect.minX, y: rect.minY, width: side, height: side)
        let color = cgColor(object.value(at: "style.color") as? String ?? "#1A1A1AFF")
        ctx.addPath(CGPath(roundedRect: box.insetBy(dx: 1, dy: 1), cornerWidth: side * 0.18, cornerHeight: side * 0.18, transform: nil))
        ctx.setStrokeColor(color)
        ctx.setLineWidth(max(1, side * 0.08))
        ctx.strokePath()
        guard object.bool("checked") == true else { return }
        ctx.move(to: CGPoint(x: box.minX + side * 0.22, y: box.minY + side * 0.52))
        ctx.addLine(to: CGPoint(x: box.minX + side * 0.42, y: box.minY + side * 0.72))
        ctx.addLine(to: CGPoint(x: box.minX + side * 0.80, y: box.minY + side * 0.28))
        ctx.setLineWidth(max(1.5, side * 0.12))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.strokePath()
    }

    /// An object type from a newer version: a gray box that says so (PAG-19).
    static func drawUnknown(_ rect: CGRect, in ctx: CGContext) {
        let box = rect.width > 0 && rect.height > 0 ? rect : CGRect(x: rect.minX, y: rect.minY, width: 160, height: 60)
        ctx.setFillColor(UIColor(white: 0.9, alpha: 1).cgColor) // ink-content: placeholder boxes are drawn on the page, as the page prints them
        ctx.fill(box)
        UIGraphicsPushContext(ctx)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        NSAttributedString(string: CanvasL10n.tr("Update the app to see this"), attributes: [
            .font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor(white: 0.4, alpha: 1), .paragraphStyle: paragraph, // ink-content: placeholder boxes are drawn on the page, as the page prints them
        ]).draw(with: box.insetBy(dx: 6, dy: max(4, box.height / 2 - 8)), options: [.usesLineFragmentOrigin], context: nil)
        UIGraphicsPopContext()
    }

    /// A gray box with a loading mark, for assets that haven't synced yet (PAG-17).
    static func drawLoading(_ rect: CGRect, in ctx: CGContext) {
        ctx.setFillColor(UIColor(white: 0.88, alpha: 1).cgColor) // ink-content: placeholder boxes are drawn on the page, as the page prints them
        ctx.fill(rect)
        let r = min(10, min(rect.width, rect.height) / 4)
        ctx.setStrokeColor(UIColor(white: 0.6, alpha: 1).cgColor) // ink-content: placeholder boxes are drawn on the page, as the page prints them
        ctx.setLineWidth(2)
        ctx.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: r, startAngle: 0, endAngle: .pi * 1.5, clockwise: false)
        ctx.strokePath()
    }

    // MARK: Computed templates (planners)

    static func drawArt(_ art: InkTemplateArt, in ctx: CGContext) {
        for path in art.paths {
            let points = InkGeometry.points(path.outline)
            guard points.count >= 2 else { continue }
            let color = cgColor(path.color)
            ctx.beginPath()
            ctx.addLines(between: points)
            if path.fill {
                ctx.closePath()
                ctx.setFillColor(color)
                ctx.fillPath()
            } else {
                ctx.setStrokeColor(color)
                ctx.setLineWidth(0.75)
                ctx.strokePath()
            }
        }
        UIGraphicsPushContext(ctx)
        for text in art.texts {
            let weight: UIFont.Weight = text.weight >= 700 ? .bold : (text.weight >= 600 ? .semibold : (text.weight >= 500 ? .medium : .regular))
            let font = UIFont.systemFont(ofSize: CGFloat(text.size), weight: weight)
            let string = NSAttributedString(string: text.text, attributes: [.font: font, .foregroundColor: UIColor(white: 0.18, alpha: 1)]) // ink-content: page text is drawn in dark ink, as it prints
            let size = string.size()
            var x = CGFloat(text.x)
            switch text.align {
            case "center": x -= size.width / 2
            case "end": x -= size.width
            default: break
            }
            string.draw(at: CGPoint(x: x, y: CGFloat(text.y) - font.ascender))
        }
        UIGraphicsPopContext()
    }

    // MARK: Whiteboard background

    /// Dots or a grid over `rect`, finer as the zoom grows (PAG-13).
    static func drawWhiteboardBackground(_ template: String, in ctx: CGContext, rect: CGRect, zoom: CGFloat, color: CGColor) {
        guard template == "dotted" || template == "grid" else { return }
        var step: CGFloat = 20
        while step * zoom < 14 { step *= 4 }
        while step * zoom > 80 { step /= 4 }
        let startX = (rect.minX / step).rounded(.down) * step
        let startY = (rect.minY / step).rounded(.down) * step
        ctx.setFillColor(color)
        ctx.setStrokeColor(color)
        ctx.setLineWidth(0.5 / max(zoom, 0.01))
        if template == "grid" {
            var x = startX
            while x <= rect.maxX {
                ctx.move(to: CGPoint(x: x, y: rect.minY))
                ctx.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += step
            }
            var y = startY
            while y <= rect.maxY {
                ctx.move(to: CGPoint(x: rect.minX, y: y))
                ctx.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += step
            }
            ctx.strokePath()
        } else {
            let d = 1.6 / max(zoom, 0.01)
            var y = startY
            while y <= rect.maxY {
                var x = startX
                while x <= rect.maxX {
                    ctx.fillEllipse(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d))
                    x += step
                }
                y += step
            }
        }
    }
}

// MARK: - Text boxes

/// Layout of text box content: the Markdown subset styled for display (PAG-15).
enum TextBoxLayout {
    static func padding(_ object: InkObject) -> CGFloat {
        CGFloat((object.value(at: "style.padding") as? NSNumber)?.doubleValue ?? 4)
    }

    /// The font of a text box style: System, Serif (Inkstead Text), Monospace,
    /// Handwriting (Caveat), Naskh or Sans for Arabic. Fonts that aren't
    /// bundled fall back to System.
    static func font(name: String, size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        // An older name (`mono`, `caveat`) reads as today's through the core.
        switch FontNames.current(name) {
        case "serif", "inkstead-text":
            return ReadingFont.uiFont(size: size, weight: weight)
        case "monospace":
            return UIFont.monospacedSystemFont(ofSize: size, weight: weight)
        case "handwriting":
            return UIFont(name: weight >= .semibold ? "Caveat-SemiBold" : "Caveat-Medium", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case "naskh":
            return UIFont(name: weight >= .semibold ? "NotoNaskhArabic-Bold" : "NotoNaskhArabic-Regular", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        case "sans-arabic", "noto-sans-arabic":
            return UIFont(name: weight >= .semibold ? "NotoSansArabic-Bold" : "NotoSansArabic-Regular", size: size)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        default:
            // A font the library keeps from the catalog (UI-27), by its family id.
            return CatalogFonts.font(id: name, size: size, weight: weight)
                ?? UIFont.systemFont(ofSize: size, weight: weight)
        }
    }

    static func baseAttributes(_ object: InkObject) -> [NSAttributedString.Key: Any] {
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let size = CGFloat((style["size"] as? NSNumber)?.doubleValue ?? 14)
        let font = font(name: style["font"] as? String ?? "system", size: size)
        let paragraph = NSMutableParagraphStyle()
        switch style["dir"] as? String {
        case "rtl": paragraph.baseWritingDirection = .rightToLeft
        case "ltr": paragraph.baseWritingDirection = .leftToRight
        default: paragraph.baseWritingDirection = .natural
        }
        switch style["align"] as? String {
        case "center": paragraph.alignment = .center
        case "end": paragraph.alignment = paragraph.baseWritingDirection == .rightToLeft ? .left : .right
        case "justify": paragraph.alignment = .justified
        default: paragraph.alignment = .natural
        }
        paragraph.lineSpacing = size * 0.15
        let color = UIColor(cgColor: CanvasRenderer.cgColor(style["color"] as? String ?? "#1A1A1AFF"))
        return [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
    }

    /// The content styled from the core's spans, with the Markdown markers
    /// removed; without spans, a small line-based reading of the subset.
    static func attributed(_ object: InkObject, spans: ((String) -> [MarkdownSpan])?) -> NSAttributedString {
        let md = object.string("md") ?? ""
        let base = baseAttributes(object)
        let text = NSMutableAttributedString(string: md, attributes: base)
        let baseFont = base[.font] as? UIFont ?? UIFont.systemFont(ofSize: 14)
        let found = spans?(md) ?? fallbackSpans(md)
        let length = (md as NSString).length
        var hide: [NSRange] = []
        for span in found {
            let range = NSIntersectionRange(span.range, NSRange(location: 0, length: length))
            guard range.length > 0 else { continue }
            switch span.kind {
            case .heading:
                let factor: CGFloat = span.level <= 1 ? 1.6 : (span.level == 2 ? 1.35 : 1.15)
                text.addAttribute(.font, value: withTraits(baseFont, size: baseFont.pointSize * factor, bold: true), range: range)
            case .bold:
                apply(range, in: text, bold: true)
            case .italic:
                apply(range, in: text, italic: true)
            case .strike:
                text.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case .highlight:
                text.addAttribute(.backgroundColor, value: UIColor(red: 1, green: 0.88, blue: 0.3, alpha: 0.5), range: range) // ink-content: Markdown text on the page: highlight, links and done tasks as they print
            case .inlineCode, .codeBlock:
                text.addAttribute(.font, value: UIFont.monospacedSystemFont(ofSize: baseFont.pointSize * 0.92, weight: .regular), range: range)
            case .link, .url, .wikilink:
                text.addAttribute(.foregroundColor, value: UIColor(red: 0.12, green: 0.37, blue: 0.75, alpha: 1), range: range) // ink-content: Markdown text on the page: highlight, links and done tasks as they print
                text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            case .taskDone:
                text.addAttribute(.foregroundColor, value: UIColor(white: 0.5, alpha: 1), range: range) // ink-content: Markdown text on the page: highlight, links and done tasks as they print
            case .syntax:
                hide.append(range)
            default:
                break
            }
        }
        // Task boxes and bullets as marks, then the markers themselves go.
        replaceMarkers(in: text)
        for range in hide.sorted(by: { $0.location > $1.location }) where NSMaxRange(range) <= text.length {
            let marker = text.attributedSubstring(from: range).string
            // List and task markers were already turned into marks.
            if marker.hasPrefix("☐") || marker.hasPrefix("☑") || marker.hasPrefix("•") { continue }
            text.deleteCharacters(in: range)
        }
        resolveDirection(in: text, object: object)
        return text
    }

    /// `dir` `auto` (the default): each paragraph takes its direction from its
    /// first strong letter, left to right when there is none, as Android's
    /// FIRSTSTRONG_LTR does. `.natural` would follow the app's language instead,
    /// so an English box drew right-aligned in the Arabic app.
    private static func resolveDirection(in text: NSMutableAttributedString, object: InkObject) {
        let style = object.fields["style"] as? [String: Any] ?? [:]
        let dir = style["dir"] as? String ?? "auto"
        guard dir != "rtl", dir != "ltr" else { return }
        let align = style["align"] as? String ?? "start"
        let string = text.string as NSString
        string.enumerateSubstrings(in: NSRange(location: 0, length: string.length), options: [.byParagraphs, .substringNotRequired]) { _, _, enclosing, _ in
            guard enclosing.length > 0,
                  let current = text.attribute(.paragraphStyle, at: enclosing.location, effectiveRange: nil) as? NSParagraphStyle,
                  let paragraph = current.mutableCopy() as? NSMutableParagraphStyle else { return }
            let rtl = MarkdownStyler.startsRightToLeft(string.substring(with: enclosing))
            paragraph.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
            switch align {
            case "center", "justify": break
            case "end": paragraph.alignment = rtl ? .left : .right
            default: paragraph.alignment = rtl ? .right : .left
            }
            text.addAttribute(.paragraphStyle, value: paragraph, range: enclosing)
        }
    }

    private static func withTraits(_ font: UIFont, size: CGFloat? = nil, bold: Bool = false, italic: Bool = false) -> UIFont {
        if let reading = ReadingFont.adding(bold ? .traitBold : .traitItalic, to: font), size == nil { return reading }
        var traits = font.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        let descriptor = font.fontDescriptor.withSymbolicTraits(traits) ?? font.fontDescriptor
        return UIFont(descriptor: descriptor, size: size ?? font.pointSize)
    }

    private static func apply(_ range: NSRange, in text: NSMutableAttributedString, bold: Bool = false, italic: Bool = false) {
        text.enumerateAttribute(.font, in: range) { value, sub, _ in
            guard let font = value as? UIFont else { return }
            text.addAttribute(.font, value: withTraits(font, bold: bold, italic: italic), range: sub)
        }
    }

    /// `- [ ] ` and `- [x] ` become ☐ and ☑, `- ` and `* ` a bullet.
    private static func replaceMarkers(in text: NSMutableAttributedString) {
        let replacements: [(String, String)] = [("- [ ] ", "☐ "), ("- [x] ", "☑ "), ("- [X] ", "☑ "), ("- ", "• "), ("* ", "• ")]
        var location = 0
        let string = text.string as NSString
        var lineStarts: [Int] = []
        while location < string.length {
            lineStarts.append(location)
            let line = string.lineRange(for: NSRange(location: location, length: 0))
            location = NSMaxRange(line)
        }
        for start in lineStarts.reversed() {
            let current = text.string as NSString
            let line = current.lineRange(for: NSRange(location: start, length: 0))
            let content = current.substring(with: line)
            let trimmed = content.drop { $0 == " " || $0 == "\t" }
            let indent = content.count - trimmed.count
            for (marker, mark) in replacements where trimmed.hasPrefix(marker) {
                let utf16Indent = (String(content.prefix(indent)) as NSString).length
                text.replaceCharacters(in: NSRange(location: start + utf16Indent, length: (marker as NSString).length), with: mark)
                break
            }
        }
    }

    /// Headings, bold and italic without the core.
    static func fallbackSpans(_ md: String) -> [MarkdownSpan] {
        var spans: [MarkdownSpan] = []
        let ns = md as NSString
        var location = 0
        while location < ns.length {
            let line = ns.lineRange(for: NSRange(location: location, length: 0))
            let content = ns.substring(with: line)
            var level = 0
            for ch in content { if ch == "#" { level += 1 } else { break } }
            if level > 0, level <= 6, content.dropFirst(level).hasPrefix(" ") {
                spans.append(MarkdownSpan(start: line.location, end: NSMaxRange(line), kind: .heading, level: level))
                spans.append(MarkdownSpan(start: line.location, end: line.location + level + 1, kind: .syntax, level: 0))
            }
            location = NSMaxRange(line)
        }
        for (marker, kind) in [("**", MarkdownSpanKind.bold), ("_", MarkdownSpanKind.italic)] {
            var search = NSRange(location: 0, length: ns.length)
            while true {
                let open = ns.range(of: marker, options: [], range: search)
                guard open.location != NSNotFound else { break }
                let after = NSMaxRange(open)
                let close = ns.range(of: marker, options: [], range: NSRange(location: after, length: ns.length - after))
                guard close.location != NSNotFound else { break }
                spans.append(MarkdownSpan(start: open.location, end: NSMaxRange(close), kind: kind, level: 0))
                spans.append(MarkdownSpan(start: open.location, end: after, kind: .syntax, level: 0))
                spans.append(MarkdownSpan(start: close.location, end: NSMaxRange(close), kind: .syntax, level: 0))
                let next = NSMaxRange(close)
                search = NSRange(location: next, length: ns.length - next)
            }
        }
        return spans
    }

    /// Inline Markdown (bold, italic) for table cells.
    static func inline(_ md: String, font: UIFont, color: UIColor, paragraph: NSParagraphStyle) -> NSAttributedString {
        let object = InkObject(
            id: "cell", kind: .text, layer: "", z: "", x: 0, y: 0, w: 0, h: -1, rot: 0, locked: false,
            group: nil, link: nil, json: "{}", path: []
        )
        _ = object
        let text = NSMutableAttributedString(string: md, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
        var hide: [NSRange] = []
        for span in fallbackSpans(md) where span.kind != .heading {
            switch span.kind {
            case .bold: apply(span.range, in: text, bold: true)
            case .italic: apply(span.range, in: text, italic: true)
            case .syntax: hide.append(span.range)
            default: break
            }
        }
        for range in hide.sorted(by: { $0.location > $1.location }) where NSMaxRange(range) <= text.length {
            text.deleteCharacters(in: range)
        }
        return text
    }

    /// The frame a text box takes: its width, and its height (grown to fit when `h` is below zero).
    static func frame(of object: InkObject, spans: ((String) -> [MarkdownSpan])?) -> CGRect {
        let rect = object.rect
        // A box that grows has no height ("h": null; the core reports -1).
        // Boxes saved with "h": -1 come back from the core as 0.
        guard object.h <= 0 else { return rect }
        let width = max(rect.width, 40)
        let padding = padding(object)
        let text = attributed(object, spans: spans)
        let bounds = text.boundingRect(
            with: CGSize(width: width - 2 * padding, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil
        )
        return CGRect(x: rect.minX, y: rect.minY, width: width, height: max(24, ceil(bounds.height) + 2 * padding))
    }
}

// MARK: - Tables

/// Rows, columns and cell rectangles of a table object (PAG-16). Columns run
/// right to left when the table's direction is rtl.
struct TableLayout {
    struct Row { var id: String; var height: CGFloat; var header: Bool }
    struct Column { var id: String; var width: CGFloat }

    var rows: [Row]
    var columns: [Column]
    var origin: CGPoint
    var rightToLeft: Bool

    init(_ object: InkObject) {
        let fields = object.fields
        rows = (fields["rows"] as? [[String: Any]] ?? []).map {
            Row(id: $0["id"] as? String ?? "", height: CGFloat(($0["h"] as? NSNumber)?.doubleValue ?? 28),
                header: ($0["header"] as? NSNumber)?.boolValue ?? false)
        }
        columns = (fields["cols"] as? [[String: Any]] ?? []).map {
            Column(id: $0["id"] as? String ?? "", width: CGFloat(($0["w"] as? NSNumber)?.doubleValue ?? 120))
        }
        origin = CGPoint(x: CGFloat(object.x), y: CGFloat(object.y))
        rightToLeft = (object.value(at: "style.dir") as? String) == "rtl"
    }

    var width: CGFloat { columns.reduce(0) { $0 + $1.width } }
    var height: CGFloat { rows.reduce(0) { $0 + $1.height } }
    var frame: CGRect { CGRect(origin: origin, size: CGSize(width: width, height: height)) }

    /// The x of each vertical line, left to right.
    var columnEdges: [CGFloat] {
        var edges = [origin.x]
        var x = origin.x
        for column in columns {
            x += column.width
            edges.append(x)
        }
        return edges
    }

    func cellRect(row: Int, column: Int) -> CGRect {
        let y = origin.y + rows.prefix(row).reduce(0) { $0 + $1.height }
        let before = columns.prefix(column).reduce(0) { $0 + $1.width }
        let w = columns.indices.contains(column) ? columns[column].width : 0
        let x = rightToLeft ? origin.x + width - before - w : origin.x + before
        let h = rows.indices.contains(row) ? rows[row].height : 0
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// The cell under a point, as row and column indexes.
    func cell(at point: CGPoint) -> (row: Int, column: Int)? {
        for r in rows.indices {
            for c in columns.indices where cellRect(row: r, column: c).contains(point) {
                return (r, c)
            }
        }
        return nil
    }

    /// The cell under a point, or the nearest one when the point is on a border or just outside the table: a tap
    /// that hits the table (with its slop) always opens a cell. Small cells on an iPhone made taps on a line do
    /// nothing (the owner's beta, #173).
    func nearestCell(to point: CGPoint) -> (row: Int, column: Int)? {
        if let cell = cell(at: point) { return cell }
        var best: (row: Int, column: Int)?
        var bestDistance = CGFloat.infinity
        for r in rows.indices {
            for c in columns.indices {
                let rect = cellRect(row: r, column: c)
                let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
                let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
                let distance = dx * dx + dy * dy
                if distance < bestDistance { bestDistance = distance; best = (r, c) }
            }
        }
        return best
    }

    func cellKey(row: Int, column: Int) -> String? {
        guard rows.indices.contains(row), columns.indices.contains(column) else { return nil }
        return "\(rows[row].id):\(columns[column].id)"
    }
}

// MARK: - Images

/// Decoded images and SVGs of objects, by file path.
final class ObjectImageCache {
    static let shared = ObjectImageCache()

    private let images = NSCache<NSString, UIImage>()
    private var svgs: [String: SVGImage] = [:]
    private let lock = NSLock()

    init() {
        images.totalCostLimit = 256 * 1024 * 1024
    }

    func image(atPath path: String) -> UIImage? {
        if let image = images.object(forKey: path as NSString) { return image }
        guard var image = UIImage(contentsOfFile: path) else { return nil }
        // An original photo keeps its EXIF orientation; the renderer draws the
        // CGImage, so turn it upright once here (crop fractions are of the upright image).
        if image.imageOrientation != .up {
            let format = UIGraphicsImageRendererFormat()
            format.scale = image.scale
            image = UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
        }
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        images.setObject(image, forKey: path as NSString, cost: cost)
        return image
    }

    func svg(atPath path: String, fragment: ((String) -> String?)?) -> SVGImage? {
        lock.lock()
        if let svg = svgs[path] {
            lock.unlock()
            return svg
        }
        lock.unlock()
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return nil }
        let source = fragment.flatMap { $0(text) } ?? text
        guard let svg = SVGImage(source) else { return nil }
        lock.lock()
        svgs[path] = svg
        lock.unlock()
        return svg
    }
}
