// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import UIKit

/// PDFKit's view with our layer on every page: highlights, search hits, ink
/// and form fields (DOC-01 to DOC-04, DOC-14, DOC-15).
///
/// PDFKit draws the pages (tiled, so 1,000-page files stay fast) and handles
/// text selection; the overlay of each visible page comes from
/// `pageOverlayViewProvider`, so only pages on screen load their ink.
final class PDFReaderContainer: UIView, PDFReaderDisplay, PDFPageOverlayViewProvider {
    let pdfView = PDFView()
    private let model: PDFReaderModel
    private var overlays: [ObjectIdentifier: PDFPageOverlayView] = [:]
    private var observers: [NSObjectProtocol] = []
    private var didStart = false
    private var startPage = 0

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
        pdfView.document = model.pdf
        pdfView.minScaleFactor = pdfView.scaleFactorForSizeToFit * 0.25
        pdfView.maxScaleFactor = 8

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
        super.layoutSubviews()
        guard !didStart, bounds.width > 0 else { return }
        didStart = true
        pdfView.minScaleFactor = pdfView.scaleFactorForSizeToFit * 0.25
        if startPage > 0 {
            go(toPage: startPage, rect: nil)
            // PDFKit doesn't always post a page change for this first jump; the
            // page label and the reading position would stay on page 1.
            DispatchQueue.main.async { [weak self] in self?.pageChanged() }
        }
    }

    func setColors(background: UIColor, paper: UIColor, line: UIColor) {
        pdfView.backgroundColor = background
        MarginPDFPage.paperColor = paper
        MarginPDFPage.lineColor = line
    }

    // MARK: Notifications

    private func pageChanged() {
        guard let page = pdfView.currentPage else { return }
        model.pageDidChange(to: model.index(of: page))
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
