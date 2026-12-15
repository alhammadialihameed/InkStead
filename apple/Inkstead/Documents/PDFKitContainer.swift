// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// PDFKit's view without its own edit menu: the reader shows the selection
/// menu of flow 4 (Mark A1) instead, with Copy and Look up in it.
final class ReaderPDFView: PDFView {
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        false
    }

    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        builder.remove(menu: .lookup)
        builder.remove(menu: .standardEdit)
        builder.remove(menu: .share)
    }
}

/// PDFKit's view with our layer on every page: highlights, search hits, ink
/// and form fields (DOC-01 to DOC-04, DOC-14, DOC-15).
///
/// PDFKit draws the pages (tiled, so 1,000-page files stay fast) and handles
/// text selection; the overlay of each visible page comes from
/// `pageOverlayViewProvider`, so only pages on screen load their ink.
final class PDFReaderContainer: UIView, PDFReaderDisplay, PDFPageOverlayViewProvider {
    let pdfView: PDFView = ReaderPDFView()
    /// The app's accent, for the loops, the lasso and the page edge.
    nonisolated(unsafe) static var accent = UIColor.tintColor
    private let model: PDFReaderModel
    private var pageTurn: DocumentPreferences.PageTurn
    private let twoFingerRecognizer = TimedTapGestureRecognizer()
    private let pageTouches = PageTouches.makeModel()
    private var onTwoFingerTap: (() -> Void)?
    private var overlays: [ObjectIdentifier: PDFPageOverlayView] = [:]
    private var observers: [NSObjectProtocol] = []
    /// A line of a scanned page's recognized text is selected (flow 10).
    private var isRecognizedSelection = false
    private let recognizedTint = CAShapeLayer()
    private var didStart = false
    private var startPage = 0
    private var laidOutSize: CGSize = .zero
    private var inspectorInset = UIEdgeInsets.zero

    func setInspectorInset(_ inset: UIEdgeInsets) {
        guard inset != inspectorInset, let scroll = pdfView.firstSubview(of: UIScrollView.self) else { return }
        // Keep PDFKit's own centring insets, changing only the space needed to pan clear of the panel.
        var content = scroll.contentInset
        content.left += inset.left - inspectorInset.left
        content.right += inset.right - inspectorInset.right
        inspectorInset = inset
        scroll.contentInset = content
    }
    // PDFKit can already have applied the new fit before layoutSubviews runs.
    // Only a scale change at a stable size changes the person's zoom.
    private var stableZoom: (scale: CGFloat, fit: CGFloat) = (1, 1)
    /// Follows scrolling, so the reading position is the page that is mostly
    /// on screen, also when PDFKit posts no page change (item C1).
    private var scrollObservation: NSKeyValueObservation?
    /// The spot in the middle of the view, kept while nothing resizes. A
    /// sidebar sliding in resizes the view a dozen times and PDFKit rescales
    /// after each correction, so a spot read during the animation drifted a
    /// page further every time (item C1).
    private var stableAnchor: (page: PDFPage, point: CGPoint)?
    private var isResizing = false
    private var resizeSettle: DispatchWorkItem?

    // Pulling the page edge for a margin (flow 4, Margin A2).
    private let edgeHandle = MarginEdgeHandle()
    private let pullArea = CAShapeLayer()
    private let pullLines = CAShapeLayer()
    private let pullCover = CAShapeLayer()
    private let pullTip = MarginPullTip()
    /// The page being pulled: its index, its frame without the margin, and
    /// the share it started from.
    private var pull: (page: Int, content: CGRect, start: Double)?
    /// P1: the Apple Pencil's strokes while reading, and the page they go on.
    private var readingPencil: ReadingPencilRecognizer?
    private weak var readingOverlay: PDFPageOverlayView?

    init(model: PDFReaderModel, startPage: Int, pageTurn: DocumentPreferences.PageTurn = .defaultValue) {
        self.model = model
        self.startPage = startPage
        self.pageTurn = pageTurn
        super.init(frame: .zero)
        setUp()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    deinit {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    private func setUp() {
        pdfView.translatesAutoresizingMaskIntoConstraints = false
        // A PDF's pages are the same in every language: PDFKit must not lay them out right to left in Arabic
        // (review 2, PDF must-fix 6). Selections and long presses in right-to-left text are the PDF's own.
        semanticContentAttribute = .forceLeftToRight
        pdfView.semanticContentAttribute = .forceLeftToRight
        addSubview(pdfView)
        NSLayoutConstraint.activate([
            pdfView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: trailingAnchor),
            pdfView.topAnchor.constraint(equalTo: topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        // DOC-01: continuous vertical by default; zoom 25 % to 800 %.
        configurePageTurn()
        pdfView.displaysPageBreaks = true
        pdfView.pageBreakMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        pdfView.autoScales = true
        pdfView.pageShadowsEnabled = true
        pdfView.pageOverlayViewProvider = self
        // Links to the web ask before Safari opens (pdf-link-confirm).
        pdfView.delegate = self
        pdfView.accessibilityIdentifier = "pdf.view"
        MarginPDFPage.applyMargins(in: model.pdf)
        pdfView.document = model.pdf
        pdfView.minScaleFactor = pdfView.scaleFactorForSizeToFit * 0.25
        pdfView.maxScaleFactor = 8
        // PDFKit's own long press finds no word in some right-to-left text
        // (arabic.pdf: an empty selection and only Copy / Select All), while
        // PDFPage.selectionForWord(at:) does find it. Fall back to that.
        let press = UILongPressGestureRecognizer(target: self, action: #selector(longPressed(_:)))
        press.delegate = self
        press.cancelsTouchesInView = false
        press.delaysTouchesEnded = false
        pdfView.addGestureRecognizer(press)
        // A tap away lets go of a recognized line (flow 10).
        let tap = UITapGestureRecognizer(target: self, action: #selector(tappedAway(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        pdfView.addGestureRecognizer(tap)
        twoFingerRecognizer.addTarget(self, action: #selector(twoFingerTapped(_:)))
        twoFingerRecognizer.numberOfTouchesRequired = 2
        twoFingerRecognizer.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        twoFingerRecognizer.delaysTouchesEnded = true
        twoFingerRecognizer.delegate = self
        twoFingerRecognizer.isEnabled = false
        pdfView.addGestureRecognizer(twoFingerRecognizer)
        tap.require(toFail: twoFingerRecognizer)
        // P1: the Apple Pencil writes while reading; a finger still selects text and scrolls.
        let pencil = ReadingPencilRecognizer(target: nil, action: nil)
        pencil.handler = self
        pdfView.addGestureRecognizer(pencil)
        readingPencil = pencil
        // The accent from the theme, as the excerpt loop on the page uses it.
        recognizedTint.fillColor = Self.accent.withAlphaComponent(0.22).cgColor
        recognizedTint.isHidden = true
        recognizedTint.actions = ["path": NSNull(), "hidden": NSNull()]
        layer.addSublayer(recognizedTint)

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .PDFViewPageChanged, object: pdfView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.pageChanged() }
        })
        observers.append(center.addObserver(forName: .PDFViewSelectionChanged, object: pdfView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.selectionChanged() }
        })
        observers.append(center.addObserver(forName: .PDFViewScaleChanged, object: pdfView, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scaleChanged() }
        })
        setUpEdgePull()
        model.display = self
        applyToolMode()
    }

    private func configurePageTurn() {
        let paged = pageTurn == .pages
        pdfView.displayMode = paged ? .singlePage : .singlePageContinuous
        pdfView.displayDirection = paged ? .horizontal : .vertical
        pdfView.usePageViewController(paged)
    }

    func applyPreferences(pageTurn: DocumentPreferences.PageTurn, onTwoFingerTap: (() -> Void)?) {
        self.onTwoFingerTap = onTwoFingerTap
        twoFingerRecognizer.isEnabled = onTwoFingerTap != nil
        guard pageTurn != self.pageTurn else { return }
        let page = visiblePageIndex().flatMap(model.pdf.page(at:)) ?? pdfView.currentPage
        scrollObservation = nil
        self.pageTurn = pageTurn
        configurePageTurn()
        if let page { pdfView.go(to: page) }
        stableAnchor = centerAnchor()
        applyToolMode()
        observeScrolling()
    }

    @objc private func twoFingerTapped(_ tap: TimedTapGestureRecognizer) {
        let now = CACurrentMediaTime() * 1_000
        guard !overlays.values.contains(where: \.hasActivePencil),
              pageTouches.tap(fingers: tap.numberOfTouchesRequired, taps: tap.numberOfTapsRequired,
                              startMS: (tap.began ?? now / 1_000) * 1_000, endMS: now) == .undo else { return }
        onTwoFingerTap?()
    }

    // MARK: Page edge (Margin A2)

    private func setUpEdgePull() {
        pullCover.fillColor = UIColor.clear.cgColor
        pullArea.lineWidth = 2
        pullArea.lineDashPattern = [7, 5]
        pullLines.lineWidth = 1
        for sublayer in [pullCover, pullArea, pullLines] {
            sublayer.actions = ["path": NSNull(), "hidden": NSNull()]
            layer.addSublayer(sublayer)
        }
        addSubview(pullTip)
        pullTip.isHidden = true
        addSubview(edgeHandle)
        edgeHandle.isHidden = true
        let pan = UIPanGestureRecognizer(target: self, action: #selector(pulled(_:)))
        pan.maximumNumberOfTouches = 1
        edgeHandle.addGestureRecognizer(pan)
        edgeHandle.onActivate = { [weak self] in self?.model.showsMarginSheet = true }
    }

    /// The page's frame in this view, and the part of it without the margin.
    private func edgeFrames(page index: Int) -> (page: CGRect, content: CGRect)? {
        guard let page = model.pdf.page(at: index) else { return nil }
        let frame = convert(pdfView.convert(page.bounds(for: pdfView.displayBox), from: page), from: pdfView)
        let width = model.pageSpace(page).visibleSize.width
        let margin = model.margin(index)
        guard frame.width > 0, width > 0 else { return nil }
        let content = CGRect(x: frame.minX, y: frame.minY, width: frame.width * width / (width + margin), height: frame.height)
        return (frame, content)
    }

    /// Puts the handle on the page edge, half way down the part on screen.
    private func placeEdgeHandle() {
        guard pull == nil else { return }
        let size = MarginEdgeHandle.size
        guard model.tool != .excerpt, model.tool != .lasso, model.textSelection == nil,
              traitCollection.horizontalSizeClass != .compact,
              let index = visiblePageIndex(), let frames = edgeFrames(page: index) else {
            edgeHandle.isHidden = true
            return
        }
        let shown = frames.page.intersection(bounds)
        // Off screen, or too close to the scrubber on the trailing edge.
        let x = frames.page.maxX
        guard !shown.isNull, shown.height > size.height + 40, x > size.width, x < bounds.width - 44 else {
            edgeHandle.isHidden = true
            return
        }
        edgeHandle.isHidden = false
        edgeHandle.center = CGPoint(x: x, y: shown.midY)
        edgeHandle.accessibilityValue = model.margin(index) > 0
            ? L10n.tr("Margin \(MarginPull.label(model.marginShare(index)))") : nil
    }

    @objc private func pulled(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            guard let index = visiblePageIndex(), let frames = edgeFrames(page: index) else { return }
            pull = (index, frames.content, model.marginShare(index))
            model.marginPull = pull?.start
            drawPull(share: pull?.start ?? 0)
        case .changed:
            guard let pull else { return }
            let share = MarginPull.share(start: pull.start, translation: pan.translation(in: self).x,
                                         pageWidthOnScreen: pull.content.width)
            model.marginPull = share
            drawPull(share: share)
        case .ended:
            guard let pull else { return }
            let share = MarginPull.share(start: pull.start, translation: pan.translation(in: self).x,
                                         pageWidthOnScreen: pull.content.width)
            endPull()
            model.finishMarginPull(share)
        default:
            endPull()
            model.marginPull = nil
        }
    }

    /// The margin as wide as the finger says: a dashed outline over lined
    /// paper beside the page, with the width and what letting go does.
    private func drawPull(share: Double) {
        guard let pull else { return }
        let width = CGFloat(share) * pull.content.width
        let top = max(pull.content.minY, bounds.minY - 4)
        let bottom = min(pull.content.maxY, bounds.maxY + 4)
        let area = CGRect(x: pull.content.maxX, y: top, width: width, height: max(0, bottom - top))
        let accent = Self.accent
        pullArea.strokeColor = accent.cgColor
        pullArea.fillColor = MarginPDFPage.paperColor.withAlphaComponent(0.92).cgColor
        pullArea.path = width > 0 ? CGPath(rect: area, transform: nil) : nil
        // The lines of the margin's paper, as far apart as on the page.
        let scale = pull.content.width / max(1, model.pdf.page(at: pull.page).map { model.pageSpace($0).visibleSize.width } ?? 1)
        let step = max(8, CGFloat(Units.mm(8)) * scale)
        let lines = CGMutablePath()
        var y = pull.content.minY + step * 2
        while y < bottom {
            if y > top { lines.move(to: CGPoint(x: area.minX + 1, y: y)); lines.addLine(to: CGPoint(x: area.maxX - 1, y: y)) }
            y += step
        }
        pullLines.strokeColor = MarginPDFPage.lineColor.cgColor
        pullLines.path = width > 2 ? lines : nil
        // Pulling back over a margin that is there: what goes is covered.
        let current = CGFloat(model.marginShare(pull.page)) * pull.content.width
        if current > width {
            pullCover.fillColor = (pdfView.backgroundColor ?? .systemGray6).withAlphaComponent(0.85).cgColor
            pullCover.path = CGPath(rect: CGRect(x: area.maxX, y: top, width: current - width, height: area.height), transform: nil)
        } else {
            pullCover.path = nil
        }
        let shown = area.intersection(bounds)
        edgeHandle.center = CGPoint(x: area.maxX, y: shown.isNull ? edgeHandle.center.y : shown.midY)
        pullTip.show(share: share)
        let tipSize = pullTip.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        let tipX = min(max(area.maxX - tipSize.width - 12, 8), bounds.width - tipSize.width - 8)
        pullTip.frame = CGRect(x: tipX, y: max(top, bounds.minY) + 64, width: tipSize.width, height: tipSize.height)
        pullTip.isHidden = false
    }

    private func endPull() {
        pull = nil
        pullArea.path = nil
        pullLines.path = nil
        pullCover.path = nil
        pullTip.isHidden = true
        placeEdgeHandle()
    }

    /// PDFKit's page views take no touches outside markup mode, so the overlays
    /// (highlights, note icons, form fields) are asked first from here; anything
    /// they don't want goes to PDFKit as before (text selection, scrolling).
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        for overlay in overlays.values where overlay.window != nil && !overlay.isHidden {
            if let hit = overlay.hitTest(convert(point, to: overlay), with: event) { return hit }
        }
        return super.hitTest(point, with: event)
    }

    override func layoutSubviews() {
        let sizeChanges = didStart && !bounds.isEmpty && bounds.size != laidOutSize
        if sizeChanges, !isResizing {
            // The spot from before the resize; read now it may already be off.
            stableAnchor = stableAnchor ?? centerAnchor()
            isResizing = true
        }
        let anchor = sizeChanges ? stableAnchor : nil
        super.layoutSubviews()
        if sizeChanges {
            sizeChanged(keeping: anchor)
            settleResize(on: anchor)
        }
        if didStart { placeEdgeHandle() }
        guard !didStart, !bounds.isEmpty else { return }
        didStart = true
        laidOutSize = bounds.size
        pdfView.minScaleFactor = pdfView.scaleFactorForSizeToFit * 0.25
        if startPage > 0 {
            go(toPage: startPage, rect: nil)
        }
        // PDFKit doesn't always post a page change for this first jump; the
        // page label and the reading position would stay on page 1.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // A document opens fitted to the width. The jump to the start page goes to a destination, and PDFKit
            // takes that destination's zoom: scale 1 with autoScales off, which on an iPhone cut the page on the
            // right (measured: scale 1.000, fit 0.657; review 2, PDF must-fix 2). Fit again, then back to the page.
            let fit = self.pdfView.scaleFactorForSizeToFit
            if fit > 0, !self.pdfView.autoScales || abs(self.pdfView.scaleFactor - fit) > 0.001 {
                self.pdfView.autoScales = false
                self.pdfView.autoScales = true
                if self.startPage > 0 { self.go(toPage: self.startPage, rect: nil) }
            }
            self.stableZoom = (1, 1)
            self.stableAnchor = self.centerAnchor()
            self.pageChanged()
            self.observeScrolling()
        }
    }

    private func observeScrolling() {
        scrollObservation = pdfView.firstSubview(of: UIScrollView.self)?
            .observe(\.contentOffset, options: []) { [weak self] _, _ in
                MainActor.assumeIsolated { self?.scrolled() }
            }
    }

    /// The page that takes most of the view and the middle of the part of
    /// it on screen, in page space. Put back in the middle after a resize,
    /// that page stays the one mostly on screen.
    private func centerAnchor() -> (page: PDFPage, point: CGPoint)? {
        guard pdfView.bounds.height > 0, let index = visiblePageIndex(), let page = model.pdf.page(at: index) else { return nil }
        let shown = pdfView.convert(page.bounds(for: pdfView.displayBox), from: page).intersection(pdfView.bounds)
        guard !shown.isNull else { return nil }
        // At the start of the document keep the heading visible when the view gets shorter.
        let atStart = index == 0 && shown.minY > pdfView.bounds.minY
        let point = CGPoint(x: shown.midX, y: atStart ? shown.minY : shown.midY)
        return (page, pdfView.convert(point, to: page))
    }

    /// Use the pre-resize zoom throughout the animation. PDFKit can change both
    /// the scale and autoScales when it lays out the new bounds.
    private func sizeChanged(keeping anchor: (page: PDFPage, point: CGPoint)?) {
        pdfView.layoutIfNeeded()
        let fit = pdfView.scaleFactorForSizeToFit
        guard fit > 0 else { return }
        laidOutSize = bounds.size
        pdfView.minScaleFactor = fit * 0.25
        pdfView.scaleFactor = PDFFit.rescaled(stableZoom.scale, oldFit: stableZoom.fit, newFit: fit)
        if let anchor {
            pdfView.layoutIfNeeded()
            restore(anchor)
        }
    }

    /// Once the size has held still for a moment, the anchored spot goes
    /// back in the middle for good and the reading position follows.
    private func settleResize(on anchor: (page: PDFPage, point: CGPoint)?) {
        resizeSettle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pdfView.layoutIfNeeded()
            if let anchor { self.restore(anchor) }
            self.isResizing = false
            self.stableAnchor = self.centerAnchor()
            self.pageChanged()
        }
        resizeSettle = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
    }

    /// The person scrolled or zoomed: a new spot to keep, a page to record.
    private func scrolled() {
        guard !isResizing, bounds.size == laidOutSize else { return }
        stableAnchor = centerAnchor()
        pageChanged()
        if model.textSelection != nil { updateSelectionFrame() }
        placeEdgeHandle()
    }

    /// Where the selection is in this view, for the selection menu.
    private func updateSelectionFrame() {
        if isRecognizedSelection {
            let frame = model.textSelection == nil ? nil : recognizedFrame()
            recognizedTint.isHidden = frame == nil
            if let frame { recognizedTint.path = UIBezierPath(roundedRect: frame.insetBy(dx: -2, dy: -2), cornerRadius: 3).cgPath }
            if model.selectionFrame != frame { model.selectionFrame = frame }
            if frame == nil { isRecognizedSelection = false }
            return
        }
        guard model.textSelection != nil, let selection = pdfView.currentSelection else {
            if model.selectionFrame != nil { model.selectionFrame = nil }
            return
        }
        var frame = CGRect.null
        for page in selection.pages {
            frame = frame.union(pdfView.convert(selection.bounds(for: page), from: page))
        }
        let shown = frame.isNull ? nil : convert(frame, from: pdfView)
        if model.selectionFrame != shown { model.selectionFrame = shown }
    }

    /// The anchored spot back in the middle of the view, by scrolling by
    /// the distance it is off (a destination clamps to its page's top, which
    /// put the next page in the middle when pages are shorter than the view).
    private func restore(_ anchor: (page: PDFPage, point: CGPoint)) {
        guard pageTurn == .scroll, let scrollView = pdfView.firstSubview(of: UIScrollView.self) else { return }
        let spot = pdfView.convert(anchor.point, from: anchor.page)
        let delta = spot.y - pdfView.bounds.midY
        let maxY = max(scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height,
                       -scrollView.adjustedContentInset.top)
        var offset = scrollView.contentOffset
        let inset = scrollView.adjustedContentInset
        let maxX = scrollView.contentSize.width + inset.right - scrollView.bounds.width
        offset.x = max(-inset.left, min(offset.x + spot.x - pdfView.bounds.midX, maxX))
        offset.y = min(max(offset.y + delta, -scrollView.adjustedContentInset.top), maxY)
        scrollView.setContentOffset(offset, animated: false)
    }

    func setColors(background: UIColor, paper: UIColor, line: UIColor, accent: UIColor) {
        pdfView.backgroundColor = background
        Self.accent = accent
        edgeHandle.tintColor = accent
        MarginPDFPage.paperColor = paper
        MarginPDFPage.lineColor = line
    }

    // MARK: Notifications

    /// The page shown is the one taking most of the view, not PDFKit's
    /// `currentPage`, which flips at a point of its own (item C1).
    private func pageChanged() {
        // Mid-resize the pages are in flux; the resize records the page itself.
        guard !isResizing else { return }
        if let index = visiblePageIndex() {
            model.pageDidChange(to: index)
        } else if let page = pdfView.currentPage {
            model.pageDidChange(to: model.index(of: page))
        }
    }

    func visiblePageIndex() -> Int? {
        guard pdfView.bounds.height > 0, pdfView.document != nil else { return nil }
        if pageTurn == .pages { return pdfView.currentPage.map(model.index(of:)) }
        let frames = pdfView.visiblePages.map { page in
            (model.index(of: page), pdfView.convert(page.bounds(for: pdfView.displayBox), from: page))
        }
        return PDFVisiblePage.mostVisible(frames, in: pdfView.bounds)
    }

    private func selectionChanged() {
        if isRecognizedSelection { clearRecognizedSelection() }
        guard model.tool == .select, let selection = pdfView.currentSelection, !(selection.string ?? "").isEmpty else {
            if model.textSelection != nil { model.textSelection = nil }
            placeEdgeHandle()
            return
        }
        var parts: [Int: PDFTextSelection.Part] = [:]
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let index = model.index(of: page)
                let space = model.pageSpace(page)
                let rect = space.toVisible(line.bounds(for: page))
                guard rect.width > 0, rect.height > 0 else { continue }
                var part = parts[index] ?? PDFTextSelection.Part(page: index, rects: [], text: "")
                part.rects.append(rect)
                let text = (line.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                part.text = part.text.isEmpty ? text : part.text + "\n" + text
                parts[index] = part
            }
        }
        let sorted = parts.values.sorted { $0.page < $1.page }
        model.textSelection = sorted.isEmpty ? nil : PDFTextSelection(parts: sorted)
        updateSelectionFrame()
        placeEdgeHandle()
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, model.tool == .select else { return }
        let point = recognizer.location(in: pdfView)
        // Give PDFKit's own selection a moment first; only step in when it found nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, (self.pdfView.currentSelection?.string ?? "").isEmpty,
                  let page = self.pdfView.page(for: point, nearest: false) else { return }
            if let word = Self.word(on: page, at: self.pdfView.convert(point, to: page)) {
                self.pdfView.setCurrentSelection(word, animate: false)
            } else {
                self.selectRecognizedLine(on: page, at: point)
            }
        }
    }

    // MARK: Recognized text (flow 10, Result A3)

    /// A scanned page has no text of its own: a long press takes the line
    /// the core recognized there, for the selection menu.
    private func selectRecognizedLine(on page: PDFPage, at point: CGPoint) {
        let space = model.pageSpace(page)
        let visible = space.toVisible(pdfView.convert(point, to: page))
        guard let selection = model.ocrSelection(page: model.index(of: page), at: visible) else { return }
        model.textSelection = selection
        isRecognizedSelection = true
        updateSelectionFrame()
        placeEdgeHandle()
    }

    /// Where the recognized line is in this view, and its tint.
    private func recognizedFrame() -> CGRect? {
        guard let selection = model.textSelection, let part = selection.parts.first,
              let page = model.pdf.page(at: part.page) else { return nil }
        let space = model.pageSpace(page)
        var frame = CGRect.null
        for rect in part.rects {
            frame = frame.union(convert(pdfView.convert(space.toPage(rect), from: page), from: pdfView))
        }
        return frame.isNull ? nil : frame
    }

    @objc private func tappedAway(_ recognizer: UITapGestureRecognizer) {
        guard isRecognizedSelection else { return }
        clearRecognizedSelection()
    }

    private func clearRecognizedSelection() {
        isRecognizedSelection = false
        recognizedTint.isHidden = true
        if model.textSelection != nil { model.textSelection = nil }
        if model.selectionFrame != nil { model.selectionFrame = nil }
    }

    /// The run of non-space characters around a point. On iOS,
    /// `selectionForWord(at:)` answers a lone space for this Arabic text.
    static func word(on page: PDFPage, at point: CGPoint) -> PDFSelection? {
        guard let text = page.string as NSString?, text.length > 0 else { return nil }
        let hit = page.characterIndex(at: point)
        guard hit >= 0, hit != NSNotFound, hit < text.length else { return nil }
        let blank = CharacterSet.whitespacesAndNewlines
        func isBlank(_ i: Int) -> Bool {
            guard let scalar = Unicode.Scalar(text.character(at: i)) else { return false }
            return blank.contains(scalar)
        }
        // A press between two words lands on the space; take the word next to it.
        var index = hit
        if isBlank(index) {
            if index + 1 < text.length, !isBlank(index + 1) { index += 1 } else if index > 0, !isBlank(index - 1) { index -= 1 } else { return nil }
        }
        var lower = index, upper = index + 1
        while lower > 0, !isBlank(lower - 1) { lower -= 1 }
        while upper < text.length, !isBlank(upper) { upper += 1 }
        return page.selection(for: NSRange(location: lower, length: upper - lower))
    }

    private func scaleChanged() {
        let scale = pdfView.scaleFactor
        if didStart, !isResizing, bounds.size == laidOutSize, pdfView.scaleFactorForSizeToFit > 0 {
            stableZoom = (scale, pdfView.scaleFactorForSizeToFit)
        }
        for overlay in overlays.values { overlay.zoomChanged(scale) }
    }

    // MARK: PDFReaderDisplay

    func go(toPage page: Int, rect: CGRect?) {
        guard let pdfPage = model.pdf.page(at: page) else { return }
        if let rect, !rect.isNull {
            let space = model.pageSpace(pdfPage)
            pdfView.go(to: space.toPage(rect.insetBy(dx: -24, dy: -48)), on: pdfPage)
        } else {
            pdfView.go(to: pdfPage)
        }
    }

    func refreshOverlays(pages: Set<Int>?) {
        for overlay in overlays.values where pages?.contains(overlay.pageIndex) ?? true {
            overlay.reload()
        }
        pdfView.setNeedsDisplay()
    }

    /// Margins changed: PDFKit has to measure the pages again.
    func reloadLayout() {
        let anchorPage = visiblePageIndex()
        let destination = pdfView.currentDestination
        let scale = pdfView.scaleFactor
        let autoScales = pdfView.autoScales
        pdfView.document = nil
        overlays.removeAll()
        MarginPDFPage.applyMargins(in: model.pdf)
        pdfView.document = model.pdf
        pdfView.autoScales = autoScales
        if !autoScales { pdfView.scaleFactor = scale }
        if let destination { pdfView.go(to: destination) }
        applyToolMode()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Wider pages fit at a smaller scale; stay on the page that was read.
            if let anchorPage, self.visiblePageIndex() != anchorPage, let page = self.model.pdf.page(at: anchorPage) {
                self.pdfView.go(to: page)
            }
            self.placeEdgeHandle()
        }
    }

    func clearTextSelection() {
        pdfView.clearSelection()
    }

    func screenFrame(for highlight: DocHighlight) -> CGRect? {
        guard let index = highlight.page, let page = model.pdf.page(at: index), !highlight.rects.isEmpty else { return nil }
        let space = model.pageSpace(page)
        let onPage = space.toPage(highlight.bounds)
        let frame = convert(pdfView.convert(onPage, from: page), from: pdfView)
        return frame.intersects(bounds) ? frame : nil
    }

    /// Pen tools take the pencil from PDFKit; one finger still scrolls (DOC-02). While reading the pencil writes too
    /// (P1), so it doesn't scroll there either.
    func applyToolMode() {
        let drawing = model.tool.capturesPencil
        let pencilReads = !drawing && model.pencilWritesWhileReading
        pdfView.isInMarkupMode = drawing
        readingPencil?.isEnabled = pencilReads
        if let pan = pdfView.firstSubview(of: UIScrollView.self)?.panGestureRecognizer {
            let fingers = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            let notPencil = [UITouch.TouchType.direct, .indirect, .indirectPointer].map { NSNumber(value: $0.rawValue) }
            // The Excerpt Pen and the lasso take fingers too, so the page holds still while they draw.
            pan.allowedTouchTypes = model.tool == .excerpt || model.tool == .lasso ? [] : (drawing ? fingers : notPencil)
            // With finger drawing on, two fingers scroll.
            pan.minimumNumberOfTouches = drawing && model.fingerDraws ? 2 : 1
        }
        for overlay in overlays.values { overlay.toolChanged() }
        placeEdgeHandle()
    }

    // MARK: PDFPageOverlayViewProvider

    func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        let id = ObjectIdentifier(page)
        if let existing = overlays[id] { return existing }
        let overlay = PDFPageOverlayView(model: model, pdfView: view, page: page)
        overlays[id] = overlay
        return overlay
    }

    func pdfView(_ pdfView: PDFView, willDisplayOverlayView overlayView: UIView, for page: PDFPage) {
        guard let overlay = overlayView as? PDFPageOverlayView else { return }
        // PDFKit can reuse the same view after willEndDisplaying removed it.
        overlays[ObjectIdentifier(page)] = overlay
        overlay.zoomChanged(pdfView.scaleFactor)
        overlay.reload()
    }

    func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        // Pages far off screen let go of their layers (DOC-14).
        let id = ObjectIdentifier(page)
        if overlays[id] === overlayView { overlays[id] = nil }
    }
}

/// The grip on the page edge that pulls out the margin (Margin A2). For
/// VoiceOver and Full Keyboard Access it opens the Extra margin panel.
final class MarginEdgeHandle: UIView {
    static let size = CGSize(width: 18, height: 72)
    var onActivate: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: CGRect(origin: .zero, size: Self.size))
        backgroundColor = .systemBackground
        layer.cornerRadius = 9
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.cgColor
        layer.shadowColor = UIColor.black.cgColor // ink-native: a UIKit layer shadow, black as every InkDesign shadow
        layer.shadowOpacity = 0.12
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 3)
        let grip = UIImageView(image: UIImage(systemName: "circle.grid.2x3.fill",
                                              withConfiguration: UIImage.SymbolConfiguration(pointSize: 9, weight: .semibold)))
        grip.translatesAutoresizingMaskIntoConstraints = false
        addSubview(grip)
        NSLayoutConstraint.activate([grip.centerXAnchor.constraint(equalTo: centerXAnchor), grip.centerYAnchor.constraint(equalTo: centerYAnchor)])
        isAccessibilityElement = true
        accessibilityLabel = L10n.tr("Pull to add a margin")
        accessibilityHint = L10n.tr("Opens Extra margin")
        accessibilityTraits = .button
        accessibilityIdentifier = "pdf.marginEdge"
        largeContentTitle = accessibilityLabel
        showsLargeContentViewer = true
        addInteraction(UILargeContentViewerInteraction())
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// A wider grip area than the handle itself: 44 points across.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.insetBy(dx: -13, dy: -6).contains(point)
    }

    override func accessibilityActivate() -> Bool {
        onActivate?()
        return true
    }

    override func traitCollectionDidChange(_ previous: UITraitCollection?) {
        super.traitCollectionDidChange(previous)
        layer.borderColor = UIColor.separator.cgColor
    }
}

/// "Margin 40 %" over "Release to add" while the edge is pulled (Margin A2).
final class MarginPullTip: UIView {
    private let title = UILabel()
    private let detail = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 12
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.cgColor
        layer.shadowColor = UIColor.black.cgColor // ink-native: a UIKit layer shadow, black as every InkDesign shadow
        layer.shadowOpacity = 0.14
        layer.shadowRadius = 14
        layer.shadowOffset = CGSize(width: 0, height: 10)
        title.font = UIFont.preferredFont(forTextStyle: .subheadline).withWeight(.semibold)
        title.adjustsFontForContentSizeCategory = true
        title.textAlignment = .center
        detail.font = .preferredFont(forTextStyle: .caption1)
        detail.adjustsFontForContentSizeCategory = true
        detail.textColor = .secondaryLabel
        detail.textAlignment = .center
        let stack = UIStackView(arrangedSubviews: [title, detail])
        stack.axis = .vertical
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),
        ])
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func show(share: Double) {
        title.text = L10n.tr("Margin \(MarginPull.label(share))")
        detail.text = MarginPull.willAdd(share) ? L10n.tr("Release to add") : L10n.tr("Pull further")
    }
}

extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]])
        return UIFont(descriptor: descriptor, size: 0)
    }
}

/// The page a reader is on: the one that takes most of the view (item C1).
enum PDFVisiblePage {
    /// `frames` are page indexes with their frames in view coordinates.
    /// Ties go to the earlier page.
    static func mostVisible(_ frames: [(Int, CGRect)], in visible: CGRect) -> Int? {
        var best: (index: Int, area: CGFloat)?
        for (index, frame) in frames.sorted(by: { $0.0 < $1.0 }) {
            let shown = frame.intersection(visible)
            guard !shown.isNull, shown.width > 0, shown.height > 0 else { continue }
            let area = shown.width * shown.height
            if best == nil || area > best!.area + 0.5 { best = (index, area) }
        }
        return best?.index
    }
}

/// Zoom that follows the page width (item 14a).
enum PDFFit {
    /// The person's zoom kept relative to the width the pages fit: zoomed in
    /// 150 % on the full width stays 150 % of the narrower width.
    static func rescaled(_ scale: CGFloat, oldFit: CGFloat, newFit: CGFloat) -> CGFloat {
        guard oldFit > 0, newFit > 0 else { return scale }
        return scale / oldFit * newFit
    }
}

extension UIView {
    /// The first view of a type in this view's subtree, breadth first.
    func firstSubview<T: UIView>(of type: T.Type) -> T? {
        var queue = subviews
        while !queue.isEmpty {
            let view = queue.removeFirst()
            if let match = view as? T { return match }
            queue.append(contentsOf: view.subviews)
        }
        return nil
    }
}

/// The PDF view for SwiftUI, with the question a web link in the PDF asks before Safari opens (pdf-link-confirm).
struct PDFReaderRepresentable: View {
    @Bindable var model: PDFReaderModel
    let startPage: Int
    let pageTurn: DocumentPreferences.PageTurn
    let twoFingerTap: DocumentPreferences.TwoFingerTap
    let inspectorInset: UIEdgeInsets
    let onTwoFingerTap: () -> Void

    @Environment(\.openURL) private var openURL

    var body: some View {
        PDFReaderCanvas(model: model, startPage: startPage, pageTurn: pageTurn, inspectorInset: inspectorInset,
                        onTwoFingerTap: twoFingerTap == .nothing ? nil : onTwoFingerTap)
            .inkAlert(
                Text("Open the link in Safari?"),
                isPresented: Binding(get: { model.pendingLink != nil }, set: { if !$0 { model.pendingLink = nil } }),
                message: Text("Safari opens \(ReaderLinks.shownAddress(model.pendingLink)). Inkstead sends nothing else."),
                actions: [
                    InkAlertAction(Text("Cancel"), role: .cancel) { model.pendingLink = nil },
                    InkAlertAction(Text("Open Safari")) {
                        if let url = model.pendingLink { openURL(url) }
                        model.pendingLink = nil
                    },
                ]
            )
    }
}

/// PDFKit's view in SwiftUI.
struct PDFReaderCanvas: UIViewRepresentable {
    let model: PDFReaderModel
    let startPage: Int
    let pageTurn: DocumentPreferences.PageTurn
    let inspectorInset: UIEdgeInsets
    let onTwoFingerTap: (() -> Void)?

    @Environment(\.inkColors) private var colors

    private var well: UIColor {
        UIColor(LumenFlags.shared.pdf ? LumenPDFWell.color(colors) : colors.surfaceSunken)
    }

    func makeUIView(context: Context) -> PDFReaderContainer {
        let view = PDFReaderContainer(model: model, startPage: startPage, pageTurn: pageTurn)
        view.setColors(background: well, paper: UIColor(colors.page), line: UIColor(colors.templateLine), accent: UIColor(colors.accent))
        return view
    }

    func updateUIView(_ view: PDFReaderContainer, context: Context) {
        view.applyPreferences(pageTurn: pageTurn, onTwoFingerTap: onTwoFingerTap)
        view.setInspectorInset(inspectorInset)
        view.setColors(background: well, paper: UIColor(colors.page), line: UIColor(colors.templateLine), accent: UIColor(colors.accent))
    }
}

extension PDFReaderContainer: PDFViewDelegate {
    /// A link to the web asks first; other links (mail, the app's own) open as PDFKit would.
    nonisolated func pdfViewWillClick(onLink sender: PDFView, with url: URL) {
        MainActor.assumeIsolated {
            if ReaderLinks.asksFirst(url) {
                model.pendingLink = url
            } else {
                UIApplication.shared.open(url)
            }
        }
    }
}

extension PDFReaderContainer: ReadingPencilHandler {
    func readingPencilBegan(_ touch: UITouch, event: UIEvent) -> Bool {
        guard !model.tool.capturesPencil, model.textSelection == nil else { return false }
        let point = touch.location(in: pdfView)
        guard let page = pdfView.page(for: point, nearest: false),
              let overlay = overlays[ObjectIdentifier(page)] else { return false }
        guard overlay.beginReadingStroke(touch, event: event) else { return false }
        readingOverlay = overlay
        return true
    }

    func readingPencilMoved(_ touch: UITouch, event: UIEvent) {
        readingOverlay?.moveReadingStroke(touch, event: event)
    }

    func readingPencilEnded(_ touch: UITouch, event: UIEvent) {
        readingOverlay?.endReadingStroke(touch, event: event)
        readingOverlay = nil
    }

    func readingPencilCancelled() {
        readingOverlay?.cancelReadingStroke()
        readingOverlay = nil
    }
}

@MainActor
protocol ReadingPencilHandler: AnyObject {
    func readingPencilBegan(_ touch: UITouch, event: UIEvent) -> Bool
    func readingPencilMoved(_ touch: UITouch, event: UIEvent)
    func readingPencilEnded(_ touch: UITouch, event: UIEvent)
    func readingPencilCancelled()
}

/// P1: the Apple Pencil writes with the last pen while the reader is in reading mode, as in Notes and Books. The
/// stroke draws from the first touch; a tap of the Pencil (it never moves) lets go of it, so links, highlights and
/// fields still answer a Pencil tap. Fingers never come here.
final class ReadingPencilRecognizer: UIGestureRecognizer {
    weak var handler: ReadingPencilHandler?
    private var touch: UITouch?
    private var start: CGPoint = .zero

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        allowedTouchTypes = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func reset() {
        super.reset()
        touch = nil
    }

    /// Once it writes, PDFKit's own selection and scrolling let go of the Pencil.
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard touch == nil, let first = touches.first, first.type == .pencil,
              handler?.readingPencilBegan(first, event: event) == true else {
            for other in touches where other !== touch { ignore(other, for: event) }
            if touch == nil { state = .failed }
            return
        }
        touch = first
        start = first.location(in: view)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        handler?.readingPencilMoved(touch, event: event)
        if state == .possible, ReaderLinks.isStroke(from: start, to: touch.location(in: view)) {
            state = .began
        } else if state == .began || state == .changed {
            state = .changed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        if state == .possible {
            // A tap: no ink; the tap is PDFKit's.
            handler?.readingPencilCancelled()
            state = .failed
        } else {
            handler?.readingPencilEnded(touch, event: event)
            state = .ended
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch, touches.contains(touch) else { return }
        handler?.readingPencilCancelled()
        state = state == .possible ? .failed : .cancelled
    }
}

extension PDFReaderContainer {
    /// PDFKit recycles its overlays while restoring the reading position. Resolve marks
    /// from the document so VoiceOver can reach them even before the overlay is attached.
    override var accessibilityElements: [Any]? {
        get {
            var elements: [Any] = subviews.filter { !$0.isHidden && $0.alpha > 0.01 && !$0.accessibilityElementsHidden }
            guard model.tool == .select, window != nil else { return elements }
            for page in pdfView.visiblePages {
                let index = model.pdf.index(for: page)
                for mark in model.highlights(onPage: index) where screenFrame(for: mark) != nil {
                    elements.append(PDFMarkElement(reader: self, mark: mark))
                }
            }
            return elements
        }
        set {}
    }

    fileprivate func activateMark(_ mark: DocHighlight) -> Bool {
        guard model.tool == .select, let page = mark.page,
              let current = model.highlights(onPage: page).first(where: { $0.id == mark.id }) else { return false }
        model.activeHighlight = current
        return true
    }
}

private final class PDFMarkElement: UIAccessibilityElement {
    private weak var reader: PDFReaderContainer?
    private let mark: DocHighlight

    init(reader: PDFReaderContainer, mark: DocHighlight) {
        self.reader = reader
        self.mark = mark
        super.init(accessibilityContainer: reader)
        accessibilityLabel = mark.quote
        accessibilityTraits = .button
        accessibilityIdentifier = "pdf.mark"
    }

    override var accessibilityFrame: CGRect {
        get {
            guard let reader, let frame = reader.screenFrame(for: mark) else { return .zero }
            return UIAccessibility.convertToScreenCoordinates(frame, in: reader)
        }
        set {}
    }

    override func accessibilityActivate() -> Bool { reader?.activateMark(mark) ?? false }
}

extension PDFReaderContainer: UIGestureRecognizerDelegate {
    /// The word fallback listens alongside PDFKit's own recognizers.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gestureRecognizer !== twoFingerRecognizer && other !== twoFingerRecognizer
    }

    /// Presses on our overlays (highlights, notes, fields) are theirs.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === twoFingerRecognizer, overlays.values.contains(where: \.hasActivePencil) { return false }
        var view = touch.view
        while let v = view, v !== pdfView {
            if v is UIControl, gestureRecognizer === twoFingerRecognizer { return false }
            if v is PDFPageOverlayView { return gestureRecognizer === twoFingerRecognizer }
            view = v.superview
        }
        return true
    }
}
