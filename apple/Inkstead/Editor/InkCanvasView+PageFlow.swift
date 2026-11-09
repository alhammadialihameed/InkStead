// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// Page flow (PAG-09, #198): a notebook's pages below each other in one
// scroll view, scrolling continuously. One page is live (the page view, where
// the pen writes); the pages around it show as pictures, and only those near
// the view exist, so memory stays flat in a long notebook. The live page
// changes when a scroll comes to rest, never during one, and at once when the
// pen touches another page. The layout is the core's (`PageFlow`).

extension InkCanvasView {
    /// The flow for the notebook's pages around `page`, which is `size` now
    /// (an endless page grows). A whiteboard has no flow: it is shown alone.
    func layOutFlow(around page: InkPageInfo, size: CGSize) {
        let pages = isWhiteboard ? [] : (delegate?.canvasFlowPages ?? []).filter { !$0.isWhiteboard }
        guard let live = pages.firstIndex(where: { $0.id == page.id }) else {
            flow = nil
            flowPages = []
            return
        }
        var sizes = pages.map { $0.width > 0 && $0.height > 0 ? $0.size : Units.a4 }
        sizes[live] = size
        flowPages = pages
        flow = PageFlow.layout(sizes)
    }

    /// The live page's place in the flow, in flow points.
    private var liveSlot: CGRect? {
        guard let flow, let k = flowPages.firstIndex(where: { $0.id == livePageID }), k < flow.slots.count else { return nil }
        return flow.slots[k]
    }

    /// Sizes the zoomed flow at the current zoom and puts the page view in
    /// its slot. Bounds and center, not frame: the flow carries the zoom.
    func placeFlow() {
        let size = contentSize
        let zoom = scrollView.zoomScale
        flowView.bounds = CGRect(origin: .zero, size: size)
        flowView.center = CGPoint(x: size.width * zoom / 2, y: size.height * zoom / 2)
        scrollView.contentSize = CGSize(width: size.width * zoom, height: size.height * zoom)
        pageView.frame = liveSlot ?? CGRect(origin: .zero, size: pageSize)
    }

    /// The visible part of the flow, in flow points.
    private var visibleFlowRect: CGRect {
        scrollView.convert(scrollView.bounds, to: flowView)
    }

    /// Pictures for the pages near the view; the others go.
    func updateFlowSlots() {
        guard let flow, !flowPages.isEmpty else {
            for view in flowSlotViews.values { view.removeFromSuperview() }
            flowSlotViews = [:]
            return
        }
        let visible = visibleFlowRect
        let near = flow.near(top: visible.minY, height: visible.height, margin: visible.height / 2)
        var keep = Set<String>()
        for k in near where k < flow.slots.count && flowPages[k].id != livePageID {
            let page = flowPages[k]
            keep.insert(page.id)
            let view = flowSlotViews[page.id] ?? makeSlotView(for: page)
            view.frame = flow.slots[k]
            view.show(page)
        }
        for (id, view) in flowSlotViews where !keep.contains(id) && !view.isForwarding {
            view.removeFromSuperview()
            flowSlotViews[id] = nil
        }
    }

    private func makeSlotView(for page: InkPageInfo) -> PageSlotView {
        let view = PageSlotView(frame: .zero)
        view.canvas = self
        view.backgroundColor = pageView.backgroundColor
        // Only while the page is still the size it was (an endless page is
        // trimmed when it is left).
        if let snapshot = flowSnapshot, snapshot.id == page.id,
           let k = flowPages.firstIndex(where: { $0.id == page.id }), let flow, k < flow.slots.count,
           abs(flow.slots[k].height - snapshot.size.height) < 1 {
            view.useSnapshot(snapshot.image, of: page.id)
        }
        flowView.insertSubview(view, belowSubview: pageView)
        flowSlotViews[page.id] = view
        return view
    }

    func flowDidScroll() {
        guard flow != nil else { return }
        updateFlowSlots()
        showFlowPageNumber()
    }

    /// A scroll came to rest: the page the view is on becomes live. Not while
    /// a stroke is in progress, nor after the app moved the view to a place on
    /// the live page.
    func flowDidSettle() {
        guard let flow, !flowKeepsLive, !pageView.isPenDown, !isZooming, !scrollView.isDragging else { return }
        let visible = visibleFlowRect
        let k = flow.page(atTop: visible.minY, height: visible.height)
        guard flowPages.indices.contains(k), flowPages[k].id != livePageID else { return }
        activateFlowPage(flowPages[k].id)
    }

    /// Makes a page in the flow live, where the view is: it stays exactly
    /// where it was on screen, also when the page left above it changes size
    /// (an endless page is trimmed). True when it is live now.
    @discardableResult
    func activateFlowPage(_ id: String) -> Bool {
        guard id != livePageID else { return true }
        let before = flow.flatMap { flow in flowPages.firstIndex { $0.id == id }.map { flow.slots[$0].minY } }
        isActivatingFlowPage = true
        delegate?.canvasOpenFlowPage(id)
        isActivatingFlowPage = false
        guard livePageID == id else { return false }
        if let before {
            scrollView.contentOffset.y += (pageView.frame.minY - before) * scrollView.zoomScale
        }
        return true
    }

    /// The page that is being left keeps its picture as it was drawn, until
    /// the core's picture of it is new enough.
    func keepFlowSnapshot(leavingFor page: InkPageInfo) {
        guard let leaving = livePageID, leaving != page.id, flow != nil, let image = pageView.pageImage else { return }
        flowSnapshot = (leaving, UIImage(cgImage: image), pageSize)
    }

    /// The pages changed (moved, added, removed, synced): the flow follows,
    /// and the live page stays where it is on screen.
    func refreshFlow() {
        guard !isWhiteboard, let id = livePageID, let page = delegate?.canvasFlowPages.first(where: { $0.id == id }) else { return }
        let fromLiveTop = visibleFlowRect.minY - pageView.frame.minY
        layOutFlow(around: page, size: pageSize)
        placeFlow()
        scrollView.contentOffset.y = (pageView.frame.minY + fromLiveTop) * scrollView.zoomScale
        updateFlowSlots()
    }

    /// Whether this touch would draw on a page (the core's rule): the pen,
    /// or a finger while one finger draws; not a palm, not in read mode.
    func touchDraws(_ touch: UITouch) -> Bool {
        guard let pointer = InkPageView.pointer(of: touch.type) else { return false }
        pageView.updateTouchRules()
        return pageView.touchState.model.wouldDraw(
            pointer: pointer, radius: touch.type == .direct ? touch.majorRadius : nil, atMS: touch.timestamp * 1000
        )
    }

    // MARK: Page number (PAG-09: bottom right, hidden 2 s after scrolling)

    func setUpFlowPageNumber() {
        let label = flowPageNumber
        label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
        label.textColor = .label
        label.backgroundColor = .secondarySystemBackground.withAlphaComponent(0.92)
        label.textAlignment = .center
        label.layer.cornerRadius = 12
        label.layer.cornerCurve = .continuous
        label.clipsToBounds = true
        label.alpha = 0
        label.isUserInteractionEnabled = false
        label.accessibilityIdentifier = "editor.flowPageNumber"
        addSubview(label)
    }

    private func showFlowPageNumber() {
        guard let flow, flowPages.count > 1 else { return }
        let visible = visibleFlowRect
        let k = flow.page(atTop: visible.minY, height: visible.height)
        // Counted among all pages, whiteboards too, as the title bar does.
        let all = delegate?.canvasFlowPages ?? flowPages
        guard flowPages.indices.contains(k), let number = all.firstIndex(where: { $0.id == flowPages[k].id }) else { return }
        let locale = AppSettings.shared.locale
        flowPageNumber.text = "\((number + 1).formatted(.number.locale(locale))) / \(all.count.formatted(.number.locale(locale)))"
        let size = flowPageNumber.sizeThatFits(CGSize(width: 200, height: 24))
        let width = size.width + 20
        let rtl = AppSettings.shared.isRightToLeft
        // Above the tool tray at the bottom.
        flowPageNumber.frame = CGRect(
            x: rtl ? 16 : bounds.width - width - 16, y: bounds.height - 24 - Self.trayClearance, width: width, height: 24
        )
        bringSubviewToFront(flowPageNumber)
        flowPageNumber.alpha = 1
        flowNumberHide?.cancel()
        let hide = DispatchWorkItem { [weak self] in
            guard let label = self?.flowPageNumber else { return }
            InkMotion.animate(Tokens.Motion.crossfade, { label.alpha = 0 })
        }
        flowNumberHide = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: hide)
    }
}

/// A page in the flow that is not live: its picture. The pen (or a finger
/// while one finger draws) makes it live and writes on it at once; its
/// touches go on to the page view.
final class PageSlotView: UIImageView {
    weak var canvas: InkCanvasView?
    private var pageID = ""
    private var imageKey = ""
    /// The picture is the page as it was last live, which can be newer than
    /// the core's picture of it.
    private var hasSnapshot = false
    private var forwarded: Set<ObjectIdentifier> = []
    var isForwarding: Bool { !forwarded.isEmpty }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = true
        // A palm resting on the picture must not keep the pen out (PEN-04).
        isMultipleTouchEnabled = true
        contentMode = .scaleToFill
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)
        accessibilityElementsHidden = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    func useSnapshot(_ image: UIImage, of pageID: String) {
        self.image = image
        self.pageID = pageID
        hasSnapshot = true
    }

    func show(_ page: InkPageInfo) {
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        let key = "\(page.id)-\(page.modifiedMs)"
        guard key != imageKey else { return }
        // A snapshot stays until the page's entry says it changed again.
        let keepSnapshot = hasSnapshot && pageID == page.id && imageKey.isEmpty
        pageID = page.id
        imageKey = key
        if keepSnapshot { return }
        hasSnapshot = false
        canvas?.delegate?.canvasFlowImage(page, size: bounds.size) { [weak self] image in
            guard let self, self.imageKey == key else { return }
            self.image = image
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let canvas, isForwarding || touches.contains(where: { canvas.touchDraws($0) }) else {
            super.touchesBegan(touches, with: event)
            return
        }
        let alreadyLive = isForwarding
        // Counted first: the switch must not take this view away mid-touch.
        for touch in touches { forwarded.insert(ObjectIdentifier(touch)) }
        guard alreadyLive || canvas.activateFlowPage(pageID) else {
            // The page could not be opened (gone by sync): the touch does nothing.
            for touch in touches { forwarded.remove(ObjectIdentifier(touch)) }
            return
        }
        canvas.pageView.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isForwarding, let canvas else { return super.touchesMoved(touches, with: event) }
        canvas.pageView.touchesMoved(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isForwarding, let canvas else { return super.touchesEnded(touches, with: event) }
        canvas.pageView.touchesEnded(touches, with: event)
        lift(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isForwarding, let canvas else { return super.touchesCancelled(touches, with: event) }
        canvas.pageView.touchesCancelled(touches, with: event)
        lift(touches)
    }

    private func lift(_ touches: Set<UITouch>) {
        for touch in touches { forwarded.remove(ObjectIdentifier(touch)) }
        if !isForwarding { canvas?.updateFlowSlots() }
    }
}
