// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The views that sit on the collapsed source of a rich block in live view
// (see RichBlockStyling.swift): a rendered formula (MD-13), a diagram with
// zoom and export (MD-14), highlighted code with line numbers, wrap and Copy
// (MD-15), columns as small editors side by side (MD-17), a database view
// (MD-19) and a handwriting block (MD-18). They are subviews of the text
// view, so they scroll with the text; `BlockOverlayHost.layout()` puts each
// one on the first line of its block.

@MainActor
protocol BlockOverlayHostDelegate: AnyObject {
    /// An overlay wants a different height; restyle so its line grows.
    func overlayHeightsChanged()
    /// Show the block's source with the cursor at `offset`.
    func overlayActivate(at offset: Int)
    /// A column editor changed its text (MD-17 step 4).
    func overlayReplace(range: NSRange, with text: String)
    func overlayToggleFold(blockStart: Int)
    func overlayToggleChecked()
    func overlayOpenPath(_ path: String)
    func overlayOpenBase(source: String)
}

/// What the overlay views need from the editor.
struct BlockOverlayContext {
    var theme: MarkdownTheme
    var dark: Bool
    var library: LibraryBackend
    var notePath: String
    var lineNumbers: Bool
    var wrap: Bool
    var tabWidth: Int
    var stackColumns: Bool
}

@MainActor
class BlockOverlayView: UIView {
    weak var host: BlockOverlayHost?
    var key = ""
    var block: MarkdownBlock?
    /// The block's index in the note's blocks, for `note.md#<index>` sources.
    var blockIndex = 0

    func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {}

    func desiredHeight(width: CGFloat) -> CGFloat { 80 }

    /// Taps that don't hit a control show the source.
    func installActivateTap() {
        let tap = UITapGestureRecognizer(target: self, action: #selector(activate))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)
    }

    @objc func activate() {
        guard let block else { return }
        host?.delegate?.overlayActivate(at: block.contentStart)
    }

    func heightMayHaveChanged() {
        host?.childChangedHeight(self)
    }

    var hostController: UIViewController? {
        sequence(first: self as UIResponder, next: { $0.next }).first { $0 is UIViewController } as? UIViewController
    }
}

@MainActor
final class BlockOverlayHost {
    weak var textView: UITextView?
    weak var delegate: BlockOverlayHostDelegate?
    private(set) var reserved: [String: CGFloat] = [:]
    private var views: [String: BlockOverlayView] = [:]
    private var placements: [(key: String, start: Int)] = []
    private var foldButtons: [Int: UIButton] = [:]
    /// Flashcard icons (LRN-03), by card id, with their line's start.
    private var cardButtons: [String: (start: Int, button: UIButton)] = [:]
    private var checkedButton: UIButton?
    private var checkedStart: Int?
    private var lastWidth: CGFloat = 0
    private var notifyPending = false

    var isEmpty: Bool { views.isEmpty }

    /// Brings the overlays in step with the blocks after a restyle.
    func update(blocks: [MarkdownBlock], keys: [String], activeIndex: Int?, mode: MarkdownMode, text: NSString,
                context: BlockOverlayContext, settings: RichBlockSettings, sourceOnly: Set<String>, checked: CheckedGroup?) {
        guard let textView else { return }
        var used = Set<String>()
        var newPlacements: [(String, Int)] = []
        var foldStarts = Set<Int>()
        let width = overlayWidth(textView)
        if mode == .live {
            for (index, block) in blocks.enumerated() {
                let key = keys[index]
                if block.kind == .callout, block.fold != 0, index != activeIndex {
                    foldStarts.insert(block.start)
                    continue
                }
                guard index != activeIndex, RichBlockStyler.usesOverlay(block, settings: settings), !sourceOnly.contains(key) else { continue }
                let view = overlay(for: key, kind: block.kind)
                view.block = block
                view.blockIndex = index
                let content = NSIntersectionRange(block.contentRange, NSRange(location: 0, length: text.length))
                view.configure(block: block, source: text.substring(with: content), context: context)
                reserved[key] = view.desiredHeight(width: width)
                used.insert(key)
                newPlacements.append((key, block.start))
            }
        }
        for (key, view) in views where !used.contains(key) {
            view.removeFromSuperview()
            views[key] = nil
            reserved[key] = nil
        }
        placements = newPlacements.map { (key: $0.0, start: $0.1) }

        for (start, button) in foldButtons where !foldStarts.contains(start) {
            button.removeFromSuperview()
            foldButtons[start] = nil
        }
        for start in foldStarts where foldButtons[start] == nil {
            let button = UIButton(type: .system) // ink-native: a UIKit button over the text view; the block overlays are UIKit, with no SwiftUI there
            button.accessibilityLabel = KL.tr("Fold or unfold")
            button.addAction(UIAction { [weak self] _ in self?.delegate?.overlayToggleFold(blockStart: start) }, for: .touchUpInside)
            textView.addSubview(button)
            foldButtons[start] = button
        }

        checkedStart = mode == .live ? checked?.range.location : nil
        if checkedStart != nil, checkedButton == nil {
            let button = UIButton(type: .system) // ink-native: a UIKit button over the text view; the block overlays are UIKit, with no SwiftUI there
            button.accessibilityLabel = KL.tr("Show or hide checked items")
            button.addAction(UIAction { [weak self] _ in self?.delegate?.overlayToggleChecked() }, for: .touchUpInside)
            textView.addSubview(button)
            checkedButton = button
        } else if checkedStart == nil {
            checkedButton?.removeFromSuperview()
            checkedButton = nil
        }
        textView.setNeedsLayout()
    }

    private func overlay(for key: String, kind: MarkdownBlockKind) -> BlockOverlayView {
        if let view = views[key] { return view }
        let view: BlockOverlayView
        switch kind {
        case .math: view = MathOverlayView()
        case .mermaid: view = DiagramOverlayView()
        case .columns: view = ColumnsOverlayView()
        case .base: view = BaseOverlayView()
        case .inkBlock: view = InkOverlayView()
        default: view = CodeOverlayView()
        }
        view.key = key
        view.host = self
        views[key] = view
        textView?.addSubview(view)
        return view
    }

    func childChangedHeight(_ view: BlockOverlayView) {
        guard let textView else { return }
        let height = view.desiredHeight(width: overlayWidth(textView))
        guard abs((reserved[view.key] ?? 0) - height) > 0.5 else { return }
        reserved[view.key] = height
        scheduleNotify()
    }

    private func scheduleNotify() {
        guard !notifyPending else { return }
        notifyPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notifyPending = false
            self.delegate?.overlayHeightsChanged()
        }
    }

    func overlayWidth(_ textView: UITextView) -> CGFloat {
        let inset = textView.textContainerInset
        return max(120, textView.bounds.width - inset.left - inset.right - 2 * textView.textContainer.lineFragmentPadding)
    }

    /// Shows a small card icon at the end of the first line of each flashcard;
    /// its menu tells the deck and any problem with the card.
    func updateCards(_ cards: [(start: Int, mark: CardMarkEntry)]) {
        guard let textView else { return }
        let ids = Set(cards.map(\.mark.id))
        for (id, entry) in cardButtons where !ids.contains(id) {
            entry.button.removeFromSuperview()
            cardButtons[id] = nil
        }
        for card in cards {
            let button = cardButtons[card.mark.id]?.button ?? {
                let b = UIButton(type: .system) // ink-native: a UIKit button over the text view; the block overlays are UIKit, with no SwiftUI there
                b.showsMenuAsPrimaryAction = true
                textView.addSubview(b)
                return b
            }()
            let warning = card.mark.warning != nil
            button.setImage(UIImage(systemName: warning ? "exclamationmark.triangle" : "rectangle.on.rectangle"), for: .normal)
            button.tintColor = warning ? .systemOrange : .tertiaryLabel
            let deck = card.mark.deck.replacingOccurrences(of: "/", with: " / ")
            var lines = [SL.tr("Deck: \(deck)"), SL.tr("\(card.mark.sides) cards")]
            switch card.mark.warning {
            case "no-answer": lines.append(SL.tr("This card has no answer and is not scheduled."))
            case "duplicate": lines.append(SL.tr("The same card is in this deck twice."))
            default: break
            }
            button.menu = UIMenu(title: lines.joined(separator: "\n"), children: [])
            button.accessibilityLabel = SL.tr("Flashcard") + ", " + lines.joined(separator: ", ")
            cardButtons[card.mark.id] = (card.start, button)
        }
        textView.setNeedsLayout()
    }

    /// True when `point` (in text view coordinates) is on an overlay or one of its buttons.
    func contains(_ point: CGPoint) -> Bool {
        views.values.contains { !$0.isHidden && $0.frame.contains(point) }
            || foldButtons.values.contains { $0.frame.contains(point) }
            || cardButtons.values.contains { $0.button.frame.contains(point) }
            || (checkedButton?.frame.contains(point) ?? false)
    }

    /// Puts every overlay on its block's first line. Called from the text
    /// view's `layoutSubviews`, so it follows scrolling and rotation.
    func layout() {
        guard let textView, let layoutManager = textView.textLayoutManager,
              let content = layoutManager.textContentManager else { return }
        let inset = textView.textContainerInset
        let padding = textView.textContainer.lineFragmentPadding
        let width = overlayWidth(textView)
        if abs(width - lastWidth) > 0.5 {
            lastWidth = width
            var changed = false
            for (key, view) in views {
                let height = view.desiredHeight(width: width)
                if abs((reserved[key] ?? 0) - height) > 0.5 { reserved[key] = height; changed = true }
            }
            if changed { scheduleNotify() }
        }

        func lineFrame(at offset: Int) -> CGRect? {
            guard let location = content.location(content.documentRange.location, offsetBy: offset),
                  let fragment = layoutManager.textLayoutFragment(for: location),
                  // A fragment TextKit hasn't laid out yet (off screen) has
                  // no real position; its overlay waits until it has one.
                  fragment.state == .layoutAvailable else { return nil }
            let frame = fragment.layoutFragmentFrame
            let line = fragment.textLineFragments.first?.typographicBounds ?? CGRect(origin: .zero, size: frame.size)
            return CGRect(x: inset.left + padding, y: frame.minY + line.minY + inset.top, width: width, height: line.height)
        }

        for placement in placements {
            guard let view = views[placement.key] else { continue }
            guard let line = lineFrame(at: placement.start) else {
                view.isHidden = true
                continue
            }
            let height = reserved[placement.key] ?? line.height
            let frame = CGRect(x: line.minX, y: line.minY, width: width, height: height)
            if view.frame != frame { view.frame = frame }
            view.isHidden = false
        }
        let rtl = textView.effectiveUserInterfaceLayoutDirection == .rightToLeft
        for (start, button) in foldButtons {
            guard let line = lineFrame(at: start) else { button.isHidden = true; continue }
            button.isHidden = false
            button.frame = CGRect(x: rtl ? line.minX : line.maxX - 44, y: line.minY, width: 44, height: max(28, line.height))
        }
        for (_, entry) in cardButtons {
            guard let line = lineFrame(at: entry.start) else { entry.button.isHidden = true; continue }
            entry.button.isHidden = false
            entry.button.frame = CGRect(x: rtl ? line.minX - 4 : line.maxX - 24, y: line.minY, width: 28, height: max(24, line.height))
        }
        if let start = checkedStart, let button = checkedButton, let line = lineFrame(at: start) {
            button.frame = CGRect(x: line.minX, y: line.minY - RichDecoration.checkedHeaderHeight, width: line.width,
                                  height: RichDecoration.checkedHeaderHeight)
        }
    }

    func removeAll() {
        views.values.forEach { $0.removeFromSuperview() }
        views = [:]
        reserved = [:]
        placements = []
        foldButtons.values.forEach { $0.removeFromSuperview() }
        foldButtons = [:]
        checkedButton?.removeFromSuperview()
        checkedButton = nil
        cardButtons.values.forEach { $0.button.removeFromSuperview() }
        cardButtons = [:]
    }
}

// MARK: - Inline formulas

/// Draws the inline `$...$` formulas of live view (MD-13) as pictures on the
/// room the styler left for them. The source stays in the text under the
/// picture; the pictures don't take touches, so a tap puts the cursor in the
/// formula and the styler shows its source again.
@MainActor
final class InlineMathHost {
    weak var textView: UITextView?
    /// Called when a rendered size differs from the room the styler left.
    var onSizesChanged: (() -> Void)?
    private(set) var sizes: [String: CGSize] = [:]
    private(set) var failed: Set<String> = []
    private var images: [String: UIImage] = [:]
    private var pending: Set<String> = []
    private var placements: [InlineMathPlacement] = []
    private var views: [UIImageView] = []
    private var themeKey = ""
    private var notifyPending = false

    func update(_ placements: [InlineMathPlacement], context: BlockOverlayContext) {
        let theme = context.theme
        let key = "\(context.dark)|\(theme.scale)|\(theme.text.description)"
        if key != themeKey {
            // A theme change draws every formula again in the new text color.
            themeKey = key
            images = [:]
            pending = []
        }
        self.placements = placements
        let fontSize = Tokens.TypeSize.mdBody * theme.scale
        let maxHeight = theme.lineHeight(.live, arabic: false)
        for formula in Set(placements.map(\.formula)) where images[formula] == nil && !pending.contains(formula) {
            pending.insert(formula)
            let library = context.library
            let dark = context.dark
            let color = theme.text
            Task { [weak self] in
                let renderKey = RenderKey.make(kind: "math", source: formula, display: false, dark: dark, library: library)
                let output = await RenderCache.output(kind: "math", source: formula, display: false, dark: dark, library: library, key: renderKey)
                var image: UIImage?
                if output.isValid {
                    image = await RenderService.shared.mathImage(html: output.markup, fontSize: fontSize, color: color, display: false, key: renderKey)
                }
                guard let self, key == self.themeKey else { return }
                self.pending.remove(formula)
                guard let image, image.size.width > 0, image.size.height > 0 else {
                    // KaTeX's error: the source shows instead.
                    if self.failed.insert(formula).inserted { self.scheduleNotify() }
                    return
                }
                self.failed.remove(formula)
                self.images[formula] = image
                let fit = min(1, maxHeight / image.size.height)
                let size = CGSize(width: ceil(image.size.width * fit), height: image.size.height * fit)
                if let old = self.sizes[formula], abs(old.width - size.width) <= 0.5 {
                    self.sizes[formula] = size
                    self.textView?.setNeedsLayout()
                } else {
                    self.sizes[formula] = size
                    self.scheduleNotify()
                }
            }
        }
        textView?.setNeedsLayout()
    }

    private func scheduleNotify() {
        guard !notifyPending else { return }
        notifyPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.notifyPending = false
            self.onSizesChanged?()
        }
    }

    /// Puts each picture on its formula's line. Called from the text view's `layoutSubviews`.
    func layout() {
        guard let textView, let layoutManager = textView.textLayoutManager,
              let content = layoutManager.textContentManager else { return }
        let inset = textView.textContainerInset
        var used = 0
        for placement in placements {
            guard let image = images[placement.formula], let size = sizes[placement.formula],
                  let location = content.location(content.documentRange.location, offsetBy: placement.range.location),
                  let fragment = layoutManager.textLayoutFragment(for: location),
                  fragment.state == .layoutAvailable else { continue }
            let paragraphStart = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location)
            let local = placement.range.location - paragraphStart
            guard let line = fragment.textLineFragments.first(where: { NSLocationInRange(local, $0.characterRange) })
                ?? fragment.textLineFragments.last else { continue }
            let frame = fragment.layoutFragmentFrame
            let bounds = line.typographicBounds
            let x = frame.minX + bounds.minX + line.locationForCharacter(at: local).x + inset.left
            let y = frame.minY + bounds.minY + inset.top + (bounds.height - size.height) / 2
            let view: UIImageView
            if used < views.count {
                view = views[used]
            } else {
                view = UIImageView()
                view.contentMode = .scaleAspectFit
                view.isUserInteractionEnabled = false
                // Formulas are always left to right (MD-13).
                view.semanticContentAttribute = .forceLeftToRight
                // VoiceOver reads the source text underneath.
                view.isAccessibilityElement = false
                textView.addSubview(view)
                views.append(view)
            }
            used += 1
            if view.image !== image { view.image = image }
            let rect = CGRect(x: x, y: y, width: size.width, height: size.height)
            if view.frame != rect { view.frame = rect }
            view.isHidden = false
        }
        for view in views.dropFirst(used) { view.isHidden = true; view.image = nil }
    }

    func removeAll() {
        views.forEach { $0.removeFromSuperview() }
        views = []
        placements = []
    }
}

// MARK: - Formula

final class MathOverlayView: BlockOverlayView {
    private let imageView = UIImageView()
    private let errorLabel = UILabel()
    private var source: String?
    private var renderedDark: Bool?
    private var renderTask: Task<Void, Never>?
    private var hasError = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.numberOfLines = 2
        errorLabel.isHidden = true
        addSubview(errorLabel)
        // Formulas are always left to right (MD-13).
        semanticContentAttribute = .forceLeftToRight
        isAccessibilityElement = true
        accessibilityTraits = .image
        installActivateTap()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        errorLabel.textColor = context.theme.danger
        accessibilityLabel = KL.tr("Formula") + ": " + source
        // A theme change draws the formula again in the new text color.
        guard source != self.source || context.dark != renderedDark else { return }
        self.source = source
        renderedDark = context.dark
        renderTask?.cancel()
        let library = context.library
        let dark = context.dark
        let color = context.theme.text
        let size = 20 * context.theme.scale
        renderTask = Task { [weak self] in
            let key = RenderKey.make(kind: "math", source: source, display: true, dark: dark, library: library)
            let output = await RenderCache.output(kind: "math", source: source, display: true, dark: dark, library: library, key: key)
            guard !Task.isCancelled, let self else { return }
            if output.isValid {
                let image = await RenderService.shared.mathImage(html: output.markup, fontSize: size, color: color, display: true, key: key)
                guard !Task.isCancelled else { return }
                self.hasError = false
                self.imageView.alpha = 1
                if let image { self.imageView.image = image }
                self.errorLabel.isHidden = true
            } else {
                // The last valid formula stays, grayed, with the error under it (MD-13).
                self.hasError = true
                self.imageView.alpha = 0.4
                self.errorLabel.text = output.error
                self.errorLabel.isHidden = false
            }
            self.setNeedsLayout()
            self.heightMayHaveChanged()
        }
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        let imageHeight = imageView.image.map { fitted($0.size, width: width).height } ?? 32
        return imageHeight + 16 + (hasError ? 40 : 0)
    }

    private func fitted(_ size: CGSize, width: CGFloat) -> CGSize {
        guard size.width > width, size.width > 0 else { return size }
        return CGSize(width: width, height: size.height * width / size.width)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let size = imageView.image.map { fitted($0.size, width: bounds.width) } ?? CGSize(width: bounds.width, height: 32)
        imageView.frame = CGRect(x: (bounds.width - size.width) / 2, y: 8, width: size.width, height: size.height)
        errorLabel.frame = CGRect(x: 0, y: imageView.frame.maxY + 4, width: bounds.width, height: 36)
    }
}

// MARK: - Diagram

final class DiagramOverlayView: BlockOverlayView, UIScrollViewDelegate, UIContextMenuInteractionDelegate {
    private let scroll = UIScrollView()
    private let imageView = UIImageView()
    private let errorLabel = UILabel()
    private let spinner = UIActivityIndicatorView(style: .medium)
    private var source: String?
    private var renderedDark: Bool?
    private var svg: String?
    private var renderTask: Task<Void, Never>?
    private var hasError = false
    private var renderWidth: CGFloat = 0
    private var context: BlockOverlayContext?

    static let maxHeight: CGFloat = 560

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.minimumZoomScale = 1
        scroll.maximumZoomScale = 4
        scroll.delegate = self
        scroll.showsHorizontalScrollIndicator = false
        scroll.showsVerticalScrollIndicator = false
        addSubview(scroll)
        imageView.contentMode = .scaleAspectFit
        scroll.addSubview(imageView)
        errorLabel.font = .preferredFont(forTextStyle: .footnote)
        errorLabel.numberOfLines = 3
        errorLabel.isHidden = true
        addSubview(errorLabel)
        spinner.hidesWhenStopped = true
        addSubview(spinner)
        layer.cornerRadius = Tokens.Radius.m
        layer.borderWidth = 1
        isAccessibilityElement = true
        accessibilityTraits = .image

        let double = UITapGestureRecognizer(target: self, action: #selector(openFullScreen))
        double.numberOfTapsRequired = 2
        addGestureRecognizer(double)
        let single = UITapGestureRecognizer(target: self, action: #selector(activate))
        single.require(toFail: double)
        addGestureRecognizer(single)
        addInteraction(UIContextMenuInteraction(delegate: self))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        self.context = context
        layer.borderColor = context.theme.faded.cgColor
        errorLabel.textColor = context.theme.danger
        accessibilityLabel = Self.accessibilityText(source)
        let width = host?.textView.map { host?.overlayWidth($0) ?? 600 } ?? 600
        guard source != self.source || abs(width - renderWidth) > 1 || context.dark != renderedDark else { return }
        self.source = source
        renderedDark = context.dark
        renderWidth = width
        renderTask?.cancel()
        let library = context.library
        let dark = context.dark
        spinner.startAnimating()
        renderTask = Task { [weak self] in
            // Re-rendered 300 ms after the last change (MD-14 step 2).
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let key = RenderKey.make(kind: "mermaid", source: source, display: true, dark: dark, library: library)
            let output = await RenderCache.output(kind: "mermaid", source: source, display: true, dark: dark, library: library, key: key)
            guard !Task.isCancelled, let self else { return }
            if output.isValid {
                let image = await RenderService.shared.diagramImage(svg: output.markup, width: width - 16, key: key)
                guard !Task.isCancelled else { return }
                self.svg = output.markup
                self.hasError = false
                self.imageView.alpha = 1
                if let image { self.imageView.image = image }
                self.errorLabel.isHidden = true
            } else {
                // Mermaid's error under the last valid diagram, grayed out.
                self.hasError = true
                self.imageView.alpha = 0.35
                self.errorLabel.text = output.error
                self.errorLabel.isHidden = false
            }
            self.spinner.stopAnimating()
            self.scroll.zoomScale = 1
            self.setNeedsLayout()
            self.heightMayHaveChanged()
        }
    }

    /// The diagram's `accTitle`, `accDescr` or `title`, else "Mermaid diagram" and its type (MD-14).
    static func accessibilityText(_ source: String) -> String {
        var title: String?
        var description: String?
        var type: String?
        for raw in source.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("%%") { continue }
            if type == nil { type = line.split(separator: " ").first.map(String.init) }
            if line.hasPrefix("accTitle:") { title = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces) }
            if line.hasPrefix("accDescr:") { description = String(line.dropFirst(9)).trimmingCharacters(in: .whitespaces) }
            if title == nil, line.hasPrefix("title ") { title = String(line.dropFirst(6)) }
        }
        if let title { return [title, description].compactMap { $0 }.joined(separator: ". ") }
        return KL.tr("Mermaid diagram") + (type.map { ", " + $0 } ?? "")
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        let imageHeight = imageView.image.map { image -> CGFloat in
            let fit = image.size.width > width - 16 ? (width - 16) / image.size.width : 1
            return image.size.height * fit
        } ?? 160
        return min(Self.maxHeight, imageHeight) + 16 + (hasError ? 52 : 0)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let errorHeight: CGFloat = hasError ? 52 : 0
        scroll.frame = CGRect(x: 8, y: 8, width: bounds.width - 16, height: bounds.height - 16 - errorHeight)
        if scroll.zoomScale == 1 {
            imageView.frame = CGRect(origin: .zero, size: scroll.bounds.size)
            scroll.contentSize = scroll.bounds.size
        }
        errorLabel.frame = CGRect(x: 12, y: bounds.height - errorHeight, width: bounds.width - 24, height: errorHeight)
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func openFullScreen() {
        guard let image = imageView.image, let controller = hostController else { return }
        let viewer = UIHostingController(rootView: DiagramViewer(image: image, svg: svg, title: accessibilityLabel ?? ""))
        viewer.modalPresentationStyle = .fullScreen
        controller.present(viewer, animated: true)
    }

    // Export as SVG or PNG from the context menu (MD-14 step 6).
    func contextMenuInteraction(_ interaction: UIContextMenuInteraction, configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
        UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self else { return nil }
            var actions: [UIMenuElement] = []
            if let svg = self.svg {
                actions.append(UIAction(title: KL.tr("Export as SVG"), image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                    self?.share(DiagramExport.file(svg: svg))
                })
            }
            if let image = self.imageView.image {
                actions.append(UIAction(title: KL.tr("Export as PNG"), image: UIImage(systemName: "photo")) { [weak self] _ in
                    self?.share(DiagramExport.file(png: image))
                })
            }
            actions.append(UIAction(title: KL.tr("Edit source"), image: UIImage(systemName: "chevron.left.forwardslash.chevron.right")) { [weak self] _ in
                self?.activate()
            })
            return UIMenu(children: actions)
        }
    }

    private func share(_ url: URL?) {
        guard let url, let controller = hostController else { return }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        sheet.popoverPresentationController?.sourceView = self
        sheet.popoverPresentationController?.sourceRect = bounds
        controller.present(sheet, animated: true)
    }
}

/// Files for exporting a diagram.
enum DiagramExport {
    static func file(svg: String) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(KL.tr("Diagram") + ".svg")
        return (try? Data(svg.utf8).write(to: url)) != nil ? url : nil
    }

    static func file(png image: UIImage) -> URL? {
        guard let data = image.pngData() else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(KL.tr("Diagram") + ".png")
        return (try? data.write(to: url)) != nil ? url : nil
    }
}

/// A diagram full screen with pinch to zoom (MD-14 step 5).
struct DiagramViewer: View {
    let image: UIImage
    let svg: String?
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                ScrollView([.horizontal, .vertical]) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: proxy.size.width * scale)
                        .accessibilityLabel(Text(verbatim: title))
                }
                .gesture(
                    MagnifyGesture()
                        .onChanged { value in scale = min(6, max(1, lastScale * value.magnification)) }
                        .onEnded { _ in lastScale = scale }
                )
            }
            .background(Color(uiColor: .systemBackground))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton { dismiss() } label: { Text(k: "Done") }
                }
                if let svg, let url = DiagramExport.file(svg: svg) {
                    ToolbarItem(placement: .primaryAction) {
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Code

final class CodeOverlayView: BlockOverlayView {
    private let header = UILabel()
    private let copyButton = UIButton(type: .system) // ink-native: a UIKit button over the text view; the block overlays are UIKit, with no SwiftUI there
    private let numbers = UILabel()
    private let scroll = UIScrollView()
    private let code = UILabel()
    private let hint = UILabel()
    // Flow 3 kept rows: Block options, and Make a base instead under a Dataview query.
    private let optionsButton = UIButton(type: .system) // ink-native: a UIKit menu button over the text view, as Copy
    private let baseButton = UIButton(type: .system) // ink-native: a UIKit button over the text view, as Copy
    private var library: LibraryBackend?
    private var notePath = ""
    private var source = ""
    private var lang = ""
    private var settings: (numbers: Bool, wrap: Bool) = (false, false)
    private var lineHeight: CGFloat = 22
    private var isDataview = false
    private var styleKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        layer.cornerRadius = Tokens.Radius.m
        // Code is always left to right (MD-15).
        semanticContentAttribute = .forceLeftToRight
        header.font = .systemFont(ofSize: 12, weight: .semibold)
        addSubview(header)
        copyButton.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        copyButton.setImage(UIImage(systemName: "doc.on.doc"), for: .normal)
        // A tap recognizer of its own that the text view's taps wait for:
        // otherwise they move the cursor into the block and swap the overlay
        // for its source before the button sees the touch end.
        copyButton.addAction(UIAction { [weak self] _ in self?.copyCode() }, for: .primaryActionTriggered)
        let copyTap = UITapGestureRecognizer(target: self, action: #selector(copyTapped))
        copyTap.delegate = OverlayControlTap.shared
        copyButton.addGestureRecognizer(copyTap)
        copyButton.accessibilityLabel = KL.tr("Copy code")
        addSubview(copyButton)
        optionsButton.setImage(UIImage(systemName: "ellipsis.circle"), for: .normal)
        optionsButton.showsMenuAsPrimaryAction = true
        optionsButton.menu = UIMenu(children: [UIDeferredMenuElement.uncached { [weak self] completion in
            completion(self?.optionsMenu() ?? [])
        }])
        optionsButton.accessibilityLabel = KeptMarkdownL10n.tr("Block options")
        optionsButton.accessibilityIdentifier = "code.options"
        // The text view's taps wait for the button, so they don't move the cursor into the block first.
        let optionsTap = UITapGestureRecognizer(target: nil, action: nil)
        optionsTap.delegate = OverlayControlTap.shared
        optionsTap.cancelsTouchesInView = false
        optionsButton.addGestureRecognizer(optionsTap)
        addSubview(optionsButton)
        baseButton.setTitle(KeptMarkdownL10n.tr("Make a base instead"), for: .normal)
        baseButton.titleLabel?.font = .preferredFont(forTextStyle: .subheadline)
        baseButton.contentHorizontalAlignment = .leading
        baseButton.addAction(UIAction { [weak self] _ in self?.makeBase() }, for: .primaryActionTriggered)
        let baseTap = UITapGestureRecognizer(target: self, action: #selector(baseTapped))
        baseTap.delegate = OverlayControlTap.shared
        baseButton.addGestureRecognizer(baseTap)
        baseButton.accessibilityIdentifier = "code.makeBase"
        addSubview(baseButton)
        numbers.numberOfLines = 0
        numbers.textAlignment = .right
        addSubview(numbers)
        scroll.showsHorizontalScrollIndicator = true
        scroll.alwaysBounceHorizontal = false
        addSubview(scroll)
        code.numberOfLines = 0
        scroll.addSubview(code)
        hint.numberOfLines = 0
        hint.font = .preferredFont(forTextStyle: .footnote)
        addSubview(hint)
        installActivateTap()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        let key = "\(source.hashValue)|\(block.info)|\(context.dark)|\(context.lineNumbers)|\(context.wrap)|\(context.tabWidth)|\(context.theme.scale)"
        backgroundColor = context.theme.sunken
        header.textColor = context.theme.muted
        copyButton.tintColor = context.theme.muted
        optionsButton.tintColor = context.theme.muted
        baseButton.tintColor = context.theme.accent
        library = context.library
        notePath = context.notePath
        numbers.textColor = context.theme.muted
        hint.textColor = context.theme.muted
        guard key != styleKey else { return }
        styleKey = key
        self.source = source
        lang = block.info
        isDataview = block.kind == .dataview
        settings = (context.lineNumbers, context.wrap)
        header.text = lang.isEmpty ? KL.tr("Code") : lang
        hint.text = isDataview ? KeptMarkdownL10n.tr("Dataview queries are kept as text. For a live table of notes, use a base.") : nil
        hint.isHidden = !isDataview
        baseButton.isHidden = !isDataview || DataviewBase.text(fromQuery: source) == nil

        let font = context.theme.mono(Tokens.TypeSize.code)
        lineHeight = Tokens.LineHeight.code * context.theme.scale
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = lineHeight
        paragraph.maximumLineHeight = lineHeight
        paragraph.baseWritingDirection = .leftToRight
        paragraph.lineBreakMode = context.wrap ? .byCharWrapping : .byClipping
        let shown = source.replacingOccurrences(of: "\t", with: String(repeating: " ", count: context.tabWidth))
        let attributed = NSMutableAttributedString(string: shown, attributes: [
            .font: font, .foregroundColor: context.theme.text, .paragraphStyle: paragraph,
        ])
        // Highlight the original text; the tab expansion shifts offsets, so only without tabs.
        if !source.contains("\t") {
            let length = (shown as NSString).length
            for span in CodeHighlightCache.spans(lang: lang, code: source, dark: context.dark) {
                let range = NSIntersectionRange(NSRange(location: span.start, length: span.end - span.start), NSRange(location: 0, length: length))
                guard range.length > 0, let color = UIColor(inkHex: span.color) else { continue }
                attributed.addAttribute(.foregroundColor, value: color, range: range)
                if span.bold { attributed.addAttribute(.font, value: context.theme.mono(Tokens.TypeSize.code, weight: .semibold), range: range) }
            }
        }
        code.attributedText = attributed
        numbers.isHidden = !context.lineNumbers
        accessibilityLabel = (lang.isEmpty ? KL.tr("Code") : lang) + ", " + KL.tr("\(lineCount) lines")
        setNeedsLayout()
    }

    private var lineCount: Int { source.isEmpty ? 1 : source.components(separatedBy: "\n").count }

    private var numbersWidth: CGFloat { settings.numbers ? CGFloat(String(lineCount).count) * 9 + 14 : 0 }

    private func codeSize(width: CGFloat) -> CGSize {
        guard let text = code.attributedText else { return .zero }
        let limit = settings.wrap ? width : .greatestFiniteMagnitude
        let rect = text.boundingRect(with: CGSize(width: limit, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin], context: nil)
        return CGSize(width: ceil(rect.width) + 4, height: max(lineHeight, ceil(rect.height)))
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        let inner = width - 24 - numbersWidth
        return 30 + codeSize(width: inner).height + 14 + (isDataview ? 80 : 0) + (settings.wrap ? 0 : 8)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        header.frame = CGRect(x: 12, y: 6, width: bounds.width - 100, height: 20)
        copyButton.frame = CGRect(x: bounds.width - 44, y: 0, width: 40, height: 32)
        optionsButton.frame = CGRect(x: bounds.width - 88, y: 0, width: 44, height: 32)
        let top: CGFloat = 30
        let inner = bounds.width - 24 - numbersWidth
        let size = codeSize(width: inner)
        let hintHeight: CGFloat = isDataview ? 80 : 0
        let height = bounds.height - top - 8 - hintHeight
        scroll.frame = CGRect(x: 12 + numbersWidth, y: top, width: inner, height: height)
        code.frame = CGRect(x: 0, y: 0, width: settings.wrap ? inner : max(inner, size.width), height: size.height)
        scroll.contentSize = code.frame.size
        if settings.numbers {
            numbers.attributedText = lineNumbers(width: inner)
            numbers.frame = CGRect(x: 4, y: top, width: numbersWidth - 6, height: height)
        }
        hint.frame = CGRect(x: 12, y: bounds.height - hintHeight - 4, width: bounds.width - 24, height: 40)
        baseButton.frame = CGRect(x: 12, y: bounds.height - 44, width: bounds.width - 24, height: 44)
    }

    /// One number per line of code; with wrapping, a line's number gets the
    /// height of all its wrapped rows.
    private func lineNumbers(width: CGFloat) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let font = UIFont.monospacedDigitSystemFont(ofSize: Tokens.TypeSize.caption, weight: .regular)
        let codeFont = (code.attributedText?.attribute(.font, at: 0, effectiveRange: nil) as? UIFont) ?? font
        for (index, line) in source.components(separatedBy: "\n").enumerated() {
            var height = lineHeight
            if settings.wrap, !line.isEmpty {
                let rect = (line as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                           options: [.usesLineFragmentOrigin], attributes: [.font: codeFont], context: nil)
                height = max(lineHeight, ceil(rect.height / codeFont.lineHeight) * lineHeight)
            }
            let style = NSMutableParagraphStyle()
            style.minimumLineHeight = lineHeight
            style.maximumLineHeight = lineHeight
            style.paragraphSpacing = height - lineHeight
            style.alignment = .right
            result.append(NSAttributedString(string: "\(index + 1)\n", attributes: [.font: font, .paragraphStyle: style]))
        }
        return result
    }

    /// Exactly the code, without line numbers (MD-15).
    @objc private func copyTapped() { copyCode() }

    @objc private func baseTapped() { makeBase() }

    /// Block options: Copy code, and for a Dataview query, Make a base instead.
    private func optionsMenu() -> [UIMenuElement] {
        var items: [UIMenuElement] = [UIAction(title: KL.tr("Copy code"), image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
            self?.copyCode()
        }]
        if isDataview, DataviewBase.text(fromQuery: source) != nil {
            items.append(UIAction(title: KeptMarkdownL10n.tr("Make a base instead"), image: UIImage(systemName: "tablecells")) { [weak self] _ in
                self?.makeBase()
            })
        }
        return items
    }

    /// The query as a base next to the note, and an embed of it where the block was.
    private func makeBase() {
        guard let library, let knowledge = library.knowledge, let block, let text = DataviewBase.text(fromQuery: source) else { return }
        let parent = LibraryPath.parent(notePath)
        let name = LibraryPath.stem(notePath)
        do {
            let entry = try knowledge.newBase(in: parent, name: name, scope: parent)
            let base = try library.openNote(entry.path)
            try base.setText(text)
            try base.save()
            host?.delegate?.overlayReplace(range: NSRange(location: block.start, length: block.end - block.start),
                                           with: "![[\(LibraryPath.lastComponent(entry.path))]]")
            UIAccessibility.post(notification: .announcement, argument: KeptMarkdownL10n.tr("Made a base"))
        } catch {
            ToastCenter.post(error.userMessage)
        }
    }

    private func copyCode() {
        UIPasteboard.general.string = source
        copyButton.setImage(UIImage(systemName: "checkmark"), for: .normal)
        UIAccessibility.post(notification: .announcement, argument: KL.tr("Copied"))
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyButton.setImage(UIImage(systemName: "doc.on.doc"), for: .normal)
        }
    }
}

// MARK: - Columns

final class ColumnsOverlayView: BlockOverlayView, UITextViewDelegate {
    private var editors: [UITextView] = []
    private var dividers: [UIView] = []
    private let sourceButton = UIButton(type: .system) // ink-native: a UIKit button over the text view; the block overlays are UIKit, with no SwiftUI there
    private var columns: [MarkdownColumn] = []
    private var stacked = false
    private var rightToLeft = false
    private var theme: MarkdownTheme?
    private var stackSetting = true

    override init(frame: CGRect) {
        super.init(frame: frame)
        sourceButton.setImage(UIImage(systemName: "chevron.left.forwardslash.chevron.right"), for: .normal)
        sourceButton.accessibilityLabel = KL.tr("Edit source")
        sourceButton.addAction(UIAction { [weak self] _ in self?.activate() }, for: .touchUpInside)
        addSubview(sourceButton)
        layer.cornerRadius = Tokens.Radius.m
        layer.borderWidth = 1
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        theme = context.theme
        stackSetting = context.stackColumns
        layer.borderColor = context.theme.faded.cgColor
        sourceButton.tintColor = context.theme.muted
        columns = block.columns
        while editors.count < columns.count {
            let editor = UITextView()
            editor.isScrollEnabled = false
            editor.backgroundColor = .clear
            editor.delegate = self
            editor.textContainerInset = UIEdgeInsets(top: 4, left: 2, bottom: 4, right: 2)
            // AUD-22: Writing Tools only while AI is on, in columns too.
            editor.followAIWritingTools()
            editor.accessibilityLabel = String(format: KL.tr("Column %lld"), editors.count + 1)
            addSubview(editor)
            editors.append(editor)
            let divider = UIView()
            addSubview(divider)
            dividers.append(divider)
        }
        while editors.count > columns.count {
            editors.removeLast().removeFromSuperview()
            dividers.removeLast().removeFromSuperview()
        }
        let note = host?.textView?.text as NSString?
        var anyRTL = false
        for (index, column) in columns.enumerated() {
            let editor = editors[index]
            let text = note.map { $0.substring(with: NSIntersectionRange(column.range, NSRange(location: 0, length: $0.length))) } ?? ""
            anyRTL = anyRTL || (index == 0 && MarkdownStyler.startsRightToLeft(text))
            // Keep the cursor while typing: only replace text that changed elsewhere.
            if editor.text != text {
                editor.text = text
            }
            editor.font = context.theme.serif(Tokens.TypeSize.mdBody, weight: .regular)
            editor.textColor = context.theme.text
            editor.tintColor = context.theme.accent
            editor.textAlignment = .natural
            dividers[index].backgroundColor = context.theme.faded
        }
        rightToLeft = anyRTL
        setNeedsLayout()
    }

    private func isStacked(_ width: CGFloat) -> Bool { stackSetting && width < 600 }

    private func widths(_ width: CGFloat) -> [CGFloat] {
        let spacing = CGFloat(max(0, columns.count - 1)) * 17
        let available = width - 24 - spacing
        let given = columns.map { CGFloat($0.width) }
        let total = given.reduce(0, +)
        if total <= 0 { return columns.map { _ in available / CGFloat(max(1, columns.count)) } }
        let missing = given.filter { $0 <= 0 }.count
        let rest = max(0, 1 - min(1, total))
        return given.map { w in available * (w > 0 ? w / max(1, total) : rest / CGFloat(max(1, missing))) }
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        let stacked = isStacked(width)
        let ws = widths(width)
        var heights: [CGFloat] = []
        for (index, editor) in editors.enumerated() {
            let w = stacked ? width - 24 : ws[index]
            heights.append(editor.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height)
        }
        let content = stacked ? heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * 9 : (heights.max() ?? 40)
        return max(60, content) + 36
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        sourceButton.frame = CGRect(x: rightToLeft ? 4 : bounds.width - 40, y: 2, width: 36, height: 28)
        let stacked = isStacked(bounds.width)
        let ws = widths(bounds.width)
        let order = rightToLeft && !stacked ? Array(editors.indices.reversed()) : Array(editors.indices)
        var x: CGFloat = 12
        var y: CGFloat = 30
        for (position, index) in order.enumerated() {
            let editor = editors[index]
            if stacked {
                let h = editor.sizeThatFits(CGSize(width: bounds.width - 24, height: .greatestFiniteMagnitude)).height
                editor.frame = CGRect(x: 12, y: y, width: bounds.width - 24, height: h)
                dividers[index].frame = position == 0 ? .zero : CGRect(x: 12, y: y - 5, width: bounds.width - 24, height: 1)
                y += h + 9
            } else {
                editor.frame = CGRect(x: x, y: 30, width: ws[index], height: bounds.height - 36)
                dividers[index].frame = position == 0 ? .zero : CGRect(x: x - 9, y: 34, width: 1, height: bounds.height - 44)
                x += ws[index] + 17
            }
        }
    }

    func textViewDidChange(_ textView: UITextView) {
        guard let index = editors.firstIndex(of: textView), index < columns.count else { return }
        host?.delegate?.overlayReplace(range: columns[index].range, with: textView.text)
        heightMayHaveChanged()
    }
}

// MARK: - Database view

final class BaseOverlayView: BlockOverlayView {
    private var hosting: UIHostingController<AnyView>?
    private var source = ""

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        // The core numbers the base blocks of a note from 0; the key is "base#<n>".
        let ordinal = key.split(separator: "#").last.flatMap { Int($0) } ?? 0
        let reference = context.notePath + "#\(ordinal)"
        guard reference + source != self.source else { return }
        self.source = reference + source
        let colors = context.dark ? Tokens.dark : Tokens.light
        let root = AnyView(
            BaseEmbedView(
                library: context.library, source: reference, revision: source.hashValue,
                onOpenNote: { [weak self] path in self?.host?.delegate?.overlayOpenPath(path) },
                onOpenFull: { [weak self] in self?.host?.delegate?.overlayOpenBase(source: reference) },
                onEditSource: { [weak self] in self?.activate() }
            )
            .environment(\.inkColors, colors)
        )
        if let hosting {
            hosting.rootView = root
        } else {
            let controller = UIHostingController(rootView: root)
            controller.view.backgroundColor = .clear
            addSubview(controller.view)
            hosting = controller
        }
        setNeedsLayout()
    }

    override func desiredHeight(width: CGFloat) -> CGFloat { 300 }

    override func layoutSubviews() {
        super.layoutSubviews()
        hosting?.view.frame = bounds
    }
}

// MARK: - Handwriting block

final class InkOverlayView: BlockOverlayView {
    private var hosting: UIHostingController<AnyView>?
    private let imageView = UIImageView()
    private let notice = UILabel()
    private var reference: InkBlockReference?
    private var aspect: CGFloat = 0.4
    private var loadedSVG = ""
    private var hostedRequest: InkBlockRequest?
    private var hostedLibrary: LibraryBackend?

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)
        notice.font = .preferredFont(forTextStyle: .caption1)
        notice.isHidden = true
        addSubview(notice)
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = KL.tr("Handwriting block")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func configure(block: MarkdownBlock, source: String, context: BlockOverlayContext) {
        notice.textColor = context.theme.muted
        let refs = (host?.textView?.text).map { context.library.knowledge?.inkBlockRefs(notePath: context.notePath, text: $0) ?? [] } ?? []
        let ref = refs.first { $0.start == block.start } ?? InkBlockReference(
            start: block.start, end: block.end, svgPath: block.info, inkjPath: "", editable: false
        )
        reference = ref
        if let svg = Self.readSVG(ref.svgPath, library: context.library), let size = RenderService.svgSize(svg), size.width > 0 {
            aspect = size.height / size.width
            if svg != loadedSVG {
                loadedSVG = svg
                imageView.image = Self.image(svg: svg, size: CGSize(width: 800, height: 800 * aspect))
            }
        }
        let width = host?.textView.map { host?.overlayWidth($0) ?? 600 } ?? 600
        if ref.editable, let make = InkBlockHost.makeEditor {
            let request = InkBlockRequest(notePath: context.notePath, svgPath: ref.svgPath, inkjPath: ref.inkjPath, width: width)
            if hosting == nil {
                let controller = UIHostingController(rootView: make(request, context.library))
                controller.view.backgroundColor = .clear
                addSubview(controller.view)
                hosting = controller
            } else if request != hostedRequest {
                // The first configure of a reopened note can come before the
                // text view has its width; keeping that request left the block
                // a tiny box. Same view type, so the editor keeps its state.
                hosting?.rootView = make(request, context.library)
            }
            hostedRequest = request
            hostedLibrary = context.library
            imageView.isHidden = true
            notice.isHidden = true
            isAccessibilityElement = false
        } else {
            hosting?.view.removeFromSuperview()
            hosting = nil
            imageView.isHidden = false
            // Copied without its ink data (MD-18 edge case).
            notice.text = ref.inkjPath.isEmpty || !ref.editable ? KL.tr("Ink data missing; read-only") : nil
            notice.isHidden = notice.text == nil || InkBlockHost.makeEditor == nil && ref.editable
            installActivateTapOnce()
        }
        setNeedsLayout()
    }

    private var tapInstalled = false
    private func installActivateTapOnce() {
        guard !tapInstalled else { return }
        tapInstalled = true
        installActivateTap()
    }

    static func readSVG(_ path: String, library: LibraryBackend) -> String? {
        let url = path.hasPrefix("/") ? URL(fileURLWithPath: path) : library.fileURL(for: path)
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func image(svg: String, size: CGSize) -> UIImage? {
        guard let parsed = SVGImage(svg) else { return nil }
        return UIGraphicsImageRenderer(size: size).image { context in
            parsed.draw(in: context.cgContext, rect: CGRect(origin: .zero, size: size))
        }
    }

    override func desiredHeight(width: CGFloat) -> CGFloat {
        max(80, width * aspect) + (notice.isHidden ? 0 : 22)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let noticeHeight: CGFloat = notice.isHidden ? 0 : 22
        if var request = hostedRequest, let library = hostedLibrary, let make = InkBlockHost.makeEditor,
           bounds.width > 1, abs(request.width - bounds.width) > 1 {
            request.width = bounds.width
            hostedRequest = request
            hosting?.rootView = make(request, library)
        }
        hosting?.view.frame = bounds
        imageView.frame = CGRect(x: 0, y: 0, width: bounds.width, height: bounds.height - noticeHeight)
        notice.frame = CGRect(x: 0, y: bounds.height - noticeHeight, width: bounds.width, height: noticeHeight)
    }
}

/// Makes a tap on a control inside an overlay win over the text view's own
/// taps (cursor placement), which then wait for it to fail.
final class OverlayControlTap: NSObject, UIGestureRecognizerDelegate {
    static let shared = OverlayControlTap()

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
        other.view is UITextView || other.view?.superview is UITextView
    }
}
