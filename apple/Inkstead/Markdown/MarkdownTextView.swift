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
    /// Simple (#184): no Markdown marks on any line, and the YAML never shows.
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
    /// A tag chip was tapped (flow 3, M1): that tag's notes.
    var onOpenTag: (String) -> Void = { _ in }
    /// Lumen (LumenFlags.markdown): a task was checked with a tap, for the "Task done · Undo" toast.
    var onTaskChecked: (() -> Void)?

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
        view.propertiesHost = context.coordinator.propertiesHost
        context.coordinator.propertiesHost.onHeightChange = { [weak coordinator = context.coordinator] in coordinator?.restyle() }

        // A pencil press on an empty line starts a handwriting block (MD-18).
        let pencil = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePencil(_:)))
        pencil.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        pencil.minimumPressDuration = 0.35
        pencil.delegate = context.coordinator
        view.addGestureRecognizer(pencil)

        context.coordinator.configure(mode: mode, theme: theme, onOpenLink: onOpenLink, onOpenBase: onOpenBase, onOpenPath: onOpenPath)
        context.coordinator.hidesMarks = hidesMarks
        context.coordinator.themeKey = themeKey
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
            coordinator.restyle(forceFull: styleChanged)
        }
        coordinator.revealIfNeeded()
        coordinator.onUserScroll = onUserScroll
        coordinator.propertiesHost.onOpenInfo = onOpenInfo
        coordinator.onTaskChecked = onTaskChecked
        coordinator.propertiesHost.onOpenTag = onOpenTag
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
        var theme = MarkdownTheme(colors: colors, scale: scale, dark: colorScheme == .dark)
        theme.bodyFamily = model.noteFont
        theme.lumen = LumenMarkdown.isOn
        return theme
    }

    private var themeKey: String {
        "\(UIColor(colors.onSurface).description)|\(scale)|\(colorScheme == .dark)|\(model.noteFont ?? "")|\(LumenMarkdown.isOn)"
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate, UIGestureRecognizerDelegate, MarkdownCommands, BlockOverlayHostDelegate {
        let model: MarkdownEditorModel
        weak var textView: MarkdownUITextView?
        /// Follow (SYN-26): the place shown for the person followed, and
        /// what ends following.
        var followedTop: Int?
        var onUserScroll: () -> Void = {}
        var onTaskChecked: (() -> Void)?
        private var followScrolling = false
        var mode: MarkdownMode = .live
        var hidesMarks = false
        var themeKey = ""
        private var theme = MarkdownTheme(colors: Tokens.light)
        private var onOpenLink: (MarkdownLinkTarget) -> Void = { _ in }
        private var pendingEdit: (range: NSRange, text: String)?
        private var cursorLine: NSRange?
        private var cursorLineAtTouch: NSRange?
        private var offsetAtTouch: Int?
        private var installedTaskAction = false
        private var live: Bool { theme.lumen && mode == .live }
        private var previousSpans: [MarkdownSpan] = []
        private var previousBlocks: [NSRange] = []
        private var placements: [InlineMathPlacement] = []
        private var pendingStyleEdit: LumenLiveEdit?
        private var deferredComposition = false
        private var isStyling = false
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
            var settings = RichBlockSettings.current
            settings.renderTables = theme.lumen
            return RichBlockInput(
                blocks: model.blocks, keys: model.blockKeys, activeIndex: activeBlock,
                reserved: overlayHost.reserved, foldOverrides: model.foldOverrides, catalog: catalog,
                dark: theme.isDark, settings: settings, checked: model.checkedGroup,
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

        private func editingLine(_ view: UITextView) -> NSRange? {
            guard !live || view.isFirstResponder else { return nil }
            return MarkdownText.lineRange(in: view.textStorage.string as NSString, at: view.selectedRange.location)
        }

        private func resolvedActiveBlock(in view: UITextView) -> Int? {
            guard let index = RichBlockStyler.activeIndex(model.blocks, selection: view.selectedRange) else { return nil }
            // Keep a live table rendered when the main text view is not focused (for instance on open at offset 0
            // or while a cell editor inside the table holds focus).
            if live, model.blocks[index].kind == .table, !view.isFirstResponder { return nil }
            return index
        }

        func restyle(cursorOnly: Bool = false, forceFull: Bool = false) {
            guard let textView, !isStyling else { return }
            if live, textView.markedTextRange != nil {
                deferredComposition = true
                return
            }
            isStyling = true
            defer { isStyling = false }
            let oldLine = cursorLine
            cursorLine = editingLine(textView)
            activeBlock = resolvedActiveBlock(in: textView)
            if model.blocks.count != model.blockKeys.count { model.restyle() }
            let input = blockInput
            let inlineMath = InlineMathInput(enabled: input.settings.renderMath, sizes: inlineMathHost.sizes, failed: inlineMathHost.failed)
            let storage = textView.textStorage
            let text = storage.string as NSString
            let edit = forceFull ? nil : pendingStyleEdit
            pendingStyleEdit = nil
            var blocks = input.blocks.map(\.range)
            if let checked = input.checked { blocks.append(checked.range) }
            var scopes: [NSRange] = []
            if live, !deferredComposition, let edit {
                // Ordinary body edits cannot change the YAML prefix. Avoid
                // splitting a long note into lines just to find it again.
                if let frontMatterRange, edit.replaced.location >= NSMaxRange(frontMatterRange) {
                    blocks.append(frontMatterRange)
                } else if let front = TemplateMerge.frontMatter(storage.string) {
                    blocks.append(front.range)
                }
                let dirty = edit.affected(in: text, previous: previousSpans, current: model.spans,
                                          oldBlocks: previousBlocks, blocks: blocks)
                scopes = [dirty]
                let old = oldLine.map(edit.shifted)
                if old != cursorLine {
                    for line in [old, cursorLine].compactMap({ $0 }) where NSIntersectionRange(dirty, line).length == 0 && line.length > 0 {
                        scopes.append(LumenLiveEdit.expanded(line, in: text, blocks: blocks))
                    }
                }
                hiddenRanges = hiddenRanges.map(edit.shifted).filter { $0.length > 0 }
                placements = placements.map { InlineMathPlacement(range: edit.shifted($0.range), formula: $0.formula) }
            } else if live, !deferredComposition, cursorOnly {
                if let frontMatterRange { blocks.append(frontMatterRange) }
                scopes = [oldLine, cursorLine].compactMap { $0 }.map { LumenLiveEdit.expanded($0, in: text, blocks: blocks) }
            }
            deferredComposition = false
            let full = scopes.isEmpty
            if full {
                hiddenRanges.removeAll()
                placements.removeAll()
                scopes = [NSRange(location: 0, length: text.length)]
            }
            for scope in Set(scopes) {
                hiddenRanges.removeAll { NSIntersectionRange($0, scope).length > 0 }
                placements.removeAll { NSIntersectionRange($0.range, scope).length > 0 || $0.range.length == 0 }
                let styled = MarkdownStyler.style(storage, spans: model.spans, mode: mode,
                                                  cursorLine: hidesMarks ? nil : cursorLine,
                                                  theme: theme, blocks: input, inlineMath: inlineMath, scope: full ? nil : scope)
                hiddenRanges += styled.hidden
                placements += styled.inlineMath
            }
            if full || scopes.contains(where: { $0.location == 0 }) { foldFrontMatter() }
            if hidesMarks {
                let syntax = full ? model.spans : model.spans.filter { span in
                    span.kind == .syntax && scopes.contains { NSIntersectionRange($0, span.range).length > 0 }
                }
                MarkdownStyler.hideSyntax(storage, spans: syntax, hidden: hiddenRanges)
            }
            previousSpans = live ? model.spans : []
            previousBlocks = live ? input.blocks.map(\.range) + [input.checked?.range, frontMatterRange].compactMap { $0 } : []
            placements.sort { $0.range.location < $1.range.location }
            if live || installedTaskAction { updateTaskAction() }
            inlineMathHost.update(placements, context: overlayContext)
            overlayHost.update(blocks: input.blocks, keys: input.keys, activeIndex: input.activeIndex, mode: mode,
                               text: textView.textStorage.string as NSString, context: overlayContext,
                               settings: input.settings, sourceOnly: sourceOnly, checked: input.checked,
                               changed: full ? nil : scopes)
            guard !live || textView.selectedRange.length == 0 else { return }
            textView.typingAttributes = [
                .font: theme.bodyFont(mode),
                .foregroundColor: theme.text,
                .paragraphStyle: MarkdownStyler.paragraph(height: theme.lineHeight(mode, arabic: false)),
            ]
        }

        /// True when the cursor is in the front matter, which then shows its YAML. Simple
        /// never shows it: the properties are edited in Note info.
        private func cursorInFrontMatter(_ range: NSRange) -> Bool {
            guard !hidesMarks, let textView, textView.isFirstResponder else { return false }
            return textView.selectedRange.location < NSMaxRange(range)
        }

        /// In live view the front matter folds away and its properties show
        /// as chips above the note's title (flow 3, Writing A1 and M1).
        private func foldFrontMatter() {
            guard let textView else { return }
            let storage = textView.textStorage
            let ns = storage.string as NSString
            let front = TemplateMerge.frontMatter(storage.string)
            frontMatterRange = front?.range
            guard mode == .live, hidesMarks || !model.properties.isEmpty, let front, NSMaxRange(front.range) <= ns.length,
                  !cursorInFrontMatter(front.range) else {
                frontMatterShown = front != nil
                propertiesHost.hide()
                return
            }
            frontMatterShown = false
            let room = propertiesHost.height + 12
            storage.beginEditing()
            storage.addAttributes([.font: UIFont.systemFont(ofSize: 0.1), .foregroundColor: UIColor.clear], range: front.range)
            storage.removeAttribute(.backgroundColor, range: front.range)
            let collapsed = NSMutableParagraphStyle()
            collapsed.minimumLineHeight = 0.1
            collapsed.maximumLineHeight = 0.1
            storage.addAttribute(.paragraphStyle, value: collapsed, range: front.range)
            if model.properties.isEmpty {
                // Simple with an empty front matter: folded away, no chips.
                storage.endEditing()
                hiddenRanges.append(front.range)
                propertiesHost.hide()
                return
            }
            // The chips sit above the title, where the front matter was (flow 3, M1): its first
            // line keeps their room.
            let first = ns.lineRange(for: NSRange(location: 0, length: 0))
            let reserved = NSMutableParagraphStyle()
            reserved.minimumLineHeight = room
            reserved.maximumLineHeight = room
            storage.addAttribute(.paragraphStyle, value: reserved, range: first)
            storage.endEditing()
            hiddenRanges.append(front.range)
            let firstLine = ns.substring(with: ns.lineRange(for: NSRange(location: min(NSMaxRange(front.range), ns.length), length: 0)))
            if propertiesHost.show(model.properties, anchor: 0, below: false, dark: theme.isDark,
                                   rightToLeft: MarkdownStyler.startsRightToLeft(firstLine)) {
                DispatchQueue.main.async { [weak self] in self?.restyle() }
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if live { restyle(cursorOnly: true) }
            else if let range = frontMatterRange, cursorInFrontMatter(range) != frontMatterShown { restyle() }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if live { restyle(cursorOnly: true) }
            else if frontMatterRange != nil, frontMatterShown, mode == .live { restyle() }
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
                if live { pendingStyleEdit = LumenLiveEdit(replaced: change.range, inserted: change.text.utf16.count) }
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

        /// The system's menu keeps Look Up and Translate (with Replace: the text is the person's own); its web
        /// search is ours, which asks first (UI-28).
        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange, suggestedActions: [UIMenuElement]) -> UIMenu? {
            let selected = ((textView.text ?? "") as NSString).substring(with: range)
            return SelectionEditMenu.menu(suggestedActions, selected: selected) { [weak model] text in
                model?.selectionToolCall = SelectionToolCall(tool: .searchWeb, text: text, replace: nil)
            }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            guard !isSyncing else { return true }
            // Keep the model's text equal to the view's before computing helpers.
            if text == "\n", model.slashQuery != nil {
                if model.insertSelectedSlashItem() {
                    syncAfterOwnEdit()
                    return false
                }
            }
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
                if live, model.text.utf16.count - edit.range.length + edit.text.utf16.count == newText.utf16.count {
                    pendingStyleEdit = LumenLiveEdit(replaced: edit.range, inserted: edit.text.utf16.count)
                }
                model.userEdited(range: edit.range, replacement: edit.text, newText: newText)
            } else if let change = TextDiff.replacement(from: model.text as NSString, to: newText as NSString) {
                // Dictation and some keyboards change text without asking first.
                if live { pendingStyleEdit = LumenLiveEdit(replaced: change.range, inserted: change.text.utf16.count) }
                model.userEdited(range: change.range, replacement: change.text, newText: newText)
            }
            pendingEdit = nil
            restyle()
            model.selection = textView.selectedRange
            updateQueries()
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
            guard !isSyncing, !isStyling else { return }
            model.selection = textView.selectedRange
            updateQueries()
            model.reportCursor()
            guard mode == .live else { return }
            if live {
                guard pendingEdit == nil, pendingStyleEdit == nil, textView.markedTextRange == nil,
                      textView.textStorage.length == model.text.utf16.count else { return }
                let next = resolvedActiveBlock(in: textView)
                if next != activeBlock, let previous = activeBlock, previous < model.blockKeys.count {
                    sourceOnly.remove(model.blockKeys[previous])
                }
                if deferredComposition || next != activeBlock || editingLine(textView) != cursorLine {
                    restyle(cursorOnly: true)
                }
                return
            }
            if let range = frontMatterRange, cursorInFrontMatter(range) != frontMatterShown {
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

        /// The `[[` picker and the "/" popover follow the caret.
        private func updateQueries() {
            model.updateLinkQuery()
            model.updateSlashQuery()
            guard model.slashQuery != nil, let textView, let range = textView.selectedTextRange else { return }
            let caret = textView.caretRect(for: range.end)
            guard caret.minX.isFinite, caret.minY.isFinite else { return }
            // From the text's coordinates to the text view's visible frame, which is the frame of
            // this view in SwiftUI.
            let visible = caret.offsetBy(dx: -textView.bounds.minX, dy: -textView.bounds.minY)
            if visible != model.slashAnchor { model.slashAnchor = visible }
        }

        private func syncAfterOwnEdit() {
            syncFromModel()
            restyle()
            updateQueries()
        }

        // MARK: Checked tasks (Lumen)

        /// Lumen's strike over a task just checked (motion board `mo-strike`): the line crosses the words in 280 ms
        /// from the reading start (from the right in Arabic), then the styled strike takes over. At once with Reduce
        /// Motion and in e-ink mode, and when a checklist moved the item away.
        private func strikeCheckedTask(onLine line: Int) {
            guard InkMotion.lumenMode == .full, let textView else { return }
            let storage = textView.textStorage
            let ns = storage.string as NSString
            guard let done = model.spans.first(where: {
                $0.kind == .taskDone && MarkdownText.lineNumber(in: ns, at: $0.start) == line
            }) else { return }
            let words = MarkdownStyler.doneTaskWords(done.range, in: ns)
            guard words.length > 0,
                  let start = textView.position(from: textView.beginningOfDocument, offset: words.location),
                  let end = textView.position(from: start, offset: words.length),
                  let range = textView.textRange(from: start, to: end) else { return }
            let rects = textView.selectionRects(for: range).map(\.rect).filter { $0.width > 1 }
            guard !rects.isEmpty else { return }
            let rightToLeft = MarkdownStyler.startsRightToLeft(ns.substring(with: words))
            let color = theme.muted.cgColor
            // The styled strike waits under the drawn one, then shows when it has crossed.
            storage.addAttribute(.strikethroughColor, value: UIColor.clear, range: words)
            let layer = CAShapeLayer()
            let path = UIBezierPath()
            for rect in rects {
                let y = rect.minY + rect.height * 0.55
                path.move(to: CGPoint(x: rightToLeft ? rect.maxX : rect.minX, y: y))
                path.addLine(to: CGPoint(x: rightToLeft ? rect.minX : rect.maxX, y: y))
            }
            layer.path = path.cgPath
            layer.strokeColor = color
            layer.lineWidth = 1.5
            layer.lineCap = .round
            layer.fillColor = nil
            textView.layer.addSublayer(layer)
            CATransaction.begin()
            CATransaction.setCompletionBlock { [weak self, weak layer] in
                layer?.removeFromSuperlayer()
                guard let self, let storage = self.textView?.textStorage, NSMaxRange(words) <= storage.length else { return }
                storage.addAttribute(.strikethroughColor, value: self.theme.muted, range: words)
            }
            let animation = CABasicAnimation(keyPath: "strokeEnd")
            animation.fromValue = 0
            animation.toValue = 1
            animation.duration = LumenMarkdown.strikeDuration
            animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.8, 0.2, 1)
            layer.add(animation, forKey: "strike")
            CATransaction.commit()
        }

        // MARK: Links

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            true
        }

        // Save the position before UIKit focuses the line and reveals its markers.
        // A swipe still cancels the existing tap recognizer in the normal way.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard live, gestureRecognizer is UITapGestureRecognizer, let textView else { return true }
            cursorLineAtTouch = cursorLine
            offsetAtTouch = textView.closestPosition(to: touch.location(in: textView)).map {
                textView.offset(from: textView.beginningOfDocument, to: $0)
            }
            return true
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if !live { cursorLineAtTouch = textView?.isFirstResponder == true ? cursorLine : nil }
            return true
        }

        private func updateTaskAction() {
            guard let textView else { return }
            if installedTaskAction {
                textView.accessibilityCustomActions = nil
                installedTaskAction = false
            }
            guard live, let line = cursorLine, let box = taskBox(on: line, in: textView) else { return }
            installedTaskAction = true
            let title = box.checked ? KL.tr("Mark as not done") : KL.tr("Mark as done")
            textView.accessibilityCustomActions = [UIAccessibilityCustomAction(name: title) { [weak self] _ in
                guard let self, self.cursorLine == line, let view = self.textView,
                      let current = self.taskBox(on: line, in: view), current.checked == box.checked else { return false }
                self.toggleTask(at: line.location + current.localOffset, checks: !current.checked)
                return true
            }]
        }

        private func taskBox(on line: NSRange, in view: UITextView) -> LumenLiveParagraph.Box? {
            guard line.location < view.textStorage.length else { return nil }
            let decoration = view.textStorage.attribute(.lumenLiveParagraph, at: line.location, effectiveRange: nil)
            return (decoration as? LumenLiveParagraph)?.box
        }

        private func toggleTask(at offset: Int, checks: Bool) {
            guard let textView, !live || textView.markedTextRange == nil else { return }
            let line = MarkdownText.lineNumber(in: textView.textStorage.string as NSString, at: offset)
            model.toggleTask(line: line)
            syncAfterOwnEdit()
            if checks, let onTaskChecked {
                strikeCheckedTask(onLine: line)
                onTaskChecked()
            }
        }

        private func tappedTask(_ point: CGPoint, offset: Int, in view: UITextView) -> Bool {
            let line = MarkdownText.lineRange(in: view.textStorage.string as NSString, at: offset)
            guard let box = taskBox(on: line, in: view),
                  let manager = view.textLayoutManager, let content = manager.textContentManager,
                  let location = content.location(content.documentRange.location, offsetBy: line.location),
                  let fragment = manager.textLayoutFragment(for: location) as? RichLayoutFragment,
                  let rect = fragment.live?.boxRect(in: fragment) else { return false }
            let origin = fragment.layoutFragmentFrame.origin
            let hit = rect.offsetBy(dx: origin.x + view.textContainerInset.left, dy: origin.y + view.textContainerInset.top)
                .insetBy(dx: min(0, (rect.width - 44) / 2), dy: min(0, (rect.height - 44) / 2))
            guard hit.contains(point) else { return false }
            toggleTask(at: line.location + box.localOffset, checks: !box.checked)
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
            let current = textView.offset(from: textView.beginningOfDocument, to: position)
            let ns = textView.textStorage.string as NSString
            let offset = live ? min(offsetAtTouch ?? current, ns.length) : current
            if live {
                if tappedTask(point, offset: offset, in: textView) { return }
            } else if let box = model.spans.last(where: {
                ($0.kind == .taskOpen || $0.kind == .taskDone) && $0.start <= offset && offset <= min($0.end, $0.start + 3)
            }) {
                toggleTask(at: box.start, checks: box.kind == .taskOpen)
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

        var slashOpen: Bool { model.slashQuery != nil }

        func runCommand(_ command: MarkdownCommand) {
            switch command {
            case .undo: model.undo()
            case .redo: model.redo()
            case .bold: model.format(.bold)
            case .italic: model.format(.italic)
            case .link: model.format(.link)
            case .indent: model.indent(outdent: false)
            case .outdent: model.indent(outdent: true)
            case .slashUp:
                model.moveSlashSelection(by: -1)
                return
            case .slashDown:
                model.moveSlashSelection(by: 1)
                return
            case .slashClose:
                model.dismissSlash()
                return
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
    case slashUp, slashDown, slashClose
}

@MainActor
protocol MarkdownCommands: AnyObject {
    func runCommand(_ command: MarkdownCommand)
    /// The "/" popover is open: the arrow keys and Escape are its.
    var slashOpen: Bool { get }
}

/// A text view whose undo goes to the core, with the editor's keyboard
/// shortcuts (UI-18).
final class MarkdownUITextView: UITextView {
    weak var commands: MarkdownCommands?
    /// The rich block overlays (M6), kept on their lines while scrolling.
    var overlayHost: BlockOverlayHost?
    var inlineMathHost: InlineMathHost?
    var propertiesHost: PropertiesOverlayHost?
    private var aiObserver: NSObjectProtocol?

    /// Writing Tools only while AI features and their switch are on (AUD-22).
    override func didMoveToWindow() {
        super.didMoveToWindow()
        applyAIWritingTools()
        if aiObserver == nil {
            aiObserver = NotificationCenter.default.addObserver(forName: .aiStateChanged, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.applyAIWritingTools() }
            }
        }
    }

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
        var slash: [UIKeyCommand] = []
        if commands?.slashOpen == true {
            // The "/" popover (flow 3, M9): arrows choose, Escape closes.
            slash = [
                (UIKeyCommand.inputUpArrow, #selector(slashUpCommand)),
                (UIKeyCommand.inputDownArrow, #selector(slashDownCommand)),
                (UIKeyCommand.inputEscape, #selector(slashCloseCommand)),
            ].map { input, action in
                let command = UIKeyCommand(input: input, modifierFlags: [], action: action)
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }
        return slash + (super.keyCommands ?? []) + own
    }

    @objc private func slashUpCommand() { commands?.runCommand(.slashUp) }
    @objc private func slashDownCommand() { commands?.runCommand(.slashDown) }
    @objc private func slashCloseCommand() { commands?.runCommand(.slashClose) }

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
