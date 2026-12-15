// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Live view of the rich blocks (MD-13 to MD-17, LRN-01). The source text
// always stays in the text view, one character for one character, so every
// edit still goes to the core as it is. In live view a block the cursor is
// not in is drawn differently:
//
// - Formulas, diagrams, code, columns, database views and handwriting blocks
//   collapse their source to one line of the height their drawing needs; a
//   view from BlockOverlays.swift sits on top of that line.
// - Callouts and other fenced divs keep their text and get a box drawn by
//   `RichLayoutFragment` (a custom NSTextLayoutFragment), with the `> [!type]`
//   markers hidden.
// - A checklist's checked items get a "Checked (n)" header and can fold.

extension NSAttributedString.Key {
    /// A `RichDecoration` for the paragraph, read by the layout delegate.
    static let inksteadDecoration = NSAttributedString.Key("inkstead.decoration")
}

/// What `RichLayoutFragment` draws behind a paragraph.
final class RichDecoration: NSObject {
    enum Kind: Equatable {
        case callout
        /// A fenced div that is not columns: a neutral box.
        case div
        /// The first checked item of a checklist, with the header above it.
        case checkedHeader
    }

    let kind: Kind
    let color: UIColor
    let icon: String?
    /// Drawn on the first line when the callout has no title of its own.
    let defaultTitle: String?
    let isFirst: Bool
    let isLast: Bool
    let depth: Int
    let rightToLeft: Bool
    let folded: Bool
    /// For `checkedHeader`.
    let headerText: String?
    let headerColor: UIColor

    init(kind: Kind, color: UIColor, icon: String? = nil, defaultTitle: String? = nil, isFirst: Bool, isLast: Bool,
         depth: Int = 0, rightToLeft: Bool, folded: Bool = false, headerText: String? = nil, headerColor: UIColor = .secondaryLabel) {
        self.kind = kind
        self.color = color
        self.icon = icon
        self.defaultTitle = defaultTitle
        self.isFirst = isFirst
        self.isLast = isLast
        self.depth = depth
        self.rightToLeft = rightToLeft
        self.folded = folded
        self.headerText = headerText
        self.headerColor = headerColor
    }

    /// Indent of the box from the text edge, per nesting level.
    static let levelIndent: CGFloat = 14
    /// Space between the box edge and the text.
    static let textInset: CGFloat = 18
    static let iconWidth: CGFloat = 26
    static let checkedHeaderHeight: CGFloat = 36
}

/// Draws callout and div boxes and the checklist header behind the text.
final class RichLayoutFragment: NSTextLayoutFragment {
    var decoration: RichDecoration?
    var live: LumenLiveParagraph?

    private var box: CGRect {
        let frame = layoutFragmentFrame
        guard let decoration else { return .zero }
        let indent = CGFloat(decoration.depth) * RichDecoration.levelIndent
        var rect = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        if decoration.kind == .checkedHeader { return rect }
        if decoration.rightToLeft {
            rect.size.width -= indent
        } else {
            rect.origin.x += indent
            rect.size.width -= indent
        }
        if decoration.isFirst { rect.origin.y += 2; rect.size.height -= 2 }
        if decoration.isLast { rect.size.height -= 2 }
        return rect
    }

    override var renderingSurfaceBounds: CGRect {
        super.renderingSurfaceBounds.union(CGRect(origin: .zero, size: layoutFragmentFrame.size))
    }

    override func draw(at point: CGPoint, in context: CGContext) {
        if let live {
            context.saveGState()
            context.translateBy(x: point.x, y: point.y)
            UIGraphicsPushContext(context)
            live.draw(in: self)
            UIGraphicsPopContext()
            context.restoreGState()
        }
        if let decoration {
            context.saveGState()
            context.translateBy(x: point.x, y: point.y)
            UIGraphicsPushContext(context)
            switch decoration.kind {
            case .callout, .div:
                drawBox(decoration)
            case .checkedHeader:
                drawCheckedHeader(decoration)
            }
            UIGraphicsPopContext()
            context.restoreGState()
        }
        super.draw(at: point, in: context)
    }

    private func drawBox(_ decoration: RichDecoration) {
        let rect = box
        let radius: CGFloat = 8
        var corners: UIRectCorner = []
        if decoration.isFirst { corners.formUnion([.topLeft, .topRight]) }
        if decoration.isLast { corners.formUnion([.bottomLeft, .bottomRight]) }
        let fill = UIBezierPath(roundedRect: rect, byRoundingCorners: corners, cornerRadii: CGSize(width: radius, height: radius))
        decoration.color.withAlphaComponent(decoration.kind == .div ? 0.06 : 0.1).setFill()
        fill.fill()
        // The border sits on the side the paragraph starts (MD-16: on the right in Arabic).
        let edge = decoration.rightToLeft ? CGRect(x: rect.maxX - 3, y: rect.minY, width: 3, height: rect.height)
            : CGRect(x: rect.minX, y: rect.minY, width: 3, height: rect.height)
        decoration.color.withAlphaComponent(decoration.kind == .div ? 0.35 : 0.85).setFill()
        UIBezierPath(rect: edge).fill()

        guard decoration.isFirst, decoration.kind == .callout else { return }
        let lineHeight = textLineFragments.first?.typographicBounds.height ?? 24
        let iconSize: CGFloat = 16
        let iconX = decoration.rightToLeft ? rect.maxX - RichDecoration.textInset - iconSize + 4 : rect.minX + RichDecoration.textInset - 4
        let iconRect = CGRect(x: iconX, y: rect.minY + (lineHeight - iconSize) / 2, width: iconSize, height: iconSize)
        if let name = decoration.icon,
           let image = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)) {
            image.withTintColor(decoration.color, renderingMode: .alwaysOriginal).draw(in: iconRect)
        }
        if let title = decoration.defaultTitle {
            let font = ReadingFont.uiFont(size: Tokens.TypeSize.mdBody, weight: .semibold)
            let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: decoration.color]
            let size = (title as NSString).size(withAttributes: attributes)
            let x = decoration.rightToLeft ? iconRect.minX - 8 - size.width : iconRect.maxX + 8
            (title as NSString).draw(at: CGPoint(x: x, y: rect.minY + (lineHeight - size.height) / 2), withAttributes: attributes)
        }
        if decoration.folded {
            let chevron = UIImage(systemName: decoration.rightToLeft ? "chevron.left" : "chevron.right")?
                .withTintColor(decoration.color, renderingMode: .alwaysOriginal)
            let x = decoration.rightToLeft ? rect.minX + 12 : rect.maxX - 24
            chevron?.draw(in: CGRect(x: x, y: rect.minY + (lineHeight - 12) / 2, width: 8, height: 12))
        }
    }

    private func drawCheckedHeader(_ decoration: RichDecoration) {
        guard let text = decoration.headerText else { return }
        let font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: decoration.headerColor]
        let size = (text as NSString).size(withAttributes: attributes)
        let width = layoutFragmentFrame.width
        let x = decoration.rightToLeft ? width - size.width - 28 : 28
        (text as NSString).draw(at: CGPoint(x: x, y: (RichDecoration.checkedHeaderHeight - size.height) / 2), withAttributes: attributes)
        let chevron = UIImage(systemName: decoration.folded ? (decoration.rightToLeft ? "chevron.left" : "chevron.right") : "chevron.down")?
            .withTintColor(decoration.headerColor, renderingMode: .alwaysOriginal)
        let chevronX = decoration.rightToLeft ? width - 18 : 6
        chevron?.draw(in: CGRect(x: chevronX, y: (RichDecoration.checkedHeaderHeight - 12) / 2, width: 12, height: 12))
        decoration.headerColor.withAlphaComponent(0.25).setFill()
        UIBezierPath(rect: CGRect(x: 0, y: 4, width: width, height: 1)).fill()
    }
}

/// Picks `RichLayoutFragment` for decorated paragraphs.
final class RichLayoutDelegate: NSObject, NSTextLayoutManagerDelegate {
    func textLayoutManager(
        _ textLayoutManager: NSTextLayoutManager, textLayoutFragmentFor location: NSTextLocation, in textElement: NSTextElement
    ) -> NSTextLayoutFragment {
        guard let paragraph = textElement as? NSTextParagraph, paragraph.attributedString.length > 0 else {
            return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
        }
        let decoration = paragraph.attributedString.attribute(.inksteadDecoration, at: 0, effectiveRange: nil) as? RichDecoration
        let live = paragraph.attributedString.attribute(.lumenLiveParagraph, at: 0, effectiveRange: nil) as? LumenLiveParagraph
        guard decoration != nil || live != nil else {
            return NSTextLayoutFragment(textElement: textElement, range: textElement.elementRange)
        }
        let fragment = RichLayoutFragment(textElement: textElement, range: textElement.elementRange)
        fragment.decoration = decoration
        fragment.live = live
        return fragment
    }
}

// MARK: - Callout types

/// Resolves `[!type|metadata]` to a callout style (MD-16).
struct CalloutCatalog {
    private var byName: [String: CalloutStyle] = [:]

    init(_ styles: [CalloutStyle]) {
        for style in styles {
            byName[style.name.lowercased()] = style
            for alias in style.aliases { byName[alias.lowercased()] = style }
        }
    }

    static let builtIn = CalloutCatalog(StubKnowledge.builtInCallouts)

    /// The style, the color (metadata naming a known color wins), and the
    /// title to show when the callout has none.
    func resolve(_ info: String) -> (style: CalloutStyle, color: UIColor, defaultTitle: String) {
        let parts = info.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        let name = (parts.first ?? "note").lowercased()
        let fallback = byName["note"] ?? CalloutStyle(name: "note", aliases: [], icon: "pencil", color: "#086DDD")
        let style = byName[name] ?? fallback
        var color = UIColor(inkHex: style.color) ?? .systemBlue
        if parts.count > 1, let named = Self.namedColors[parts[1].lowercased()] { color = named }
        // An unknown type shows as `note` with the type name as title (MD-16 step 7).
        let typeName = parts.first ?? name
        let title = typeName.prefix(1).uppercased() + typeName.dropFirst().lowercased()
        return (style, color, title)
    }

    static let namedColors: [String: UIColor] = [
        "red": UIColor(Tokens.Ink.inkRed), "orange": UIColor(Tokens.Ink.inkOrange), "yellow": UIColor(hexValue: 0xC9A100),
        "green": UIColor(Tokens.Ink.inkGreen), "blue": UIColor(Tokens.Ink.inkBlue), "purple": UIColor(Tokens.Ink.inkPurple),
        "pink": UIColor(Tokens.Ink.inkPink), "gray": UIColor(Tokens.Ink.inkGray), "grey": UIColor(Tokens.Ink.inkGray),
        "cyan": UIColor(Tokens.Ink.inkLightBlue), "brown": UIColor(Tokens.Ink.inkBrown),
    ]
}

extension UIColor {
    /// `#RRGGBB` or `#RRGGBBAA`.
    convenience init?(inkHex: String) {
        var hex = inkHex.trimmingCharacters(in: .whitespaces)
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 6 || hex.count == 8, let value = UInt64(hex, radix: 16) else { return nil }
        let hasAlpha = hex.count == 8
        let r = CGFloat((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = CGFloat((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = CGFloat((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? CGFloat(value & 0xFF) / 255 : 1
        self.init(red: r, green: g, blue: b, alpha: a)
    }

    convenience init(hexValue: UInt32) {
        self.init(red: CGFloat((hexValue >> 16) & 0xFF) / 255, green: CGFloat((hexValue >> 8) & 0xFF) / 255,
                  blue: CGFloat(hexValue & 0xFF) / 255, alpha: 1)
    }
}

// MARK: - Styling

/// What the block pass of the styler needs.
struct RichBlockInput {
    var blocks: [MarkdownBlock]
    /// Stable keys for the overlay views, one per block.
    var keys: [String]
    /// The block holding the cursor; it shows its source.
    var activeIndex: Int?
    /// The height each overlay view wants, by key.
    var reserved: [String: CGFloat]
    /// Callouts folded or unfolded in this editor, by block start (MD-16 step 3).
    var foldOverrides: [Int: Bool]
    var catalog: CalloutCatalog
    var dark: Bool
    var settings: RichBlockSettings
    /// A checklist note's checked group (LRN-01).
    var checked: CheckedGroup?
    /// Blocks switched to their source with "Edit source", by key.
    var sourceOnly: Set<String> = []
}

/// Settings read once per restyle, so the styler can run off the main actor's settings object.
struct RichBlockSettings: Equatable {
    var renderMath = true
    var renderDiagrams = true
    var strikeChecked = true
    var renderTables = false

    @MainActor static var current: RichBlockSettings {
        let s = KnowledgeSettings.shared
        return RichBlockSettings(renderMath: s.renderMath, renderDiagrams: s.renderDiagrams, strikeChecked: s.strikeChecked)
    }
}

/// The checked items at the bottom of a checklist.
struct CheckedGroup: Equatable {
    /// From the start of the first checked item to the end of the text.
    var range: NSRange
    var count: Int
    var collapsed: Bool
}

enum RichBlockStyler {
    /// Blocks that collapse under an overlay view in live view.
    static func usesOverlay(_ block: MarkdownBlock, settings: RichBlockSettings) -> Bool {
        switch block.kind {
        case .math: settings.renderMath
        case .mermaid: settings.renderDiagrams
        case .code, .dataview, .columns, .base, .inkBlock: true
        case .table: settings.renderTables && (block.table?.safeToDraw ?? false)
        case .callout, .div: false
        }
    }

    /// "code#2" for the third code block: stays the same while the text around changes.
    static func keys(_ blocks: [MarkdownBlock]) -> [String] {
        var counts: [MarkdownBlockKind: Int] = [:]
        return blocks.map { block in
            let n = counts[block.kind, default: 0]
            counts[block.kind] = n + 1
            return "\(block.kind.rawValue)#\(n)"
        }
    }

    /// The block holding `location`, preferring the innermost.
    static func activeIndex(_ blocks: [MarkdownBlock], selection: NSRange) -> Int? {
        var found: Int?
        for (index, block) in blocks.enumerated()
        where selection.location >= block.start && selection.location <= block.end && NSMaxRange(selection) <= block.end + 1 {
            if let current = found, blocks[current].end - blocks[current].start < block.end - block.start { continue }
            found = index
        }
        return found
    }

    private static let hiddenFont = UIFont.systemFont(ofSize: 0.1)
    private static let collapsedStyle: NSParagraphStyle = {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 0.1
        style.maximumLineHeight = 0.1
        style.paragraphSpacing = 0
        style.paragraphSpacingBefore = 0
        return style
    }()

    private static func reservedStyle(_ height: CGFloat) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.paragraphSpacing = 6
        style.paragraphSpacingBefore = 6
        return style
    }

    private static func hide(_ storage: NSTextStorage, _ range: NSRange) {
        guard range.length > 0 else { return }
        storage.addAttributes([.font: hiddenFont, .foregroundColor: UIColor.clear], range: range)
        storage.removeAttribute(.backgroundColor, range: range)
        storage.removeAttribute(.underlineStyle, range: range)
        storage.removeAttribute(.strikethroughStyle, range: range)
    }

    /// The full lines (with their breaks) from `start` to `end`.
    static func lines(in text: NSString, from start: Int, to end: Int) -> [NSRange] {
        var result: [NSRange] = []
        var location = max(0, start)
        let limit = min(end, text.length)
        while location <= limit, location < text.length {
            var lineStart = 0, lineEnd = 0, contentsEnd = 0
            text.getLineStart(&lineStart, end: &lineEnd, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            result.append(NSRange(location: lineStart, length: lineEnd - lineStart))
            if lineEnd <= location { break }
            location = lineEnd
        }
        if result.isEmpty, start == text.length { result.append(NSRange(location: start, length: 0)) }
        return result
    }

    /// Applies the block decorations inside the styler's editing session.
    /// Returns the ranges whose markers must stay hidden on cursor moves.
    @discardableResult
    static func apply(_ storage: NSTextStorage, input: RichBlockInput, mode: MarkdownMode, theme: MarkdownTheme,
                      scope: NSRange? = nil) -> [NSRange] {
        let text = storage.string as NSString
        let whole = NSRange(location: 0, length: text.length)
        var hidden: [NSRange] = []

        func affected(_ range: NSRange) -> Bool {
            guard let scope else { return true }
            return NSIntersectionRange(scope, range).length > 0
        }

        // Highlighted code in every mode where its source shows.
        for (index, block) in input.blocks.enumerated() where block.kind == .code || block.kind == .dataview {
            guard affected(block.range) else { continue }
            let showsSource = mode != .live || index == input.activeIndex || !usesOverlay(block, settings: input.settings)
                || input.sourceOnly.contains(input.keys[index])
            guard showsSource else { continue }
            let content = NSIntersectionRange(block.contentRange, whole)
            guard content.length > 0 else { continue }
            for span in CodeHighlightCache.spans(lang: block.info, code: text.substring(with: content), dark: input.dark) {
                let range = NSIntersectionRange(NSRange(location: content.location + span.start, length: span.end - span.start), content)
                guard range.length > 0 else { continue }
                if let color = UIColor(inkHex: span.color) { storage.addAttribute(.foregroundColor, value: color, range: range) }
                if span.bold || span.italic {
                    var traits: UIFontDescriptor.SymbolicTraits = []
                    if span.bold { traits.insert(.traitBold) }
                    if span.italic { traits.insert(.traitItalic) }
                    let base = theme.mono(Tokens.TypeSize.code)
                    if let descriptor = base.fontDescriptor.withSymbolicTraits(traits) {
                        storage.addAttribute(.font, value: UIFont(descriptor: descriptor, size: base.pointSize), range: range)
                    }
                }
            }
        }

        guard mode == .live else { return hidden }

        for (index, block) in input.blocks.enumerated() where affected(block.range) {
            let range = NSIntersectionRange(block.range, whole)
            guard range.length > 0 || block.start == text.length else { continue }
            let active = index == input.activeIndex
            switch block.kind {
            case .callout:
                styleCallout(storage, block: block, active: active, input: input, theme: theme, hidden: &hidden)
            case .div:
                styleDiv(storage, block: block, active: active, theme: theme, hidden: &hidden)
            default:
                guard !active, usesOverlay(block, settings: input.settings),
                      !input.sourceOnly.contains(input.keys[index]) else { continue }
                let lineRanges = lines(in: text, from: block.start, to: max(block.start, block.end - 1))
                guard let first = lineRanges.first else { continue }
                let height = input.reserved[input.keys[index]] ?? placeholderHeight(block)
                hide(storage, NSUnionRange(first, lineRanges.last ?? first))
                storage.addAttribute(.paragraphStyle, value: reservedStyle(height), range: first)
                for line in lineRanges.dropFirst() {
                    storage.addAttribute(.paragraphStyle, value: collapsedStyle, range: line)
                }
                hidden.append(NSUnionRange(first, lineRanges.last ?? first))
            }
        }

        if let checked = input.checked, affected(checked.range) {
            styleChecked(storage, group: checked, theme: theme, hidden: &hidden)
        }
        if input.settings.strikeChecked {
            strikeDoneTasks(storage, theme: theme, range: scope ?? whole)
        }
        return hidden
    }

    static func placeholderHeight(_ block: MarkdownBlock) -> CGFloat {
        switch block.kind {
        case .math: 56
        case .mermaid: 200
        case .base: 280
        case .inkBlock: 200
        case .columns: 120
        case .table: CGFloat(max(2, block.table?.rows.count ?? 2)) * 44
        default: 80
        }
    }

    private static let calloutHeader = try? NSRegularExpression(pattern: #"^((?:[ \t]*>[ \t]?)+)\[![^\]]+\][+-]?[ \t]*"#)
    private static let quotePrefix = try? NSRegularExpression(pattern: #"^(?:[ \t]*>[ \t]?)+"#)

    private static func styleCallout(_ storage: NSTextStorage, block: MarkdownBlock, active: Bool, input: RichBlockInput,
                                     theme: MarkdownTheme, hidden: inout [NSRange]) {
        let text = storage.string as NSString
        let resolved = input.catalog.resolve(block.info)
        let color = block.color.flatMap { UIColor(inkHex: $0) } ?? resolved.color
        let lineRanges = lines(in: text, from: block.start, to: max(block.start, block.end - 1))
        guard let first = lineRanges.first else { return }
        let rtl = MarkdownStyler.startsRightToLeft(block.title.isEmpty ? text.substring(with: block.contentRange) : block.title)
        let foldable = block.fold != 0
        let folded = foldable && !active && (input.foldOverrides[block.start].map { !$0 } ?? (block.fold < 0))
        let indent = RichDecoration.textInset + CGFloat(block.nesting) * RichDecoration.levelIndent

        for (i, line) in lineRanges.enumerated() {
            let isFirst = i == 0
            let isLast = folded ? isFirst : i == lineRanges.count - 1
            if folded, !isFirst {
                hide(storage, line)
                storage.addAttribute(.paragraphStyle, value: collapsedStyle, range: line)
                hidden.append(line)
                continue
            }
            let decoration = RichDecoration(
                kind: .callout, color: color, icon: resolved.style.icon,
                defaultTitle: isFirst && block.title.isEmpty && !active ? resolved.defaultTitle : nil,
                isFirst: isFirst, isLast: isLast, depth: block.nesting, rightToLeft: rtl, folded: folded
            )
            storage.addAttribute(.inksteadDecoration, value: decoration, range: line)
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = theme.lineHeight(.live, arabic: rtl)
            style.maximumLineHeight = style.minimumLineHeight
            style.firstLineHeadIndent = indent + (isFirst && !active ? RichDecoration.iconWidth : 0)
            style.headIndent = indent
            style.tailIndent = -12
            style.baseWritingDirection = rtl ? .rightToLeft : .natural
            style.paragraphSpacingBefore = isFirst ? 8 : 0
            style.paragraphSpacing = isLast ? 8 : 0
            storage.addAttribute(.paragraphStyle, value: style, range: line)

            guard !active else { continue }
            let content = text.substring(with: line)
            let local = NSRange(location: 0, length: (content as NSString).length)
            if isFirst, let m = calloutHeader?.firstMatch(in: content, range: local) {
                let marker = NSRange(location: line.location, length: m.range.length)
                hide(storage, marker)
                hidden.append(marker)
                let title = NSRange(location: NSMaxRange(marker), length: max(0, NSMaxRange(line) - NSMaxRange(marker)))
                storage.addAttributes([
                    .font: theme.serif(Tokens.TypeSize.mdBody, weight: .semibold), .foregroundColor: color,
                ], range: title)
            } else if let m = quotePrefix?.firstMatch(in: content, range: local) {
                let marker = NSRange(location: line.location, length: m.range.length)
                hide(storage, marker)
                hidden.append(marker)
                // The quote style's muted color does not belong inside a callout.
                let rest = NSRange(location: NSMaxRange(marker), length: max(0, NSMaxRange(line) - NSMaxRange(marker)))
                storage.addAttribute(.foregroundColor, value: theme.text, range: rest)
            }
        }
    }

    private static func styleDiv(_ storage: NSTextStorage, block: MarkdownBlock, active: Bool, theme: MarkdownTheme, hidden: inout [NSRange]) {
        let text = storage.string as NSString
        let lineRanges = lines(in: text, from: block.start, to: max(block.start, block.end - 1))
        guard lineRanges.count >= 1 else { return }
        let rtl = MarkdownStyler.startsRightToLeft(text.substring(with: block.contentRange))
        for (i, line) in lineRanges.enumerated() {
            let fence = i == 0 || (i == lineRanges.count - 1 && text.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(":::"))
            let decoration = RichDecoration(kind: .div, color: theme.muted, isFirst: i == 0, isLast: i == lineRanges.count - 1, rightToLeft: rtl)
            storage.addAttribute(.inksteadDecoration, value: decoration, range: line)
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = fence && !active ? 10 : theme.lineHeight(.live, arabic: rtl)
            style.maximumLineHeight = style.minimumLineHeight
            style.firstLineHeadIndent = RichDecoration.textInset
            style.headIndent = RichDecoration.textInset
            style.tailIndent = -12
            storage.addAttribute(.paragraphStyle, value: style, range: line)
            if fence, !active {
                hide(storage, line)
                hidden.append(line)
            }
        }
    }

    private static func styleChecked(_ storage: NSTextStorage, group: CheckedGroup, theme: MarkdownTheme, hidden: inout [NSRange]) {
        let text = storage.string as NSString
        let range = NSIntersectionRange(group.range, NSRange(location: 0, length: text.length))
        let lineRanges = lines(in: text, from: range.location, to: max(range.location, NSMaxRange(range) - 1))
        guard let first = lineRanges.first else { return }
        let rtl = MarkdownStyler.startsRightToLeft(text.substring(with: range))
        let header = RichDecoration(
            kind: .checkedHeader, color: theme.muted, isFirst: true, isLast: false, rightToLeft: rtl, folded: group.collapsed,
            headerText: String(format: KL.tr("Checked (%lld)"), group.count), headerColor: theme.muted
        )
        storage.addAttribute(.inksteadDecoration, value: header, range: first)
        if group.collapsed {
            for line in lineRanges {
                hide(storage, line)
                hidden.append(line)
            }
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = 0.1
            style.maximumLineHeight = 0.1
            style.paragraphSpacingBefore = RichDecoration.checkedHeaderHeight
            storage.addAttribute(.paragraphStyle, value: style, range: first)
            for line in lineRanges.dropFirst() { storage.addAttribute(.paragraphStyle, value: collapsedStyle, range: line) }
        } else if let style = (storage.attribute(.paragraphStyle, at: first.location, effectiveRange: nil) as? NSParagraphStyle)?
            .mutableCopy() as? NSMutableParagraphStyle {
            style.paragraphSpacingBefore = RichDecoration.checkedHeaderHeight
            storage.addAttribute(.paragraphStyle, value: style, range: first)
        }
    }

    private static let doneTask = try? NSRegularExpression(pattern: #"^[ \t]*[-*+] \[[xX]\] (.+)$"#, options: [.anchorsMatchLines])

    private static func strikeDoneTasks(_ storage: NSTextStorage, theme: MarkdownTheme, range: NSRange) {
        let text = storage.string
        guard let regex = doneTask else { return }
        for m in regex.matches(in: text, range: range) {
            let range = m.range(at: 1)
            storage.addAttributes([
                .strikethroughStyle: NSUnderlineStyle.single.rawValue, .strikethroughColor: theme.muted, .foregroundColor: theme.muted,
            ], range: range)
        }
    }
}

/// Highlighting from the core, kept while the code doesn't change.
enum CodeHighlightCache {
    private static let lock = NSLock()
    private static var entries: [Int: [CodeStyleSpan]] = [:]
    private static var order: [Int] = []

    static func spans(lang: String, code: String, dark: Bool) -> [CodeStyleSpan] {
        guard !lang.isEmpty else { return [] }
        var hasher = Hasher()
        hasher.combine(lang)
        hasher.combine(code)
        hasher.combine(dark)
        let key = hasher.finalize()
        lock.lock()
        if let cached = entries[key] { lock.unlock(); return cached }
        lock.unlock()
        let lineCount = code.reduce(into: 1) { count, c in if c == "\n" { count += 1 } }
        // Very long blocks: only the first part is highlighted (MD-15 edge case).
        let spans = KnowledgeCore.highlightCode(lang: lang, code: code, dark: dark, firstLine: 0, lastLine: min(lineCount, 2_000))
        lock.lock()
        entries[key] = spans
        order.append(key)
        if order.count > 64 { entries[order.removeFirst()] = nil }
        lock.unlock()
        return spans
    }
}
