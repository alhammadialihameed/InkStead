// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

extension NSAttributedString.Key {
    static let lumenLiveParagraph = NSAttributedString.Key("inkstead.lumen.liveParagraph")
}

/// Presentation only. TextKit still owns every UTF-16 position, including
/// the brackets, so native selection, copying and core edits use one string.
final class LumenLiveParagraph: NSObject {
    struct Box {
        let localOffset: Int
        let checked: Bool
        let rtl: Bool
        let side: CGFloat
        let color: UIColor
        let check: UIColor
    }

    let fill: UIColor?
    let box: Box?

    init(fill: UIColor?, box: Box?) {
        self.fill = fill
        self.box = box
    }

    static func apply(_ storage: NSTextStorage, spans: [MarkdownSpan], active: NSRange?,
                      theme: MarkdownTheme, hidden: [NSRange], scope: NSRange) {
        let text = storage.string as NSString
        let clearFont = UIFont.systemFont(ofSize: 0.1)
        func visible(_ range: NSRange) -> Bool {
            range.length > 0 && NSMaxRange(range) <= text.length &&
                NSIntersectionRange(range, scope).length > 0 &&
                !hidden.contains { NSIntersectionRange($0, range).length > 0 }
        }
        func conceal(_ range: NSRange) {
            storage.addAttributes([.foregroundColor: UIColor.clear, .font: clearFont], range: range)
            storage.removeAttribute(.underlineStyle, range: range)
            storage.removeAttribute(.backgroundColor, range: range)
        }

        // Core syntax spans include the heading's space and, for an aliased
        // link, the destination. Never guess from literal hashes in code or tags.
        var marker: MarkdownSpan?
        var bullet: MarkdownSpan?
        var boxes: [Int: Box] = [:]
        for span in spans {
            let range = span.range
            guard visible(range) else { continue }
            switch span.kind {
            case .heading, .wikilink, .embed:
                marker = span
            case .syntax:
                guard let owner = marker, span.start >= owner.start, span.end <= owner.end,
                      !MarkdownStyler.isOnCursorLine(range, active) else { continue }
                let syntax = text.substring(with: range)
                if owner.kind == .heading {
                    let trimmed = syntax.trimmingCharacters(in: .whitespaces)
                    if trimmed.first == "#", trimmed.allSatisfy({ $0 == "#" }) { conceal(range) }
                } else if syntax.hasPrefix("[[") || syntax.hasPrefix("![[") || syntax == "]]" {
                    conceal(range)
                }
            case .listMarker:
                bullet = span
            case .taskOpen, .taskDone:
                let line = MarkdownText.lineRange(in: text, at: span.start)
                let box = MarkdownStyler.taskBox(range, in: text)
                guard box.length == 3, ["[ ]", "[x]", "[X]"].contains(text.substring(with: box)),
                      NSMaxRange(box) <= NSMaxRange(line) else { continue }
                if let bullet, bullet.start >= line.location, bullet.end <= span.start {
                    conceal(NSRange(location: bullet.start, length: span.start - bullet.start))
                }
                let words = MarkdownStyler.doneTaskWords(range, in: text)
                let rtl = MarkdownStyler.startsRightToLeft(text.substring(with: words))
                let side = max(24, 24 * theme.scale)
                let checked = span.kind == .taskDone
                boxes[line.location] = Box(localOffset: span.start - line.location, checked: checked, rtl: rtl,
                                          side: side, color: checked ? theme.accent : theme.muted, check: theme.onAccent)
                // Keep the three independent caret stops within the visible box.
                let font = UIFont.monospacedSystemFont(ofSize: 12, weight: .regular)
                let advance = ("0" as NSString).size(withAttributes: [.font: font]).width
                storage.addAttributes([.font: font, .foregroundColor: UIColor.clear,
                                       .kern: side / 3 - advance], range: box)
                if NSMaxRange(box) < NSMaxRange(line), text.character(at: NSMaxRange(box)) == 32 {
                    let space = NSRange(location: NSMaxRange(box), length: 1)
                    storage.addAttributes([.font: clearFont, .kern: 12], range: space)
                }
                if let style = (storage.attribute(.paragraphStyle, at: line.location, effectiveRange: nil) as? NSParagraphStyle)?
                    .mutableCopy() as? NSMutableParagraphStyle {
                    style.minimumLineHeight = max(44, side + 10, style.minimumLineHeight)
                    style.maximumLineHeight = style.minimumLineHeight
                    style.headIndent = style.firstLineHeadIndent + side + 12
                    style.baseWritingDirection = rtl ? .rightToLeft : .leftToRight
                    storage.addAttribute(.paragraphStyle, value: style, range: text.lineRange(for: line))
                }
            default: break
            }
        }

        var starts = Set(boxes.keys)
        if let active, visible(active) { starts.insert(active.location) }
        for start in starts {
            let fill = active?.location == start ? theme.liveFill : nil
            let decoration = LumenLiveParagraph(fill: fill, box: boxes[start])
            storage.addAttribute(.lumenLiveParagraph, value: decoration, range: NSRange(location: start, length: 1))
        }
    }

    func boxRect(in fragment: NSTextLayoutFragment) -> CGRect? {
        guard let box, let line = fragment.textLineFragments.first(where: { NSLocationInRange(box.localOffset, $0.characterRange) })
        else { return nil }
        let bounds = line.typographicBounds
        let x = line.locationForCharacter(at: box.localOffset).x + bounds.minX
        return CGRect(x: box.rtl ? x - box.side : x, y: bounds.midY - box.side / 2, width: box.side, height: box.side)
    }

    func draw(in fragment: NSTextLayoutFragment) {
        if let fill {
            let bounds = CGRect(origin: .zero, size: fragment.layoutFragmentFrame.size)
            fill.setFill()
            UIBezierPath(roundedRect: bounds, cornerRadius: 10).fill()
        }
        guard let box, let rect = boxRect(in: fragment) else { return }
        let shape = UIBezierPath(roundedRect: rect.insetBy(dx: 0.9, dy: 0.9), cornerRadius: 8)
        box.color.setStroke()
        shape.lineWidth = 1.8
        shape.stroke()
        if box.checked {
            box.color.setFill()
            shape.fill()
            let tick = UIBezierPath()
            tick.move(to: CGPoint(x: rect.minX + rect.width * 0.24, y: rect.midY))
            tick.addLine(to: CGPoint(x: rect.minX + rect.width * 0.43, y: rect.minY + rect.height * 0.69))
            tick.addLine(to: CGPoint(x: rect.minX + rect.width * 0.76, y: rect.minY + rect.height * 0.32))
            tick.lineWidth = max(2, box.side * 0.09)
            tick.lineCapStyle = .round
            tick.lineJoinStyle = .round
            box.check.setStroke()
            tick.stroke()
        }
    }
}
