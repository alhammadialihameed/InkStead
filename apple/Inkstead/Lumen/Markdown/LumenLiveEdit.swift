// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// UIKit has already shifted the attributes of the unchanged suffix. Compare
/// spans in the new coordinates so a single insertion doesn't repaint that suffix.
struct LumenLiveEdit {
    let replaced: NSRange
    let inserted: Int

    var delta: Int { inserted - replaced.length }

    func shifted(_ range: NSRange) -> NSRange {
        if NSMaxRange(range) <= replaced.location { return range }
        if range.location >= NSMaxRange(replaced) {
            return NSRange(location: range.location + delta, length: range.length)
        }
        let start = min(range.location, replaced.location)
        let end = max(NSMaxRange(range) + delta, replaced.location + inserted)
        return NSRange(location: start, length: end - start)
    }

    /// The parser can change spans outside the input line, e.g. a closing
    /// emphasis marker or a fence. Include both lost and newly styled text.
    func affected(in text: NSString, previous: [MarkdownSpan], current: [MarkdownSpan],
                  oldBlocks: [NSRange], blocks: [NSRange]) -> NSRange {
        let insertion = NSRange(location: replaced.location, length: inserted)
        var dirty = text.lineRange(for: insertion)
        // The first character following a typed newline may inherit the
        // previous paragraph's decoration, even if it has no Markdown spans.
        if inserted > 0 {
            dirty = NSUnionRange(dirty, text.lineRange(for: NSRange(location: NSMaxRange(insertion), length: 0)))
        }
        var changes = Set(current)
        for span in previous {
            let range = shifted(span.range)
            guard range.length > 0 else { continue }
            let moved = MarkdownSpan(start: range.location, end: NSMaxRange(range), kind: span.kind, level: span.level)
            if changes.remove(moved) == nil { dirty = NSUnionRange(dirty, range) }
        }
        for span in changes { dirty = NSUnionRange(dirty, span.range) }
        let old = Set(oldBlocks.map(shifted))
        for range in old.symmetricDifference(blocks) where range.length > 0 {
            dirty = NSUnionRange(dirty, range)
        }
        return Self.expanded(dirty, in: text, blocks: blocks)
    }

    static func expanded(_ range: NSRange, in text: NSString, blocks: [NSRange]) -> NSRange {
        let start = min(range.location, text.length)
        let length = min(range.length, text.length - start)
        var dirty = text.lineRange(for: NSRange(location: start, length: length))
        // A rendered block is one layout unit, including its closing fence.
        for block in blocks where NSIntersectionRange(block, dirty).length > 0 {
            dirty = NSUnionRange(dirty, text.lineRange(for: block))
        }
        return dirty
    }
}
