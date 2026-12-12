// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The three views of MD-01.
enum MarkdownMode: String, CaseIterable, Identifiable {
    case live, source, reading

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .live: "Live"
        case .source: "Source"
        case .reading: "Reading"
        }
    }

    var next: MarkdownMode {
        switch self {
        case .live: .source
        case .source: .reading
        case .reading: .live
        }
    }
}

/// Fonts and colors for the editor, from the design tokens.
struct MarkdownTheme {
    var text: UIColor
    var muted: UIColor
    var faded: UIColor
    var onAccent: UIColor
    var liveFill: UIColor
    var accent: UIColor
    var accentContainer: UIColor
    var surface: UIColor
    var sunken: UIColor
    var outline: UIColor
    var outlineStrong: UIColor
    var highlight: UIColor
    var danger: UIColor
    /// Font size multiplier from Dynamic Type.
    var scale: CGFloat
    /// Dark appearance, for rendered formulas, diagrams and code colors.
    var isDark: Bool
    /// The note's own font (UI-27, its `font` property): a built-in name or a kept catalog font's id; nil keeps
    /// the reading font.
    var bodyFamily: String?
    var lumen = false

    private func usesLiveType(_ mode: MarkdownMode) -> Bool {
        lumen && mode == .live && (bodyFamily?.isEmpty ?? true)
    }

    init(colors: Tokens.Color, scale: CGFloat = 1, dark: Bool = false) {
        isDark = dark
        text = UIColor(colors.onSurface)
        muted = UIColor(colors.onSurfaceMuted)
        faded = UIColor(colors.onSurfaceMuted).withAlphaComponent(0.22)
        onAccent = UIColor(colors.onAccent)
        liveFill = UIColor(colors.onSurfaceMuted).withAlphaComponent(dark ? 0.24 : 0.15)
        accent = UIColor(colors.accent)
        accentContainer = UIColor(colors.accentContainer)
        surface = UIColor(colors.surface)
        sunken = UIColor(colors.surfaceSunken)
        outline = UIColor(colors.outline)
        outlineStrong = UIColor(colors.outlineStrong)
        highlight = UIColor(Tokens.Ink.hlYellow).withAlphaComponent(0.45)
        danger = UIColor(colors.danger)
        self.scale = scale
    }

    func bodyFont(_ mode: MarkdownMode) -> UIFont {
        // The system cascade shapes Arabic and mixed-script runs with the matching face.
        if usesLiveType(mode) { return UIFont.systemFont(ofSize: 17 * scale) }
        return mode == .source ? mono(Tokens.TypeSize.code) : serif(Tokens.TypeSize.mdBody, weight: .regular)
    }

    func serif(_ size: CGFloat, weight: UIFont.Weight) -> UIFont {
        if let bodyFamily, !bodyFamily.isEmpty {
            return TextBoxLayout.font(name: bodyFamily, size: size * scale, weight: weight)
        }
        return ReadingFont.uiFont(size: size * scale, weight: weight)
    }

    func mono(_ size: CGFloat, weight: UIFont.Weight = .regular) -> UIFont {
        UIFont.monospacedSystemFont(ofSize: size * scale, weight: weight)
    }

    func headingFont(level: Int, mode: MarkdownMode) -> UIFont {
        if mode == .source { return mono(Tokens.TypeSize.code + CGFloat(max(0, 4 - level)), weight: .bold) }
        if usesLiveType(mode) {
            let size: CGFloat = switch level {
            case 1: 34
            case 2: 22.1
            case 3: 20
            default: 17
            }
            return UIFont.systemFont(ofSize: size * scale, weight: .bold)
        }
        let size: CGFloat
        switch level {
        case 1: size = Tokens.TypeSize.mdH1
        case 2: size = Tokens.TypeSize.mdH2
        case 3: size = Tokens.TypeSize.mdH3
        default: size = Tokens.TypeSize.mdBody
        }
        return serif(size, weight: .semibold)
    }

    func lineHeight(_ mode: MarkdownMode, arabic: Bool) -> CGFloat {
        if mode == .source { return Tokens.LineHeight.code * scale }
        return (arabic ? Tokens.LineHeight.arBody : Tokens.LineHeight.mdBody) * scale
    }

    func headingLineHeight(level: Int, mode: MarkdownMode) -> CGFloat {
        if usesLiveType(mode) {
            let font = headingFont(level: level, mode: mode)
            return ceil(max(font.lineHeight, font.pointSize * 1.15))
        }
        return switch level {
        case 1: Tokens.LineHeight.mdH1 * scale
        case 2: Tokens.LineHeight.mdH2 * scale
        case 3: Tokens.LineHeight.mdH3 * scale
        default: Tokens.LineHeight.mdBody * scale
        }
    }
}

/// What the styler needs to draw inline formulas as pictures in live view (MD-13).
struct InlineMathInput {
    /// The `markdown.renderMath` setting.
    var enabled: Bool
    /// The size of each rendered formula, by its TeX; missing ones get an estimate.
    var sizes: [String: CGSize] = [:]
    /// Formulas KaTeX could not render; their source stays visible.
    var failed: Set<String> = []
}

/// An inline formula hidden in the text, with its picture drawn on top.
struct InlineMathPlacement: Equatable {
    /// The whole `$...$` span.
    var range: NSRange
    var formula: String
}

/// Applies the core's spans to the text view's storage. Source mode shows
/// every marker; live mode fades the markers (`syntax` spans) on every line
/// except the one with the cursor, like Obsidian's live preview.
enum MarkdownStyler {
    /// The words of a checked task: its span less the `[x]` box and the space after it, to the end of the line.
    /// The box of a task span, `[ ]` or `[x]`: its first three characters when they are one.
    static func taskBox(_ span: NSRange, in text: NSString) -> NSRange {
        let box = NSRange(location: span.location, length: min(3, span.length))
        guard box.length == 3, NSMaxRange(box) <= text.length, text.substring(with: box).hasPrefix("[") else {
            return span
        }
        return box
    }

    static func doneTaskWords(_ span: NSRange, in text: NSString) -> NSRange {
        let start = min(span.location + 4, NSMaxRange(span))
        var end = NSMaxRange(span)
        while end > start, let scalar = Unicode.Scalar(text.character(at: end - 1)), CharacterSet.newlines.contains(scalar) { end -= 1 }
        return NSRange(location: start, length: max(0, end - start))
    }

    /// Styles the whole text. With `blocks`, the rich blocks of M6 get their
    /// decorations too; the returned ranges are hidden under overlay views or
    /// a folded callout and stay hidden on cursor moves.
    @discardableResult
    static func style(_ storage: NSTextStorage, spans: [MarkdownSpan], mode: MarkdownMode, cursorLine: NSRange?,
                      theme: MarkdownTheme, blocks: RichBlockInput? = nil) -> [NSRange] {
        style(storage, spans: spans, mode: mode, cursorLine: cursorLine, theme: theme, blocks: blocks, inlineMath: nil).hidden
    }

    /// Styles the whole text; with `inlineMath`, inline formulas off the
    /// cursor line are hidden behind room for their picture (MD-13) and
    /// returned as placements for `InlineMathHost`.
    static func style(_ storage: NSTextStorage, spans: [MarkdownSpan], mode: MarkdownMode, cursorLine: NSRange?,
                      theme: MarkdownTheme, blocks: RichBlockInput?,
                      inlineMath: InlineMathInput?, scope: NSRange? = nil) -> (hidden: [NSRange], inlineMath: [InlineMathPlacement]) {
        let text = storage.string as NSString
        let whole = scope ?? NSRange(location: 0, length: text.length)
        guard whole.length > 0, NSMaxRange(whole) <= text.length else { return ([], []) }

        storage.beginEditing()
        defer { storage.endEditing() }

        storage.setAttributes([
            .font: theme.bodyFont(mode),
            .foregroundColor: theme.text,
        ], range: whole)

        // Paragraph styles per line: natural direction from the first strong
        // character (MD-01), and a taller line for Arabic (UI-08).
        var location = whole.location
        while location < NSMaxRange(whole) {
            var start = 0, end = 0, contentsEnd = 0
            text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            let line = NSRange(location: start, length: end - start)
            let arabic = startsRightToLeft(text.substring(with: NSRange(location: start, length: contentsEnd - start)))
            storage.addAttribute(.paragraphStyle, value: paragraph(height: theme.lineHeight(mode, arabic: arabic)), range: line)
            if end <= location { break }
            location = end
        }

        let local = scope == nil ? spans : spans.filter { $0.start < NSMaxRange(whole) && $0.end > whole.location }
        for span in local {
            let range = clamp(span.range, to: whole)
            guard range.length > 0 else { continue }
            apply(span, range: range, storage: storage, mode: mode, theme: theme)
        }
        var hidden: [NSRange] = []
        if let blocks {
            hidden = RichBlockStyler.apply(storage, input: blocks, mode: mode, theme: theme, scope: scope)
        }
        var placements: [InlineMathPlacement] = []
        if mode == .live, let inlineMath, inlineMath.enabled {
            for span in local where span.kind == .math {
                let range = clamp(span.range, to: whole)
                guard range.length > 2, !isOnCursorLine(range, cursorLine),
                      !hidden.contains(where: { NSIntersectionRange($0, range).length > 0 }),
                      let formula = inlineFormula(text.substring(with: range)),
                      !inlineMath.failed.contains(formula) else { continue }
                let width = inlineMath.sizes[formula]?.width
                    ?? ceil((formula as NSString).size(withAttributes: [.font: theme.bodyFont(.live)]).width)
                // The source stays in the text, one to one: it is hidden and
                // its first character makes room for the picture.
                storage.addAttributes([.font: inlineHiddenFont, .foregroundColor: UIColor.clear], range: range)
                storage.removeAttribute(.backgroundColor, range: range)
                storage.removeAttribute(.underlineStyle, range: range)
                storage.addAttribute(.kern, value: width, range: NSRange(location: range.location, length: 1))
                hidden.append(range)
                placements.append(InlineMathPlacement(range: range, formula: formula))
            }
        }
        fadeSyntax(storage, spans: local, mode: mode, cursorLine: cursorLine, theme: theme, inEditing: true, hidden: hidden)
        if theme.lumen, mode == .live {
            LumenLiveParagraph.apply(storage, spans: local, active: cursorLine, theme: theme, hidden: hidden, scope: whole)
        }
        return (hidden, placements)
    }

    private static let inlineHiddenFont = UIFont.systemFont(ofSize: 0.1)

    /// The TeX of an inline `$...$` span; nil for `$$...$$` or an empty formula.
    static func inlineFormula(_ source: String) -> String? {
        guard source.count >= 3, source.hasPrefix("$"), source.hasSuffix("$"), !source.hasPrefix("$$") else { return nil }
        let inner = source.dropFirst().dropLast().trimmingCharacters(in: .whitespaces)
        return inner.isEmpty ? nil : inner
    }

    /// True when `range` touches the cursor's line, where live view shows the source.
    static func isOnCursorLine(_ range: NSRange, _ cursorLine: NSRange?) -> Bool {
        guard let line = cursorLine else { return false }
        return NSIntersectionRange(line, range).length > 0
            || NSLocationInRange(range.location, NSRange(location: line.location, length: line.length + 1))
    }

    /// Updates only the marker colors, for a cursor move in live mode.
    static func fadeSyntax(_ storage: NSTextStorage, spans: [MarkdownSpan], mode: MarkdownMode, cursorLine: NSRange?, theme: MarkdownTheme,
                           inEditing: Bool = false, hidden: [NSRange] = []) {
        let whole = NSRange(location: 0, length: storage.length)
        if !inEditing { storage.beginEditing() }
        for span in spans where span.kind == .syntax {
            let range = clamp(span.range, to: whole)
            guard range.length > 0 else { continue }
            // Markers under an overlay or inside a folded callout stay clear.
            if hidden.contains(where: { NSIntersectionRange($0, range).length > 0 }) { continue }
            let onCursorLine = isOnCursorLine(range, cursorLine)
            let color = mode == .live && !onCursorLine ? theme.faded : theme.muted
            storage.addAttribute(.foregroundColor, value: color, range: range)
        }
        if !inEditing { storage.endEditing() }
    }

    /// Simple (#184): the marks are hidden on every line, the cursor's line too. They stay in
    /// the text, one to one, drawn clear and almost without width.
    static func hideSyntax(_ storage: NSTextStorage, spans: [MarkdownSpan], hidden: [NSRange] = []) {
        let whole = NSRange(location: 0, length: storage.length)
        storage.beginEditing()
        for span in spans where span.kind == .syntax {
            let range = clamp(span.range, to: whole)
            guard range.length > 0, !hidden.contains(where: { NSIntersectionRange($0, range).length > 0 }) else { continue }
            storage.addAttributes([.font: inlineHiddenFont, .foregroundColor: UIColor.clear], range: range)
            storage.removeAttribute(.backgroundColor, range: range)
        }
        storage.endEditing()
    }

    private static func apply(_ span: MarkdownSpan, range: NSRange, storage: NSTextStorage, mode: MarkdownMode, theme: MarkdownTheme) {
        switch span.kind {
        case .heading:
            storage.addAttribute(.font, value: theme.headingFont(level: span.level, mode: mode), range: range)
            if mode != .source {
                storage.addAttribute(.paragraphStyle, value: paragraph(height: theme.headingLineHeight(level: span.level, mode: mode), spacingBefore: 8), range: range)
            }
        case .bold:
            addTrait(.traitBold, storage: storage, range: range)
        case .italic:
            addTrait(.traitItalic, storage: storage, range: range)
        case .strike:
            storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range)
        case .highlight:
            storage.addAttribute(.backgroundColor, value: theme.highlight, range: range)
        case .inlineCode:
            storage.addAttribute(.font, value: theme.mono(Tokens.TypeSize.code), range: range)
            storage.addAttribute(.backgroundColor, value: theme.sunken, range: range)
        case .codeBlock, .table:
            storage.addAttribute(.font, value: theme.mono(Tokens.TypeSize.code), range: range)
            if span.kind == .codeBlock {
                storage.addAttribute(.backgroundColor, value: theme.sunken, range: range)
                // Code is always left to right (UI-08).
                let style = paragraph(height: theme.lineHeight(.source, arabic: false), direction: .leftToRight)
                storage.addAttribute(.paragraphStyle, value: style, range: range)
            }
        case .quote:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
            let style = paragraph(height: theme.lineHeight(mode, arabic: false), indent: 16)
            storage.addAttribute(.paragraphStyle, value: style, range: range)
        case .listMarker:
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
        case .taskOpen:
            // Only the box `[ ]` in the accent; the task's words keep the text color, so an open task does not read
            // as a link (design review of #1116). The span starts at the box, as a done task's does.
            storage.addAttribute(.foregroundColor, value: theme.accent, range: taskBox(range, in: storage.string as NSString))
        case .taskDone:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
            if theme.lumen {
                let words = doneTaskWords(range, in: storage.string as NSString)
                if words.length > 0 {
                    storage.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: words)
                    storage.addAttribute(.strikethroughColor, value: theme.muted, range: words)
                }
            }
        case .link, .url, .wikilink, .embed:
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
            storage.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range)
            storage.addAttribute(.underlineColor, value: theme.accent.withAlphaComponent(0.35), range: range)
            if span.kind == .wikilink || span.kind == .embed {
                // `[[Simple harmonic motion]]` in a right-to-left line: the brackets are neutral, so the bidi algorithm
                // set them among the words ("Simple [[ … [[harmonic motion"; design review of #1116). The link is
                // laid out as one run in its own words' direction, with its brackets; the file's text is unchanged.
                let rtl = startsRightToLeft((storage.string as NSString).substring(with: range))
                let direction: NSWritingDirection = rtl ? .rightToLeft : .leftToRight
                storage.addAttribute(.writingDirection, value: [NSNumber(value: direction.rawValue | NSWritingDirectionFormatType.embedding.rawValue)],
                                     range: range)
            }
        case .tag:
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
            storage.addAttribute(.backgroundColor, value: theme.accentContainer.withAlphaComponent(0.6), range: range)
        case .frontMatter:
            storage.addAttribute(.font, value: theme.mono(Tokens.TypeSize.caption), range: range)
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
        case .rule, .comment:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
        case .math:
            addTrait(.traitItalic, storage: storage, range: range)
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
        case .syntax:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
        // M6: blocks are styled by RichBlockStyler; the spans give the markers their color.
        case .mathBlock:
            storage.addAttribute(.font, value: theme.mono(Tokens.TypeSize.code), range: range)
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
        case .mermaid, .codeLang:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
        case .callout, .div, .columnBreak:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
        case .slideBreak:
            storage.addAttribute(.foregroundColor, value: theme.accent, range: range)
            storage.addAttribute(.font, value: theme.mono(Tokens.TypeSize.code, weight: .semibold), range: range)
        case .speakerNote:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
            addTrait(.traitItalic, storage: storage, range: range)
        case .taskField:
            storage.addAttribute(.foregroundColor, value: theme.muted, range: range)
            storage.addAttribute(.font, value: theme.serif(Tokens.TypeSize.caption, weight: .regular), range: range)
        }
    }

    private static func addTrait(_ trait: UIFontDescriptor.SymbolicTraits, storage: NSTextStorage, range: NSRange) {
        storage.enumerateAttribute(.font, in: range) { value, subrange, _ in
            guard let font = value as? UIFont else { return }
            if let reading = ReadingFont.adding(trait, to: font) {
                storage.addAttribute(.font, value: reading, range: subrange)
                return
            }
            let traits = font.fontDescriptor.symbolicTraits.union(trait)
            if let descriptor = font.fontDescriptor.withSymbolicTraits(traits) {
                storage.addAttribute(.font, value: UIFont(descriptor: descriptor, size: font.pointSize), range: subrange)
            }
        }
    }

    static func paragraph(height: CGFloat, indent: CGFloat = 0, spacingBefore: CGFloat = 0,
                          direction: NSWritingDirection = .natural) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.baseWritingDirection = direction
        style.alignment = .natural
        style.firstLineHeadIndent = indent
        style.headIndent = indent
        style.paragraphSpacingBefore = spacingBefore
        return style
    }

    private static func clamp(_ range: NSRange, to whole: NSRange) -> NSRange {
        NSIntersectionRange(range, whole)
    }

    /// True when the first strong character of `line` is right-to-left:
    /// a letter from the Hebrew, Arabic and related blocks.
    static func startsRightToLeft(_ line: String) -> Bool {
        for scalar in line.unicodeScalars where scalar.properties.isAlphabetic {
            let v = scalar.value
            let rtl = (0x0590...0x08FF).contains(v) || (0xFB1D...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v)
                || (0x10800...0x10FFF).contains(v) || (0x1E800...0x1EFFF).contains(v)
            return rtl
        }
        return false
    }
}

/// The smallest replacement that turns `old` into `new`, so syncing the text
/// view after an undo keeps the scroll position.
enum TextDiff {
    static func replacement(from old: NSString, to new: NSString) -> (range: NSRange, text: String)? {
        if old.isEqual(to: new as String) { return nil }
        let oldLength = old.length, newLength = new.length
        var prefix = 0
        let limit = min(oldLength, newLength)
        while prefix < limit, old.character(at: prefix) == new.character(at: prefix) { prefix += 1 }
        var suffix = 0
        while suffix < limit - prefix,
              old.character(at: oldLength - 1 - suffix) == new.character(at: newLength - 1 - suffix) {
            suffix += 1
        }
        // Keep surrogate pairs whole.
        if prefix > 0, prefix < oldLength, UTF16.isTrailSurrogate(old.character(at: prefix)) { prefix -= 1 }
        if suffix > 0, oldLength - suffix > prefix, UTF16.isTrailSurrogate(old.character(at: oldLength - suffix)) { suffix -= 1 }
        let range = NSRange(location: prefix, length: oldLength - suffix - prefix)
        let text = new.substring(with: NSRange(location: prefix, length: newLength - suffix - prefix))
        return (range, text)
    }
}
