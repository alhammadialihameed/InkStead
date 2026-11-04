// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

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
    private let model: PDFReaderModel
    private var overlays: [ObjectIdentifier: PDFPageOverlayView] = [:]
    private var observers: [NSObjectProtocol] = []
    private var didStart = false
    private var startPage = 0
    /// The width and fit scale the pages were last laid out for.
    private var laidOutWidth: CGFloat = 0
    private var laidOutFit: CGFloat = 0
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

    init(model: PDFReaderModel, startPage: Int) {
        self.model = model
        self.startPage = startPage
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
        addSubview(pdfView)
        NSLayoutConstraint.activate([
            pdfView.leadingAnchor.constraint(equalTo: leadingAnchor),
            pdfView.trailingAnchor.constraint(equalTo: trailingAnchor),
            pdfView.topAnchor.constraint(equalTo: topAnchor),
            pdfView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        // DOC-01: continuous vertical by default; zoom 25 % to 800 %.
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayDirection = .vertical
        pdfView.displaysPageBreaks = true
        pdfView.pageBreakMargins = UIEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        pdfView.autoScales = true
        pdfView.pageShadowsEnabled = true
        pdfView.pageOverlayViewProvider = self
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
        model.display = self
        applyToolMode()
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
        let widthChanges = didStart && bounds.width > 0 && abs(bounds.width - laidOutWidth) > 0.5
        if widthChanges, !isResizing {
            // The spot from before the resize; read now it may already be off.
            stableAnchor = stableAnchor ?? centerAnchor()
            isResizing = true
        }
        let anchor = widthChanges ? stableAnchor : nil
        super.layoutSubviews()
        if widthChanges {
            widthChanged(keeping: anchor)
            settleResize(on: anchor)
        }
        guard !didStart, bounds.width > 0 else { return }
        didStart = true
        laidOutWidth = bounds.width
        laidOutFit = pdfView.scaleFactorForSizeToFit
        pdfView.minScaleFactor = pdfView.scaleFactorForSizeToFit * 0.25
        if startPage > 0 {
            go(toPage: startPage, rect: nil)
        }
        // PDFKit doesn't always post a page change for this first jump; the
        // page label and the reading position would stay on page 1.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.stableAnchor = self.centerAnchor()
            self.pageChanged()
            self.scrollObservation = self.pdfView.firstSubview(of: UIScrollView.self)?
                .observe(\.contentOffset, options: []) { [weak self] _, _ in
                    MainActor.assumeIsolated { self?.scrolled() }
                }
        }
    }

    /// The page that takes most of the view and the middle of the part of
    /// it on screen, in page space. Put back in the middle after a resize,
    /// that page stays the one mostly on screen.
    private func centerAnchor() -> (page: PDFPage, point: CGPoint)? {
        guard pdfView.bounds.height > 0, let index = visiblePageIndex(), let page = model.pdf.page(at: index) else { return nil }
        let shown = pdfView.convert(page.bounds(for: pdfView.displayBox), from: page).intersection(pdfView.bounds)
        guard !shown.isNull else { return nil }
        return (page, pdfView.convert(CGPoint(x: pdfView.bounds.midX, y: shown.midY), to: page))
    }

    /// The sidebar opened or closed, or the window changed size. PDFKit
    /// keeps the old scale, so the pages would run under the sidebar: fit
    /// them to the new width again, or keep the person's zoom relative to it,
    /// on the same spot of the same page.
    private func widthChanged(keeping anchor: (page: PDFPage, point: CGPoint)?) {
        pdfView.layoutIfNeeded()
        let destination = anchor == nil ? pdfView.currentDestination : nil
        let fit = pdfView.scaleFactorForSizeToFit
        guard fit > 0 else { return }
        pdfView.minScaleFactor = fit * 0.25
        if pdfView.autoScales {
            // Setting it again makes PDFKit fit the pages to the new width.
            pdfView.autoScales = false
            pdfView.autoScales = true
        } else if laidOutFit > 0 {
            pdfView.scaleFactor = PDFFit.rescaled(pdfView.scaleFactor, oldFit: laidOutFit, newFit: fit)
        }
        laidOutWidth = bounds.width
        laidOutFit = fit
        if let anchor {
            pdfView.layoutIfNeeded()
            restore(anchor)
        } else if let destination {
            pdfView.go(to: destination)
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
        guard !isResizing else { return }
        stableAnchor = centerAnchor()
        pageChanged()
        if model.textSelection != nil { updateSelectionFrame() }
    }

    /// Where the selection is in this view, for the selection menu.
    private func updateSelectionFrame() {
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
        guard let scrollView = pdfView.firstSubview(of: UIScrollView.self) else { return }
        let spot = pdfView.convert(anchor.point, from: anchor.page)
        let delta = spot.y - pdfView.bounds.midY
        let maxY = max(scrollView.contentSize.height + scrollView.adjustedContentInset.bottom - scrollView.bounds.height,
                       -scrollView.adjustedContentInset.top)
        var offset = scrollView.contentOffset
        offset.y = min(max(offset.y + delta, -scrollView.adjustedContentInset.top), maxY)
        scrollView.setContentOffset(offset, animated: false)
    }

    func setColors(background: UIColor, paper: UIColor, line: UIColor) {
        pdfView.backgroundColor = background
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
        let frames = pdfView.visiblePages.map { page in
            (model.index(of: page), pdfView.convert(page.bounds(for: pdfView.displayBox), from: page))
        }
        return PDFVisiblePage.mostVisible(frames, in: pdfView.bounds)
    }

    private func selectionChanged() {
        guard model.tool == .select, let selection = pdfView.currentSelection, !(selection.string ?? "").isEmpty else {
            if model.textSelection != nil { model.textSelection = nil }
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
    }

    @objc private func longPressed(_ recognizer: UILongPressGestureRecognizer) {
        guard recognizer.state == .began, model.tool == .select else { return }
        let point = recognizer.location(in: pdfView)
        // Give PDFKit's own selection a moment first; only step in when it found nothing.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, (self.pdfView.currentSelection?.string ?? "").isEmpty,
                  let page = self.pdfView.page(for: point, nearest: false),
                  let word = Self.word(on: page, at: self.pdfView.convert(point, to: page)) else { return }
            self.pdfView.setCurrentSelection(word, animate: false)
        }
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
    }

    /// Margins changed: PDFKit has to measure the pages again.
    func reloadLayout() {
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
    }

    func clearTextSelection() {
        pdfView.clearSelection()
    }

    /// Pen tools take the pencil from PDFKit; one finger still scrolls (DOC-02).
    func applyToolMode() {
        let drawing = model.tool.capturesPencil
        pdfView.isInMarkupMode = drawing
        if let pan = pdfView.firstSubview(of: UIScrollView.self)?.panGestureRecognizer {
            let fingers = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
            let all = [UITouch.TouchType.direct, .indirect, .pencil, .indirectPointer].map { NSNumber(value: $0.rawValue) }
            // The Excerpt Pen takes fingers too, so the page holds still while dragging.
            pan.allowedTouchTypes = model.tool == .excerpt ? [] : (drawing ? fingers : all)
            // With finger drawing on, two fingers scroll.
            pan.minimumNumberOfTouches = drawing && model.fingerDraws ? 2 : 1
        }
        for overlay in overlays.values { overlay.toolChanged() }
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
        overlay.zoomChanged(pdfView.scaleFactor)
        overlay.reload()
    }

    func pdfView(_ pdfView: PDFView, willEndDisplayingOverlayView overlayView: UIView, for page: PDFPage) {
        // Pages far off screen let go of their layers (DOC-14).
        overlays[ObjectIdentifier(page)] = nil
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

/// The PDF view for SwiftUI.
struct PDFReaderRepresentable: UIViewRepresentable {
    let model: PDFReaderModel
    let startPage: Int

    @Environment(\.inkColors) private var colors

    func makeUIView(context: Context) -> PDFReaderContainer {
        let view = PDFReaderContainer(model: model, startPage: startPage)
        view.setColors(background: UIColor(colors.surfaceSunken), paper: UIColor(colors.page), line: UIColor(colors.templateLine))
        return view
    }

    func updateUIView(_ view: PDFReaderContainer, context: Context) {
        view.setColors(background: UIColor(colors.surfaceSunken), paper: UIColor(colors.page), line: UIColor(colors.templateLine))
    }
}

extension PDFReaderContainer: UIGestureRecognizerDelegate {
    /// The word fallback listens alongside PDFKit's own recognizers.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        true
    }

    /// Presses on our overlays (highlights, notes, fields) are theirs.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var view = touch.view
        while let v = view, v !== pdfView {
            if v is PDFPageOverlayView { return false }
            view = v.superview
        }
        return true
    }
}
