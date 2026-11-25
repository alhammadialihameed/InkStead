// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import CoreText
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The group 5 things the canvas draws on the page (Lasso selection, Ruler, Guide line, Laser pointer, Finger chip,
/// Text box, Table, Link chip, Whiteboard minimap, Connector, Tape strip, Presence cursor, Sticky note, Video on the
/// page, Live math answer, Formula and graph): drawing helpers the canvas (InkCanvasView) calls in its `CGContext`,
/// every color from the element's tokens in the current theme (`ink`). Positions and sizes are in points of the
/// context. Marks on the page get a halo under them so they read on a tinted page. VoiceOver reaches them through
/// `InkCanvasReader`. The same names and scope as Android's InkCanvasDraw and HarmonyOS's InkCanvasHelpers.
public enum InkCanvasDraw {
    // MARK: Shared pieces

    /// A line through `points` with its halo under it, 2 pt wider each side; `dash` empty for solid.
    public static func haloLine(_ cg: CGContext, points: [CGPoint], color: Color, halo: Color, width: CGFloat, dash: [CGFloat] = []) {
        guard points.count >= 2 else { return }
        cg.saveGState()
        defer { cg.restoreGState() }
        cg.setLineCap(.round)
        cg.setLineJoin(.round)
        cg.addLines(between: points)
        cg.setStrokeColor(cgColor(halo))
        cg.setLineWidth(width + 4)
        cg.strokePath()
        cg.addLines(between: points)
        cg.setStrokeColor(cgColor(color))
        cg.setLineWidth(width)
        cg.setLineDash(phase: 0, lengths: dash)
        cg.strokePath()
    }

    /// A dashed frame with its halo (Lasso selection, a placed sticker, the zoom box).
    public static func dashedFrame(_ cg: CGContext, _ r: CGRect, color: Color, halo: Color) {
        haloLine(cg, points: [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY),
                              CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)],
                 color: color, halo: halo, width: 1.5, dash: [5, 4])
    }

    /// A round handle: its fill and 1.5 pt edge.
    public static func handle(_ cg: CGContext, at: CGPoint, fill: Color, edge: Color) {
        let r = CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)
        cg.setFillColor(cgColor(fill))
        cg.fillEllipse(in: r)
        cg.setStrokeColor(cgColor(edge))
        cg.setLineWidth(1.5)
        cg.setLineDash(phase: 0, lengths: [])
        cg.strokeEllipse(in: r.insetBy(dx: 0.75, dy: 0.75))
    }

    /// The four corner handles of a frame.
    public static func corners(_ cg: CGContext, _ r: CGRect, fill: Color, edge: Color) {
        for p in [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)] {
            handle(cg, at: p, fill: fill, edge: edge)
        }
    }

    /// A pill with words, centred on `at`: the measure chips, a link chip, the answer chip. Returns where it is.
    @discardableResult
    public static func chip(_ cg: CGContext, _ words: String, at: CGPoint, fill: Color, label: Color, size: CGFloat = 12) -> CGRect {
        let line = textLine(words, size: size, color: label)
        let bounds = CTLineGetBoundsWithOptions(line, [])
        let w = bounds.width + 16, h: CGFloat = 22
        let r = CGRect(x: at.x - w / 2, y: at.y - h / 2, width: w, height: h)
        cg.setFillColor(cgColor(fill))
        cg.addPath(CGPath(roundedRect: r, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil))
        cg.fillPath()
        draw(cg, line, centredAt: at)
        return r
    }

    // MARK: The elements

    /// Lasso selection: the dashed frame, its handles, and the chip with what is chosen ("3 strokes").
    public static func lasso(_ cg: CGContext, ink: Tokens.Color, rect r: CGRect, words: String, active: Bool) {
        dashedFrame(cg, r, color: LassoSelectionTokens.line(ink), halo: LassoSelectionTokens.halo(ink))
        corners(cg, r, fill: active ? LassoSelectionTokens.handleActive(ink) : LassoSelectionTokens.handle(ink), edge: LassoSelectionTokens.handleEdge(ink))
        if !words.isEmpty {
            chip(cg, words, at: CGPoint(x: r.midX, y: r.minY - 18), fill: LassoSelectionTokens.chip(ink), label: LassoSelectionTokens.chipLabel(ink))
        }
    }

    /// Ruler: its body along the angle from `at`, a mark every 5 mm (`mm` points between marks), and the angle chip.
    public static func ruler(_ cg: CGContext, ink: Tokens.Color, at: CGPoint, length: CGFloat, degrees: CGFloat, mm: CGFloat, words: String) {
        cg.saveGState()
        cg.translateBy(x: at.x, y: at.y)
        cg.rotate(by: degrees * .pi / 180)
        cg.setFillColor(cgColor(RulerTokens.body(ink)))
        cg.addPath(CGPath(roundedRect: CGRect(x: 0, y: 0, width: length, height: 56), cornerWidth: 8, cornerHeight: 8, transform: nil))
        cg.fillPath()
        cg.setStrokeColor(cgColor(RulerTokens.mark(ink)))
        cg.setLineWidth(1)
        var i = 0
        while mm > 0, CGFloat(i) * mm <= length {
            let x = CGFloat(i) * mm, tall: CGFloat = i % 2 == 0 ? 14 : 8
            cg.move(to: CGPoint(x: x, y: 0))
            cg.addLine(to: CGPoint(x: x, y: tall))
            i += 1
        }
        cg.strokePath()
        cg.restoreGState()
        if !words.isEmpty {
            chip(cg, words, at: CGPoint(x: at.x, y: at.y - 20), fill: RulerTokens.chip(ink), label: RulerTokens.chipLabel(ink))
        }
    }

    /// Guide line: across the page with its halo, a handle at each end and its chip ("Horizontal").
    public static func guideLine(_ cg: CGContext, ink: Tokens.Color, from: CGPoint, to: CGPoint, words: String) {
        haloLine(cg, points: [from, to], color: GuideLineTokens.line(ink), halo: GuideLineTokens.halo(ink), width: 1, dash: [6, 4])
        handle(cg, at: from, fill: GuideLineTokens.handle(ink), edge: GuideLineTokens.handleIcon(ink))
        handle(cg, at: to, fill: GuideLineTokens.handle(ink), edge: GuideLineTokens.handleIcon(ink))
        if !words.isEmpty {
            chip(cg, words, at: CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 - 16), fill: GuideLineTokens.chip(ink), label: GuideLineTokens.chipLabel(ink))
        }
    }

    /// Laser pointer: the trail in the pen's `color` on its halo.
    public static func laser(_ cg: CGContext, ink: Tokens.Color, color: Color, points: [CGPoint]) {
        haloLine(cg, points: points, color: color, halo: LaserPointerTokens.halo(ink), width: 4)
    }

    /// Finger chip: the pill near the finger that says what a finger does now ("Finger draws").
    public static func fingerChip(_ cg: CGContext, ink: Tokens.Color, words: String, at: CGPoint) {
        let line = textLine(words, size: 13, color: FingerChipTokens.label(ink))
        let w = CTLineGetBoundsWithOptions(line, []).width + 24, h: CGFloat = 32
        let r = CGRect(x: at.x - w / 2, y: at.y - h / 2, width: w, height: h)
        let pill = CGPath(roundedRect: r, cornerWidth: h / 2, cornerHeight: h / 2, transform: nil)
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(FingerChipTokens.halo(ink)))
        cg.setLineWidth(4)
        cg.addPath(pill)
        cg.strokePath()
        cg.setFillColor(cgColor(FingerChipTokens.pill(ink)))
        cg.addPath(pill)
        cg.fillPath()
        cg.setStrokeColor(cgColor(FingerChipTokens.ring(ink)))
        cg.setLineWidth(1)
        cg.addPath(CGPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerWidth: h / 2 - 0.5, cornerHeight: h / 2 - 0.5, transform: nil))
        cg.strokePath()
        draw(cg, line, centredAt: at)
    }

    /// Text box: its frame (dashed until it is edited), its handle, and the cursor while editing.
    public static func textBox(_ cg: CGContext, ink: Tokens.Color, rect r: CGRect, editing: Bool, cursor: CGRect?) {
        cg.setStrokeColor(cgColor(TextBoxTokens.frame(ink)))
        cg.setLineWidth(1)
        cg.setLineDash(phase: 0, lengths: editing ? [] : [4, 3])
        cg.stroke(r)
        cg.setLineDash(phase: 0, lengths: [])
        if editing {
            handle(cg, at: CGPoint(x: r.maxX, y: r.midY), fill: TextBoxTokens.handle(ink), edge: TextBoxTokens.frame(ink))
            if let cursor {
                cg.setFillColor(cgColor(TextBoxTokens.cursor(ink)))
                cg.fill(cursor)
            }
        }
    }

    /// Table: the chosen cells' frame and the + to add a row or a column at their ends.
    public static func table(_ cg: CGContext, ink: Tokens.Color, chosen: CGRect, addRowAt: CGPoint? = nil, addColumnAt: CGPoint? = nil) {
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(TableTokens.selected(ink)))
        cg.setLineWidth(2)
        cg.stroke(chosen)
        for at in [addRowAt, addColumnAt].compactMap({ $0 }) {
            cg.setFillColor(cgColor(TableTokens.add(ink)))
            cg.fillEllipse(in: CGRect(x: at.x - 10, y: at.y - 10, width: 20, height: 20))
            cg.setStrokeColor(cgColor(TableTokens.addIcon(ink)))
            cg.setLineWidth(1.5)
            cg.move(to: CGPoint(x: at.x - 5, y: at.y)); cg.addLine(to: CGPoint(x: at.x + 5, y: at.y))
            cg.move(to: CGPoint(x: at.x, y: at.y - 5)); cg.addLine(to: CGPoint(x: at.x, y: at.y + 5))
            cg.strokePath()
        }
    }

    /// Link chip: the page link as a chip with its edge; `pressed` while the finger is on it.
    @discardableResult
    public static func linkChip(_ cg: CGContext, ink: Tokens.Color, words: String, at: CGPoint, pressed: Bool) -> CGRect {
        let r = chip(cg, words, at: at, fill: pressed ? LinkChipTokens.pressedFill(ink) : LinkChipTokens.fill(ink),
                     label: pressed ? LinkChipTokens.pressedText(ink) : LinkChipTokens.text(ink))
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(LinkChipTokens.edge(ink)))
        cg.setLineWidth(1)
        cg.addPath(CGPath(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerWidth: r.height / 2 - 0.5, cornerHeight: r.height / 2 - 0.5, transform: nil))
        cg.strokePath()
        return r
    }

    /// Whiteboard minimap: its card, the board's content as dots, and the visible frame.
    public static func minimap(_ cg: CGContext, ink: Tokens.Color, card: CGRect, content: [CGPoint], view: CGRect) {
        let path = CGPath(roundedRect: card, cornerWidth: 8, cornerHeight: 8, transform: nil)
        cg.setFillColor(cgColor(WhiteboardMinimapTokens.fill(ink)))
        cg.addPath(path)
        cg.fillPath()
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(WhiteboardMinimapTokens.edge(ink)))
        cg.setLineWidth(1)
        cg.addPath(CGPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 7.5, cornerHeight: 7.5, transform: nil))
        cg.strokePath()
        cg.setFillColor(cgColor(WhiteboardMinimapTokens.content(ink)))
        for p in content { cg.fill(CGRect(x: p.x, y: p.y, width: 2, height: 2)) }
        cg.setStrokeColor(cgColor(WhiteboardMinimapTokens.frame(ink)))
        cg.setLineWidth(1.5)
        cg.stroke(view)
    }

    /// Connector: its line through the points, the points (the `active` one filled) and its label plate.
    public static func connector(_ cg: CGContext, ink: Tokens.Color, points: [CGPoint], active: Int, words: String, labelAt: CGPoint) {
        for (i, p) in points.enumerated() {
            handle(cg, at: p, fill: i == active ? ConnectorTokens.pointActive(ink) : ConnectorTokens.pointFill(ink), edge: ConnectorTokens.point(ink))
        }
        if !words.isEmpty {
            chip(cg, words, at: labelAt, fill: ConnectorTokens.labelPlate(ink), label: ConnectorTokens.label(ink))
        }
    }

    /// Tape strip: the cover over what it hides and its number on a plate; `peeled` shows the edge only.
    public static func tape(_ cg: CGContext, ink: Tokens.Color, rect r: CGRect, number: String, peeled: Bool, cover: Color? = nil) {
        if peeled {
            cg.setStrokeColor(cgColor(TapeStripTokens.peeledEdge(ink)))
            cg.setLineWidth(1)
            cg.setLineDash(phase: 0, lengths: [4, 3])
            cg.stroke(r)
            cg.setLineDash(phase: 0, lengths: [])
        } else {
            cg.setFillColor(cgColor(cover ?? TapeStripTokens.cover(ink)))
            cg.fill(r)
            if !number.isEmpty {
                chip(cg, number, at: CGPoint(x: r.minX + 14, y: r.midY), fill: TapeStripTokens.numberPlate(ink), label: TapeStripTokens.number(ink))
            }
        }
    }

    /// Presence cursor: someone's pointer in their `color` with its edge, and the tag with their `name`; the tag's
    /// words are black or white by contrast (`wordsOnColor`).
    public static func presenceCursor(_ cg: CGContext, ink: Tokens.Color, color: Color, name: String, at: CGPoint, wordsOnColor: Color? = nil) {
        let path = CGMutablePath()
        path.move(to: at)
        path.addLine(to: CGPoint(x: at.x, y: at.y + 18))
        path.addLine(to: CGPoint(x: at.x + 5, y: at.y + 13))
        path.addLine(to: CGPoint(x: at.x + 12, y: at.y + 13))
        path.closeSubpath()
        cg.setFillColor(cgColor(color))
        cg.addPath(path)
        cg.fillPath()
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(PresenceCursorTokens.pointerEdge(ink)))
        cg.setLineWidth(1.5)
        cg.setLineJoin(.round)
        cg.addPath(path)
        cg.strokePath()
        guard !name.isEmpty else { return }
        let line = textLine(name, size: 12, color: wordsOnColor ?? PresenceCursorTokens.tag(ink))
        let w = CTLineGetBoundsWithOptions(line, []).width + 12
        let tag = CGRect(x: at.x + 10, y: at.y + 16, width: w, height: 20)
        cg.setFillColor(cgColor(color))
        cg.addPath(CGPath(roundedRect: tag, cornerWidth: 6, cornerHeight: 6, transform: nil))
        cg.fillPath()
        draw(cg, line, centredAt: CGPoint(x: tag.midX, y: tag.midY))
    }

    /// Sticky note: its move handle, with the ring while it is chosen.
    public static func stickyHandle(_ cg: CGContext, ink: Tokens.Color, at: CGPoint, chosen: Bool) {
        handle(cg, at: at, fill: StickyNoteTokens.handle(ink), edge: chosen ? StickyNoteTokens.handleRing(ink) : StickyNoteTokens.handle(ink))
    }

    /// Video on the page: the progress (played up to `share`, 0 to 1) and the time plate.
    public static func videoBar(_ cg: CGContext, ink: Tokens.Color, rect r: CGRect, time: String, share: CGFloat) {
        let h: CGFloat = 4
        cg.setFillColor(cgColor(VideoOnPageTokens.track(ink)))
        cg.fill(CGRect(x: r.minX, y: r.maxY - h, width: r.width, height: h))
        cg.setFillColor(cgColor(VideoOnPageTokens.played(ink)))
        cg.fill(CGRect(x: r.minX, y: r.maxY - h, width: r.width * min(max(share, 0), 1), height: h))
        if !time.isEmpty {
            chip(cg, time, at: CGPoint(x: r.maxX - 30, y: r.maxY - 18), fill: VideoOnPageTokens.plate(ink), label: VideoOnPageTokens.time(ink))
        }
    }

    /// Live math answer: the answer after "=" in its color at `size` points, with the ring while it is focused.
    public static func mathAnswer(_ cg: CGContext, ink: Tokens.Color, answer: String, at: CGPoint, size: CGFloat, focused: Bool) {
        let line = textLine(answer, size: size, color: LiveMathAnswerTokens.answer(ink))
        let b = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
        let box = CGRect(x: at.x, y: at.y, width: b.width, height: size * 1.2)
        draw(cg, line, centredAt: CGPoint(x: box.midX, y: box.midY))
        if focused {
            cg.setLineDash(phase: 0, lengths: [])
            cg.setStrokeColor(cgColor(LiveMathAnswerTokens.ring(ink)))
            cg.setLineWidth(2)
            cg.stroke(box.insetBy(dx: -4, dy: -4))
        }
    }

    /// Formula and graph: the grid every `step` points inside the plot and the handle at `handleAt`.
    public static func graphGrid(_ cg: CGContext, ink: Tokens.Color, plot: CGRect, step: CGFloat, handleAt: CGPoint) {
        cg.setLineDash(phase: 0, lengths: [])
        cg.setStrokeColor(cgColor(FormulaGraphTokens.grid(ink)))
        cg.setLineWidth(1)
        if step > 0 {
            var x = plot.minX
            while x <= plot.maxX { cg.move(to: CGPoint(x: x, y: plot.minY)); cg.addLine(to: CGPoint(x: x, y: plot.maxY)); x += step }
            var y = plot.minY
            while y <= plot.maxY { cg.move(to: CGPoint(x: plot.minX, y: y)); cg.addLine(to: CGPoint(x: plot.maxX, y: y)); y += step }
            cg.strokePath()
        }
        handle(cg, at: handleAt, fill: FormulaGraphTokens.handle(ink), edge: FormulaGraphTokens.handleRing(ink))
    }

    // MARK: Plumbing

    /// A token color as a CGColor in sRGB.
    static func cgColor(_ color: Color) -> CGColor {
        color.resolve(in: EnvironmentValues()).cgColor
    }

    static func textLine(_ words: String, size: CGFloat, color: Color) -> CTLine {
        let font = CTFontCreateUIFontForLanguage(.system, size, nil) ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): cgColor(color),
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: words, attributes: attributes))
    }

    /// Draws a line of text centred on a point, in a context whose y grows downward (UIKit's).
    static func draw(_ cg: CGContext, _ line: CTLine, centredAt at: CGPoint) {
        let b = CTLineGetBoundsWithOptions(line, [])
        cg.saveGState()
        cg.textMatrix = .identity
        cg.translateBy(x: at.x - b.width / 2 - b.minX, y: at.y + b.height / 2 + b.minY)
        cg.scaleBy(x: 1, y: -1)
        CTLineDraw(line, cg)
        cg.restoreGState()
    }
}

/// One thing on the canvas for VoiceOver: where it is (`frame`, in the canvas's points), what it says ("Lasso
/// selection, 3 strokes"), whether it is selected (nil: not selectable) and what a double tap does (nil: nothing).
public struct InkCanvasNode: Sendable {
    public let frame: CGRect
    public let says: String
    public let selected: Bool?
    public let onActivate: (@MainActor @Sendable () -> Void)?

    public init(frame: CGRect, says: String, selected: Bool? = nil, onActivate: (@MainActor @Sendable () -> Void)? = nil) {
        self.frame = frame
        self.says = says
        self.selected = selected
        self.onActivate = onActivate
    }
}

#if os(iOS)
/// The canvas's things for VoiceOver: the canvas draws them, so the canvas view sets these elements as its
/// `accessibilityElements`, one over each thing in reading order, which VoiceOver and Full Keyboard Access reach.
/// The same as Android's InkCanvasReaderLayer.
@MainActor
public enum InkCanvasReader {
    public static func elements(for nodes: [InkCanvasNode], in container: UIView) -> [UIAccessibilityElement] {
        nodes.map { node in
            let element = InkCanvasElement(accessibilityContainer: container)
            element.accessibilityLabel = node.says
            element.accessibilityFrameInContainerSpace = node.frame
            var traits: UIAccessibilityTraits = []
            if node.selected == true { traits.insert(.selected) }
            if node.onActivate != nil { traits.insert(.button) }
            element.accessibilityTraits = traits
            element.onActivate = node.onActivate
            return element
        }
    }
}

/// An element whose double tap runs the node's action.
final class InkCanvasElement: UIAccessibilityElement {
    var onActivate: (@MainActor @Sendable () -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onActivate else { return false }
        onActivate()
        return true
    }
}
#endif

/// The canvas helpers drawn in SwiftUI (the gallery, previews): a Canvas that hands its CGContext to `draw`.
public struct InkCanvasPreview: View {
    private let draw: (CGContext, Tokens.Color) -> Void

    @Environment(\.inkColors) private var colors

    public init(_ draw: @escaping (CGContext, Tokens.Color) -> Void) {
        self.draw = draw
    }

    public var body: some View {
        Canvas { context, _ in
            context.withCGContext { cg in draw(cg, colors) }
        }
    }
}
