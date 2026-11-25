// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// Another person's cursor in a Markdown note (SYN-26), in UTF-16 units.
struct RemoteCursor: Equatable {
    var name: String
    var color: UInt32
    var anchor: Int
    var head: Int
}

/// Draws other people's cursors and selections over a text view: a colored
/// bar with the name above it, and a light highlight for a selection.
/// Lives in the text view's content, so it scrolls with the text.
final class RemoteCursorOverlay: UIView {
    private var cursors: [RemoteCursor] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        accessibilityIdentifier = "markdown.remoteCursors"
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(_ cursors: [RemoteCursor], in textView: UITextView) {
        self.cursors = cursors
        layout(in: textView)
    }

    /// Places the marks again after the text or its layout changed.
    func layout(in textView: UITextView) {
        frame = CGRect(origin: .zero, size: textView.contentSize)
        subviews.forEach { $0.removeFromSuperview() }
        let length = (textView.text as NSString).length
        for cursor in cursors {
            let color = UIColor(argb: cursor.color)
            let low = min(max(min(cursor.anchor, cursor.head), 0), length)
            let high = min(max(max(cursor.anchor, cursor.head), 0), length)
            let head = min(max(cursor.head, 0), length)
            if high > low,
               let start = textView.position(from: textView.beginningOfDocument, offset: low),
               let end = textView.position(from: textView.beginningOfDocument, offset: high),
               let range = textView.textRange(from: start, to: end)
            {
                for rect in textView.selectionRects(for: range) where rect.rect.width > 0 {
                    let mark = UIView(frame: rect.rect)
                    mark.backgroundColor = color.withAlphaComponent(0.18)
                    addSubview(mark)
                }
            }
            guard let position = textView.position(from: textView.beginningOfDocument, offset: head) else { continue }
            let caret = textView.caretRect(for: position)
            guard caret.height.isFinite, caret.height > 0 else { continue }
            let bar = UIView(frame: CGRect(x: caret.minX - 1, y: caret.minY, width: 2, height: caret.height))
            bar.backgroundColor = color
            addSubview(bar)
            let label = UILabel()
            label.text = " \(cursor.name) "
            label.font = .systemFont(ofSize: 11, weight: .semibold)
            label.textColor = PeerColor.words(on: color)
            label.backgroundColor = color
            label.layer.cornerRadius = 3
            label.layer.masksToBounds = true
            label.sizeToFit()
            let x = min(max(caret.minX - 1, 0), max(bounds.width - label.bounds.width, 0))
            label.frame.origin = CGPoint(x: x, y: max(caret.minY - label.bounds.height, 0))
            addSubview(label)
        }
    }
}

/// "Show authors" (SYN-26): each person's text with a light wash and an
/// underline in their color. Behind the cursors, scrolling with the text.
final class AuthorTintOverlay: UIView {
    private var spans: [CollabAuthorSpan] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        backgroundColor = .clear
        accessibilityIdentifier = "markdown.authors"
    }

    required init?(coder: NSCoder) {
        fatalError("not used")
    }

    func show(_ spans: [CollabAuthorSpan], in textView: UITextView) {
        self.spans = spans
        layout(in: textView)
    }

    func layout(in textView: UITextView) {
        frame = CGRect(origin: .zero, size: textView.contentSize)
        subviews.forEach { $0.removeFromSuperview() }
        let length = (textView.text as NSString).length
        for span in spans {
            let low = min(max(span.start, 0), length)
            let high = min(max(span.end, 0), length)
            guard high > low,
                  let start = textView.position(from: textView.beginningOfDocument, offset: low),
                  let end = textView.position(from: textView.beginningOfDocument, offset: high),
                  let range = textView.textRange(from: start, to: end)
            else { continue }
            let color = UIColor(argb: span.color)
            for rect in textView.selectionRects(for: range) where rect.rect.width > 0 {
                let wash = UIView(frame: rect.rect)
                wash.backgroundColor = color.withAlphaComponent(0.10)
                addSubview(wash)
                let line = UIView(frame: CGRect(x: rect.rect.minX, y: rect.rect.maxY - 2, width: rect.rect.width, height: 2))
                line.backgroundColor = color.withAlphaComponent(0.85)
                addSubview(line)
            }
        }
    }
}
