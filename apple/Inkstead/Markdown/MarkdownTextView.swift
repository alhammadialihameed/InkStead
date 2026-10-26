// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The source and live views: a TextKit 2 `UITextView` styled from the core's
/// spans (MD-01). Every edit goes to the model, which forwards it to the core
/// note as one undo step; undo and redo use the core's history, not UIKit's.
struct MarkdownTextView: UIViewRepresentable {
    let model: MarkdownEditorModel
    /// Read here so SwiftUI calls `updateUIView` when they change.
    let revision: Int
    let revealRevision: Int
    let mode: MarkdownMode
    let colors: Tokens.Color
    let onOpenLink: (MarkdownLinkTarget) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeUIView(context: Context) -> MarkdownUITextView {
        let view = MarkdownUITextView(usingTextLayoutManager: true)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.autocorrectionType = .default
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.textContainerInset = UIEdgeInsets(top: 16, left: 0, bottom: 120, right: 0)
        view.adjustsFontForContentSizeCategory = false
        view.accessibilityIdentifier = "markdown.text"
        view.text = model.text
        view.commands = context.coordinator
        context.coordinator.textView = view

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        context.coordinator.configure(mode: mode, theme: theme, onOpenLink: onOpenLink)
        context.coordinator.restyle()
        return view
    }

    func updateUIView(_ view: MarkdownUITextView, context: Context) {
        let coordinator = context.coordinator
        let styleChanged = coordinator.mode != mode || coordinator.themeKey != themeKey
        coordinator.configure(mode: mode, theme: theme, onOpenLink: onOpenLink)
        coordinator.themeKey = themeKey
        if coordinator.syncFromModel() || styleChanged {
            coordinator.restyle()
        }
        coordinator.revealIfNeeded()
    }

    private var scale: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))) / 100
    }

    private var theme: MarkdownTheme {
        MarkdownTheme(colors: colors, scale: scale)
    }

    private var themeKey: String {
        "\(UIColor(colors.onSurface).description)|\(scale)"
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate, MarkdownCommands {
        let model: MarkdownEditorModel
        weak var textView: MarkdownUITextView?
        var mode: MarkdownMode = .live
        var themeKey = ""
        private var theme = MarkdownTheme(colors: Tokens.light)
        private var onOpenLink: (MarkdownLinkTarget) -> Void = { _ in }
        private var pendingEdit: (range: NSRange, text: String)?
        private var cursorLine: NSRange?
        private var cursorLineAtTouch: NSRange?
        private var isSyncing = false

        init(model: MarkdownEditorModel) {
            self.model = model
        }

        func configure(mode: MarkdownMode, theme: MarkdownTheme, onOpenLink: @escaping (MarkdownLinkTarget) -> Void) {
            self.mode = mode
            self.theme = theme
            self.onOpenLink = onOpenLink
        }

        func restyle() {
            guard let textView else { return }
            cursorLine = MarkdownText.lineRange(in: textView.text as NSString, at: textView.selectedRange.location)
            MarkdownStyler.style(textView.textStorage, spans: model.spans, mode: mode, cursorLine: cursorLine, theme: theme)
            textView.typingAttributes = [
                .font: theme.bodyFont(mode),
                .foregroundColor: theme.text,
                .paragraphStyle: MarkdownStyler.paragraph(height: theme.lineHeight(mode, arabic: false)),
            ]
        }

        /// Brings the text view in step with the model after an outside
        /// change. Returns true when the text changed.
        @discardableResult
        func syncFromModel() -> Bool {
            guard let textView else { return false }
            var changed = false
            let current = textView.textStorage.string as NSString
            if let change = TextDiff.replacement(from: current, to: model.text as NSString) {
                isSyncing = true
                textView.textStorage.beginEditing()
                textView.textStorage.replaceCharacters(in: change.range, with: change.text)
                textView.textStorage.endEditing()
                isSyncing = false
                changed = true
            }
            if let selection = model.takePendingSelection() {
                let length = (textView.text as NSString).length
                let location = min(selection.location, length)
                let offset = textView.contentOffset
                textView.selectedRange = NSRange(location: location, length: min(selection.length, length - location))
                if model.scrollsToPendingSelection {
                    textView.scrollRangeToVisible(textView.selectedRange)
                } else {
                    // Another device's edit: the view stays where the person is reading.
                    textView.setContentOffset(offset, animated: false)
                }
            }
            return changed
        }

        func revealIfNeeded() {
            guard let textView, let range = model.revealRange else { return }
            model.revealRange = nil
            let length = (textView.text as NSString).length
            let safe = NSIntersectionRange(range, NSRange(location: 0, length: length))
            DispatchQueue.main.async {
                textView.selectedRange = NSRange(location: safe.location, length: 0)
                textView.scrollRangeToVisible(safe)
                textView.flashHighlight(safe)
            }
        }

        // MARK: UITextViewDelegate

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard !isSyncing else { return true }
            // Keep the model's text equal to the view's before computing helpers.
            if text == "\n", let edit = model.listContinuation(at: range) {
                model.apply(edit)
                syncAfterOwnEdit()
                return false
            }
            if let edit = model.bracketCompletion(at: range, typed: text) {
                model.apply(edit)
                syncAfterOwnEdit()
                return false
            }
            pendingEdit = (range, text)
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isSyncing else { return }
            let newText = textView.text ?? ""
            if let edit = pendingEdit {
                model.userEdited(range: edit.range, replacement: edit.text, newText: newText)
            } else if let change = TextDiff.replacement(from: model.text as NSString, to: newText as NSString) {
                // Dictation and some keyboards change text without asking first.
                model.userEdited(range: change.range, replacement: change.text, newText: newText)
            }
            pendingEdit = nil
            restyle()
            model.selection = textView.selectedRange
            model.updateLinkQuery()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isSyncing else { return }
            model.selection = textView.selectedRange
            model.updateLinkQuery()
            guard mode == .live else { return }
            let line = MarkdownText.lineRange(in: textView.text as NSString, at: textView.selectedRange.location)
            if line != cursorLine {
                cursorLine = line
                MarkdownStyler.fadeSyntax(textView.textStorage, spans: model.spans, mode: mode, cursorLine: line, theme: theme)
            }
        }

        private func syncAfterOwnEdit() {
            syncFromModel()
            restyle()
            model.updateLinkQuery()
        }

        // MARK: Links

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            cursorLineAtTouch = textView?.isFirstResponder == true ? cursorLine : nil
            return true
        }

        /// In live view a tap on a link, wikilink or tag follows it, unless the
        /// cursor is already on that line (then the tap is for editing).
        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard mode == .live, let textView, recognizer.state == .ended else { return }
            let point = recognizer.location(in: textView)
            guard let position = textView.closestPosition(to: point) else { return }
            let offset = textView.offset(from: textView.beginningOfDocument, to: position)
            let ns = textView.text as NSString
            if let touched = cursorLineAtTouch, NSLocationInRange(offset, NSRange(location: touched.location, length: touched.length + 1)) {
                return
            }
            let kinds: Set<MarkdownSpanKind> = [.wikilink, .embed, .link, .url, .tag]
            guard let span = model.spans.last(where: { kinds.contains($0.kind) && $0.start <= offset && offset < $0.end }) else { return }
            let source = ns.substring(with: NSIntersectionRange(span.range, NSRange(location: 0, length: ns.length)))
            guard let target = MarkdownLinkTarget(kind: span.kind, source: source) else { return }
            textView.resignFirstResponder()
            onOpenLink(target)
        }

        // MARK: MarkdownCommands

        func runCommand(_ command: MarkdownCommand) {
            switch command {
            case .undo: model.undo()
            case .redo: model.redo()
            case .bold: model.format(.bold)
            case .italic: model.format(.italic)
            case .link: model.format(.link)
            case .indent: model.indent(outdent: false)
            case .outdent: model.indent(outdent: true)
            }
            syncFromModel()
            restyle()
        }
    }
}

/// Where a tapped link goes.
enum MarkdownLinkTarget: Equatable {
    case wiki(WikiLink)
    case url(URL)
    /// A Markdown link to a note path, relative to the current note.
    case relative(String)
    case tag(String)

    init?(kind: MarkdownSpanKind, source: String) {
        switch kind {
        case .wikilink, .embed:
            guard let link = WikiLink(source: source) else { return nil }
            self = .wiki(link)
        case .tag:
            let tag = source.hasPrefix("#") ? String(source.dropFirst()) : source
            guard !tag.isEmpty else { return nil }
            self = .tag(tag)
        case .url:
            guard let url = URL(string: source.trimmingCharacters(in: .whitespaces)) else { return nil }
            self = .url(url)
        case .link:
            // [text](target)
            guard let open = source.range(of: "](", options: .backwards), source.hasSuffix(")") else { return nil }
            let target = String(source[open.upperBound..<source.index(before: source.endIndex)])
            if let url = URL(string: target), let scheme = url.scheme, !scheme.isEmpty {
                self = .url(url)
            } else {
                self = .relative(target.removingPercentEncoding ?? target)
            }
        default:
            return nil
        }
    }
}

enum MarkdownCommand {
    case undo, redo, bold, italic, link, indent, outdent
}

@MainActor
protocol MarkdownCommands: AnyObject {
    func runCommand(_ command: MarkdownCommand)
}

/// A text view whose undo goes to the core, with the editor's keyboard
/// shortcuts (UI-18).
final class MarkdownUITextView: UITextView {
    weak var commands: MarkdownCommands?

    /// UIKit's own undo stack is off; the core keeps the history (MD-01 step 9).
    override var undoManager: UndoManager? { nil }

    override var keyCommands: [UIKeyCommand]? {
        let list: [(String, UIKeyModifierFlags, Selector, String)] = [
            ("z", .command, #selector(undoCommand), L10n.tr("Undo")),
            ("z", [.command, .shift], #selector(redoCommand), L10n.tr("Redo")),
            ("b", .command, #selector(boldCommand), L10n.tr("Bold")),
            ("i", .command, #selector(italicCommand), L10n.tr("Italic")),
            ("k", .command, #selector(linkCommand), L10n.tr("Link")),
            ("\t", [], #selector(indentCommand), L10n.tr("Indent")),
            ("\t", .shift, #selector(outdentCommand), L10n.tr("Outdent")),
        ]
        let own = list.map { input, flags, action, title in
            let command = UIKeyCommand(title: title, action: action, input: input, modifierFlags: flags)
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
        return (super.keyCommands ?? []) + own
    }

    @objc private func undoCommand() { commands?.runCommand(.undo) }
    @objc private func redoCommand() { commands?.runCommand(.redo) }
    @objc private func boldCommand() { commands?.runCommand(.bold) }
    @objc private func italicCommand() { commands?.runCommand(.italic) }
    @objc private func linkCommand() { commands?.runCommand(.link) }
    @objc private func indentCommand() { commands?.runCommand(.indent) }
    @objc private func outdentCommand() { commands?.runCommand(.outdent) }

    /// Highlights a range for a second, for a jump from search or a link (MD-05 step 4).
    func flashHighlight(_ range: NSRange) {
        guard range.length > 0, let start = position(from: beginningOfDocument, offset: range.location),
              let end = position(from: start, offset: range.length),
              let textRange = textRange(from: start, to: end) else { return }
        let rects = selectionRects(for: textRange).map(\.rect).filter { !$0.isEmpty }
        for rect in rects {
            let mark = UIView(frame: rect.insetBy(dx: -2, dy: -1))
            mark.backgroundColor = tintColor.withAlphaComponent(0.18)
            mark.layer.cornerRadius = 4
            mark.isUserInteractionEnabled = false
            addSubview(mark)
            UIView.animate(withDuration: 0.4, delay: 1, options: []) {
                mark.alpha = 0
            } completion: { _ in
                mark.removeFromSuperview()
            }
        }
    }
}
