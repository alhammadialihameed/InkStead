// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit

// Sticky notes on the page (PAG-26, flow 2 `Sticky note: open`, `Sticky notes: folded`). The canvas
// API hands them over as objects of an unknown kind with their JSON; the core gives their box: the
// open note, grown with its text, or the 20 mm square of a folded one. Their handwriting is page ink
// anchored to them, drawn with the rest of the ink (the core hides it while a note is folded).

/// What the app needs to know about a sticky note, read from its JSON.
struct StickyNote: Equatable {
    /// The five paper colors (yellow, pink, blue, green, orange), the core's `objects::sticky::COLORS`.
    static let colors = ["#FFE9A8FF", "#FFD3DCFF", "#CFE6FFFF", "#D3F1D0FF", "#FFDDB8FF"]
    /// 60 mm and 20 mm, in points.
    static let side: CGFloat = 60 * 72 / 25.4
    static let foldedSide: CGFloat = 20 * 72 / 25.4
    /// The room between the note's edge and its text, and the text size (the core's).
    static let padding: CGFloat = 8
    static let textSize: CGFloat = 14
    /// The ink color of a note's text: notes are paper, the same in light and dark.
    static let ink = "#1A1A1AFF"

    var color: String
    var folded: Bool
    var text: String

    init?(_ object: InkObject) {
        guard object.kind == .unknown, object.string("type") == "sticky" else { return nil }
        let fields = object.fields
        color = fields["color"] as? String ?? Self.colors[0]
        folded = (fields["folded"] as? NSNumber)?.boolValue ?? false
        let children = fields["children"] as? [[String: Any]] ?? []
        // The core keeps the text in a text child; the stub in `md`.
        text = children.first { $0["type"] as? String == "text" }?["md"] as? String ?? fields["md"] as? String ?? ""
    }

    /// The first line without Markdown markers: what a folded note shows and VoiceOver reads.
    var firstLine: String {
        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            var t = line.trimmingCharacters(in: .whitespaces)
            while t.hasPrefix("#") { t.removeFirst() }
            for marker in ["- [ ] ", "- [x] ", "- ", "* "] where t.hasPrefix(marker) {
                t.removeFirst(marker.count)
            }
            t = t.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
                .trimmingCharacters(in: .whitespaces)
            if !t.isEmpty { return t }
        }
        return ""
    }

    /// The box the note shows: the core's (the open note, or the 20 mm square at its top left
    /// corner when folded).
    static func shownRect(_ object: InkObject, folded: Bool) -> CGRect {
        let r = object.rect
        return folded ? CGRect(x: r.minX, y: r.minY, width: foldedSide, height: foldedSide) : r
    }

    /// "Sticky note: <first line>, folded" (PAG-26 edge cases; HIG Accessibility).
    var accessibilityLabel: String {
        let line = firstLine.isEmpty ? CanvasL10n.tr("Empty") : firstLine
        return CanvasL10n.format(folded ? "Sticky note: %@, folded" : "Sticky note: %@, open", line)
    }
}

extension InkObject {
    var isSticky: Bool { kind == .unknown && string("type") == "sticky" }
}

extension CanvasRenderer {
    /// Draws a sticky note; false for other unknown objects. The context is already turned with
    /// the note.
    static func drawStickyObject(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) -> Bool {
        guard let note = StickyNote(object) else { return false }
        let rect = StickyNote.shownRect(object, folded: note.folded)
        // Paper with a soft shadow below, as a note lifted off the page.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: 1.5), blur: 4, color: cgColor("#00000033"))
        ctx.setFillColor(cgColor(note.color))
        ctx.fill(rect)
        ctx.restoreGState()
        if note.folded {
            // The first line, and a turned-down corner.
            UIGraphicsPushContext(ctx)
            drawStickyText(note.firstLine, in: rect.insetBy(dx: 4, dy: 4), lines: 3, size: 9)
            UIGraphicsPopContext()
            let corner = rect.width * 0.28
            let fold = CGMutablePath()
            fold.move(to: CGPoint(x: rect.maxX - corner, y: rect.maxY))
            fold.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
            fold.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.maxY - corner))
            fold.closeSubpath()
            ctx.addPath(fold)
            ctx.setFillColor(cgColor("#0000001F"))
            ctx.fillPath()
            return true
        }
        guard object.id != context.editingObject, !note.text.isEmpty else { return true }
        let inset = rect.insetBy(dx: StickyNote.padding, dy: StickyNote.padding)
        ctx.saveGState()
        ctx.clip(to: inset)
        UIGraphicsPushContext(ctx)
        drawStickyText(note.text, in: inset, lines: 0, size: StickyNote.textSize)
        UIGraphicsPopContext()
        ctx.restoreGState()
        return true
    }

    private static func drawStickyText(_ text: String, in rect: CGRect, lines: Int, size: CGFloat) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = lines == 0 ? .byWordWrapping : .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: size, weight: lines == 0 ? .regular : .semibold),
            .foregroundColor: UIColor(cgColor: cgColor(StickyNote.ink)),
            .paragraphStyle: paragraph,
        ]
        (text as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine],
                                attributes: attributes, context: nil)
    }
}
