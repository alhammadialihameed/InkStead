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
    /// Simple (#184): no marks on any line, no property chips.
    var hidesMarks = false
    let colors: Tokens.Color
    let onOpenLink: (MarkdownLinkTarget) -> Void
    /// Opens a database view block full screen (MD-19).
    var onOpenBase: (String) -> Void = { _ in }
    /// Opens a library path from an overlay (a diagram link, a database row).
    var onOpenPath: (String) -> Void = { _ in }
    /// Other people's cursors in this note (SYN-26).
    var remoteCursors: [RemoteCursor] = []
    /// "Show authors": who wrote which part, empty when off.
    var authorSpans: [CollabAuthorSpan] = []
    /// While following someone: the first place they see (UTF-16).
    var followTop: Int? = nil
    /// The person scrolled by hand (ends following).
    var onUserScroll: () -> Void = {}
    /// A property chip under the title was tapped (flow 3): Note info.
    var onOpenInfo: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.colorScheme) private var colorScheme

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    /// The Headings rotor (UI-20 item 9): VoiceOver jumps from heading to
    /// heading in the source text. The reading view is a web page, which
    /// has its own.
    private static func headingRotor(_ view: MarkdownUITextView, model: MarkdownEditorModel) -> UIAccessibilityCustomRotor {
        UIAccessibilityCustomRotor(systemType: .heading) { [weak view, weak model] predicate in
            guard let view, let model else { return nil }
            var current: Int?
            if predicate.currentItem.targetElement === view, let range = predicate.currentItem.targetRange {
                current = view.offset(from: view.beginningOfDocument, to: range.start)
            }
            guard let found = RotorSearch.next(after: current, forward: predicate.searchDirection == .next, in: model.outline.map(\.range)),
                  let start = view.position(from: view.beginningOfDocument, offset: found.location),
                  let end = view.position(from: start, offset: found.length),
                  let range = view.textRange(from: start, to: end)
            else { return nil }
            view.scrollRangeToVisible(found)
            return UIAccessibilityCustomRotorItemResult(targetElement: view, targetRange: range)
        }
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
        view.accessibilityCustomRotors = [Self.headingRotor(view, model: model)]
        view.text = model.text
        view.commands = context.coordinator
        context.coordinator.textView = view
        // M9: images dropped or pasted become files embedded in the note.
        view.pasteConfiguration = MarkdownImageDrops.pasteConfiguration
        view.pasteDelegate = context.coordinator.imageDrops
        // M9: dragging an image embed drags the image out, to another app or the other side.
        view.textDragDelegate = context.coordinator.imageDrags

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)

        // Rich blocks (M6): callout and div backgrounds come from a custom
        // layout fragment; formulas, diagrams, code and columns are overlays.
        view.textLayoutManager?.delegate = context.coordinator.layoutDelegate
        context.coordinator.overlayHost.textView = view
        context.coordinator.overlayHost.delegate = context.coordinator
        view.overlayHost = context.coordinator.overlayHost
        context.coordinator.inlineMathHost.textView = view
        context.coordinator.inlineMathHost.onSizesChanged = { [weak coordinator = context.coordinator] in coordinator?.restyle() }
        view.inlineMathHost = context.coordinator.inlineMathHost
        context.coordinator.propertiesHost.textView = view
        context.coordinator.propertiesHost.onCycleStatus = { [weak coordinator = context.coordinator] in coordinator?.cycleStatus() }
        view.propertiesHost = context.coordinator.propertiesHost

        // A pencil press on an empty line starts a handwriting block (MD-18).
        let pencil = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePencil(_:)))
        pencil.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        pencil.minimumPressDuration = 0.35
        pencil.delegate = context.coordinator
        view.addGestureRecognizer(pencil)

        context.coordinator.configure(mode: mode, theme: theme, onOpenLink: onOpenLink, onOpenBase: onOpenBase, onOpenPath: onOpenPath)
        context.coordinator.restyle()
        return view
    }

    func updateUIView(_ view: MarkdownUITextView, context: Context) {
        let coordinator = context.coordinator
        let styleChanged = coordinator.mode != mode || coordinator.themeKey != themeKey || coordinator.hidesMarks != hidesMarks
        coordinator.configure(mode: mode, theme: theme, onOpenLink: onOpenLink, onOpenBase: onOpenBase, onOpenPath: onOpenPath)
        coordinator.hidesMarks = hidesMarks
        coordinator.themeKey = themeKey
        if coordinator.syncFromModel() || styleChanged {
            coordinator.restyle()
        }
        coordinator.revealIfNeeded()
        coordinator.onUserScroll = onUserScroll
        coordinator.propertiesHost.onOpenInfo = onOpenInfo
        view.showAuthorSpans(authorSpans)
        view.showRemoteCursors(remoteCursors)
        coordinator.showCards(context.coordinator.model.cardMarks)
        if let followTop, followTop != coordinator.followedTop {
            coordinator.followedTop = followTop
            coordinator.scroll(toOffset: followTop)
        } else if followTop == nil {
            coordinator.followedTop = nil
        }
    }

    private var scale: CGFloat {
        UIFontMetrics(forTextStyle: .body).scaledValue(for: 100, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))) / 100
    }

    private var theme: MarkdownTheme {
        MarkdownTheme(colors: colors, scale: scale, dark: colorScheme == .dark)
    }

    private var themeKey: String {
        "\(UIColor(colors.onSurface).description)|\(scale)|\(colorScheme == .dark)"
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate, MarkdownCommands, BlockOverlayHostDelegate {
        let model: MarkdownEditorModel
        weak var textView: MarkdownUITextView?
        /// Follow (SYN-26): the place shown for the person followed, and
        /// what ends following.
        var followedTop: Int?
        var onUserScroll: () -> Void = {}
        private var followScrolling = false
        var mode: MarkdownMode = .live
        var hidesMarks = false
        var themeKey = ""
        private var theme = MarkdownTheme(colors: Tokens.light)
        private var onOpenLink: (MarkdownLinkTarget) -> Void = { _ in }
        private var pendingEdit: (range: NSRange, text: String)?
        private var cursorLine: NSRange?
        private var cursorLineAtTouch: NSRange?
        private var isSyncing = false
        let layoutDelegate = RichLayoutDelegate()
        lazy var imageDrops = MarkdownImageDrops(model: model)
        lazy var imageDrags = MarkdownImageDrags(model: model)
        let overlayHost = BlockOverlayHost()
        /// Inline formulas drawn as pictures in live view (MD-13).
        let inlineMathHost = InlineMathHost()
        /// The property chips under the title in live view (flow 3).
        let propertiesHost = PropertiesOverlayHost()
        private var frontMatterRange: NSRange?
        private var frontMatterShown = false
        private var onOpenBase: (String) -> Void = { _ in }
        private var onOpenPath: (String) -> Void = { _ in }
        private var activeBlock: Int?
        private var hiddenRanges: [NSRange] = []
        /// Blocks shown as source after "Edit source", by key.
        private var sourceOnly: Set<String> = []
        private var catalog = CalloutCatalog.builtIn
        private var catalogLoaded = false

        init(model: MarkdownEditorModel) {
            self.model = model
        }

        func configure(mode: MarkdownMode, theme: MarkdownTheme, onOpenLink: @escaping (MarkdownLinkTarget) -> Void,
                       onOpenBase: @escaping (String) -> Void = { _ in }, onOpenPath: @escaping (String) -> Void = { _ in }) {
            self.mode = mode
            self.theme = theme
            self.onOpenLink = onOpenLink
            self.onOpenBase = onOpenBase
            self.onOpenPath = onOpenPath
        }

        private var blockInput: RichBlockInput {
            if !catalogLoaded {
                catalogLoaded = true
                if let styles = model.library.knowledge?.calloutTypes(), !styles.isEmpty {
                    catalog = CalloutCatalog(styles)
                }
            }
            return RichBlockInput(
                blocks: model.blocks, keys: model.blockKeys, activeIndex: activeBlock,
                reserved: overlayHost.reserved, foldOverrides: model.foldOverrides, catalog: catalog,
                dark: theme.isDark, settings: RichBlockSettings.current, checked: model.checkedGroup,
                sourceOnly: sourceOnly
            )
        }

        private var overlayContext: BlockOverlayContext {
            let settings = KnowledgeSettings.shared
            return BlockOverlayContext(
                theme: theme, dark: theme.isDark, library: model.library, notePath: model.path,
                lineNumbers: settings.codeLineNumbers, wrap: settings.codeWrap, tabWidth: settings.tabWidth,
                stackColumns: settings.stackColumns
            )
        }

        /// The flashcard icons, at the start offsets of their lines.
        func showCards(_ marks: [CardMarkEntry]) {
            guard let textView else { return }
            let text = textView.text as NSString
            let placed = marks.compactMap { mark in
                MarkdownText.rangeOfLine(mark.line, in: text).map { (start: $0.location, mark: mark) }
            }
            overlayHost.updateCards(mode == .reading ? [] : placed)
        }

        func restyle() {
            guard let textView else { return }
            cursorLine = MarkdownText.lineRange(in: textView.text as NSString, at: textView.selectedRange.location)
            activeBlock = RichBlockStyler.activeIndex(model.blocks, selection: textView.selectedRange)
            if model.blocks.count != model.blockKeys.count { model.restyle() }
            let input = blockInput
            let inlineMath = InlineMathInput(enabled: input.settings.renderMath, sizes: inlineMathHost.sizes, failed: inlineMathHost.failed)
            let styled = MarkdownStyler.style(textView.textStorage, spans: model.spans, mode: mode,
                                              cursorLine: hidesMarks ? nil : cursorLine,
                                              theme: theme, blocks: input, inlineMath: inlineMath)
            hiddenRanges = styled.hidden
            foldFrontMatter()
            if hidesMarks {
                MarkdownStyler.hideSyntax(textView.textStorage, spans: model.spans, hidden: hiddenRanges)
            }
            inlineMathHost.update(styled.inlineMath, context: overlayContext)
            overlayHost.update(blocks: input.blocks, keys: input.keys, activeIndex: input.activeIndex, mode: mode,
                               text: textView.textStorage.string as NSString, context: overlayContext,
                               settings: input.settings, sourceOnly: sourceOnly, checked: input.checked)
            textView.typingAttributes = [
                .font: theme.bodyFont(mode),
                .foregroundColor: theme.text,
                .paragraphStyle: MarkdownStyler.paragraph(height: theme.lineHeight(mode, arabic: false)),
            ]
        }

        /// True when the cursor is in the front matter, which then shows its YAML.
        private func cursorInFrontMatter(_ range: NSRange) -> Bool {
            guard let textView, textView.isFirstResponder else { return false }
            return textView.selectedRange.location < NSMaxRange(range)
        }

        /// In live view the front matter folds away and its properties show
        /// as chips under the note's title (flow 3, Writing A1).
        private func foldFrontMatter() {
            guard let textView else { return }
            let storage = textView.textStorage
            let ns = storage.string as NSString
            let front = TemplateMerge.frontMatter(storage.string)
            frontMatterRange = front?.range
            // Simple (#184) folds it away without chips: the properties stay in Note info.
            guard mode == .live, hidesMarks || !model.properties.isEmpty, let front, NSMaxRange(front.range) <= ns.length,
                  hidesMarks || !cursorInFrontMatter(front.range) else {
                frontMatterShown = front != nil
                propertiesHost.hide()
                return
            }
            frontMatterShown = false
            var location = NSMaxRange(front.range)
            var titleLine: NSRange?
            while location < ns.length {
                let line = ns.lineRange(for: NSRange(location: location, length: 0))
                let content = ns.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty {
                    if content.hasPrefix("# ") { titleLine = line }
                    break
                }
                location = NSMaxRange(line)
            }
            if hidesMarks {
                storage.beginEditing()
                storage.addAttributes([.font: UIFont.systemFont(ofSize: 0.1), .foregroundColor: UIColor.clear], range: front.range)
                storage.removeAttribute(.backgroundColor, range: front.range)
                let collapsed = NSMutableParagraphStyle()
                collapsed.minimumLineHeight = 0.1
                collapsed.maximumLineHeight = 0.1
                storage.addAttribute(.paragraphStyle, value: collapsed, range: front.range)
                storage.endEditing()
                hiddenRanges.append(front.range)
                propertiesHost.hide()
                return
            }
            let room = propertiesHost.height + 12
            storage.beginEditing()
            storage.addAttributes([.font: UIFont.systemFont(ofSize: 0.1), .foregroundColor: UIColor.clear], range: front.range)
            storage.removeAttribute(.backgroundColor, range: front.range)
            let collapsed = NSMutableParagraphStyle()
            collapsed.minimumLineHeight = 0.1
            collapsed.maximumLineHeight = 0.1
            storage.addAttribute(.paragraphStyle, value: collapsed, range: front.range)
            if let titleLine {
                let style = (storage.attribute(.paragraphStyle, at: titleLine.location, effectiveRange: nil) as? NSParagraphStyle)?
                    .mutableCopy() as? NSMutableParagraphStyle ?? NSMutableParagraphStyle()
                style.paragraphSpacing += room
                storage.addAttribute(.paragraphStyle, value: style, range: titleLine)
            } else {
                let first = ns.lineRange(for: NSRange(location: 0, length: 0))
                let reserved = NSMutableParagraphStyle()
                reserved.minimumLineHeight = room
                reserved.maximumLineHeight = room
                storage.addAttribute(.paragraphStyle, value: reserved, range: first)
            }
            storage.endEditing()
            hiddenRanges.append(front.range)
            let firstLine = ns.substring(with: ns.lineRange(for: NSRange(location: min(NSMaxRange(front.range), ns.length), length: 0)))
            if propertiesHost.show(model.properties, anchor: titleLine?.location ?? 0, below: titleLine != nil, dark: theme.isDark,
                                   rightToLeft: MarkdownStyler.startsRightToLeft(firstLine)) {
                DispatchQueue.main.async { [weak self] in self?.restyle() }
            }
        }

        /// The Status chip's tap: the next status, and Main's toast.
        func cycleStatus() {
            guard let next = model.cycleStatus() else { return }
            syncAfterOwnEdit()
            ToastCenter.post(KL.tr("Status: \(next)"))
            UIAccessibility.post(notification: .announcement, argument: KL.tr("Status: \(next)"))
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !hidesMarks, let range = frontMatterRange, cursorInFrontMatter(range) != frontMatterShown { restyle() }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if frontMatterRange != nil, frontMatterShown, mode == .live { restyle() }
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
            model.reportCursor()
        }

        // MARK: Follow (SYN-26)

        /// Shows the place another person sees at the top.
        func scroll(toOffset offset: Int) {
            guard let textView else { return }
            let length = (textView.text as NSString).length
            guard let position = textView.position(from: textView.beginningOfDocument, offset: min(max(offset, 0), length)) else { return }
            let caret = textView.caretRect(for: position)
            guard caret.minY.isFinite else { return }
            let maxY = max(textView.contentSize.height - textView.bounds.height + textView.adjustedContentInset.bottom, -textView.adjustedContentInset.top)
            let y = min(max(caret.minY - textView.textContainerInset.top, -textView.adjustedContentInset.top), maxY)
            followScrolling = true
            textView.setContentOffset(CGPoint(x: 0, y: y), animated: true)
        }

        func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
            followScrolling = false
            onUserScroll()
        }

        func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
            followScrolling = false
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            guard let textView, !followScrolling else { return }
            let point = CGPoint(x: textView.textContainerInset.left + 4, y: textView.contentOffset.y + textView.adjustedContentInset.top + textView.textContainerInset.top)
            guard let position = textView.closestPosition(to: point) else { return }
            model.library.presenceScroll(top: textView.offset(from: textView.beginningOfDocument, to: position))
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isSyncing else { return }
            model.selection = textView.selectedRange
            model.updateLinkQuery()
            model.reportCursor()
            guard mode == .live else { return }
            if !hidesMarks, let range = frontMatterRange, cursorInFrontMatter(range) != frontMatterShown {
                restyle()
                return
            }
            // Moving into or out of a block switches it between source and its rendering.
            let active = RichBlockStyler.activeIndex(model.blocks, selection: textView.selectedRange)
            if active != activeBlock {
                if let previous = activeBlock, previous < model.blockKeys.count { sourceOnly.remove(model.blockKeys[previous]) }
                restyle()
                return
            }
            let line = MarkdownText.lineRange(in: textView.text as NSString, at: textView.selectedRange.location)
            if hidesMarks {
                // Simple: the marks stay hidden on the cursor's line too.
                cursorLine = line
                return
            }
            if line != cursorLine {
                // An inline formula shows its source on the cursor's line and its picture elsewhere (MD-13).
                if model.spans.contains(where: {
                    $0.kind == .math && (MarkdownStyler.isOnCursorLine($0.range, line) || MarkdownStyler.isOnCursorLine($0.range, cursorLine))
                }) {
                    restyle()
                    return
                }
                cursorLine = line
                MarkdownStyler.fadeSyntax(textView.textStorage, spans: model.spans, mode: mode, cursorLine: line, theme: theme,
                                          hidden: hiddenRanges)
            }
        }

        // MARK: BlockOverlayHostDelegate

        func overlayHeightsChanged() {
            restyle()
        }

        func overlayActivate(at offset: Int) {
            guard let textView else { return }
            let length = (textView.text as NSString).length
            textView.becomeFirstResponder()
            textView.selectedRange = NSRange(location: min(max(0, offset), length), length: 0)
        }

        func overlayReplace(range: NSRange, with text: String) {
            model.replaceQuietly(range: range, with: text)
            let offset = textView?.contentOffset
            syncFromModel()
            restyle()
            if let offset { textView?.setContentOffset(offset, animated: false) }
        }

        func overlayToggleFold(blockStart: Int) {
            guard let block = model.blocks.first(where: { $0.start == blockStart }) else { return }
            let folded = model.foldOverrides[blockStart].map { !$0 } ?? (block.fold < 0)
            model.foldOverrides[blockStart] = folded
            restyle()
        }

        func overlayToggleChecked() {
            model.checkedCollapsed.toggle()
            KnowledgeSettings.shared.set("tasks.checklistCollapsed", model.checkedCollapsed)
            restyle()
        }

        func overlayOpenPath(_ path: String) {
            textView?.resignFirstResponder()
            onOpenPath(path)
        }

        func overlayOpenBase(source: String) {
            textView?.resignFirstResponder()
            onOpenBase(source)
        }

        /// Shows a rendered block's source until the cursor leaves it ("Edit source").
        func showSource(key: String, at offset: Int) {
            sourceOnly.insert(key)
            overlayActivate(at: offset)
            restyle()
        }

        @objc func handlePencil(_ recognizer: UILongPressGestureRecognizer) {
            guard recognizer.state == .began, mode == .live, InkBlockHost.canCreate, let textView else { return }
            let point = recognizer.location(in: textView)
            guard !overlayHost.contains(point), !propertiesHost.contains(point),
                  let position = textView.closestPosition(to: point) else { return }
            let offset = textView.offset(from: textView.beginningOfDocument, to: position)
            let ns = textView.text as NSString
            let line = MarkdownText.lineRange(in: ns, at: offset)
            guard ns.substring(with: line).trimmingCharacters(in: .whitespaces).isEmpty else { return }
            model.selection = NSRange(location: line.location, length: 0)
            model.insertInkBlock()
            syncAfterOwnEdit()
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
            // Overlays handle their own taps.
            guard !overlayHost.contains(point), !propertiesHost.contains(point) else { return }
            guard let position = textView.closestPosition(to: point) else { return }
            let offset = textView.offset(from: textView.beginningOfDocument, to: position)
            let ns = textView.text as NSString
            // A tap on a checkbox checks or unchecks the task (LRN-01). The
            // core's task span runs to the end of the line; only its first
            // three characters, `[ ]`, are the box.
            if let box = model.spans.last(where: {
                ($0.kind == .taskOpen || $0.kind == .taskDone) && $0.start <= offset && offset <= min($0.end, $0.start + 3)
            }) {
                let line = MarkdownText.lineNumber(in: ns, at: box.start)
                model.toggleTask(line: line)
                syncAfterOwnEdit()
                return
            }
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
    /// The rich block overlays (M6), kept on their lines while scrolling.
    var overlayHost: BlockOverlayHost?
    var inlineMathHost: InlineMathHost?
    var propertiesHost: PropertiesOverlayHost?

    override func layoutSubviews() {
        super.layoutSubviews()
        overlayHost?.layout()
        inlineMathHost?.layout()
        propertiesHost?.layout()
        if let remoteCursorOverlay, remoteCursorOverlay.frame.size != contentSize {
            remoteCursorOverlay.layout(in: self)
        }
        if let authorOverlay, authorOverlay.frame.size != contentSize {
            authorOverlay.layout(in: self)
        }
    }

    private var authorOverlay: AuthorTintOverlay?
    private var shownAuthorSpans: [CollabAuthorSpan]?

    func showAuthorSpans(_ spans: [CollabAuthorSpan]) {
        guard spans != (shownAuthorSpans ?? []) else { return }
        shownAuthorSpans = spans
        if authorOverlay == nil, !spans.isEmpty {
            let overlay = AuthorTintOverlay(frame: .zero)
            insertSubview(overlay, at: 0)
            authorOverlay = overlay
        }
        authorOverlay?.show(spans, in: self)
    }

    /// Other people's cursors (SYN-26), over the text. Optional: this view
    /// comes from `init(usingTextLayoutManager:)`, which skips Swift's
    /// property initial values.
    private var remoteCursorOverlay: RemoteCursorOverlay?
    private var shownRemoteCursors: [RemoteCursor]?

    func showRemoteCursors(_ cursors: [RemoteCursor]) {
        guard cursors != (shownRemoteCursors ?? []) || (!cursors.isEmpty && remoteCursorOverlay?.frame.size != contentSize) else { return }
        shownRemoteCursors = cursors
        if remoteCursorOverlay == nil, !cursors.isEmpty {
            let overlay = RemoteCursorOverlay(frame: .zero)
            addSubview(overlay)
            remoteCursorOverlay = overlay
        }
        remoteCursorOverlay?.show(cursors, in: self)
        if let remoteCursorOverlay { bringSubviewToFront(remoteCursorOverlay) }
    }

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
            InkMotion.fadeOut(mark, after: 1)
        }
    }
}
