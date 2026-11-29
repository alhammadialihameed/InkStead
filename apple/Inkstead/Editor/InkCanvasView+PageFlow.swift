// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// Page flow (PAG-09): a notebook's pages in one scroll view, below each
// other and scrolling continuously (#198), or side by side, one page at a
// time like a book (#199): a sideways swipe turns the page. One page is live
// (the page view, where the pen writes); the pages around it show as
// pictures, and only those near the view exist, so memory stays flat in a
// long notebook. The live page changes when a scroll comes to rest, never
// during one, and at once when the pen touches another page. The layout and
// where a swipe comes to rest are the core's (`PageFlow`).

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
        // A turned page takes its turned outline in the flow (PAG-28).
        var sizes = pages.map { $0.width > 0 && $0.height > 0 ? $0.shownSize : Units.a4 }
        sizes[live] = size
        flowPages = pages
        flow = PageFlow.layout(
            sizes, direction: delegate?.canvasFlowDirection ?? .vertical,
            rightToLeft: delegate?.canvasFlowRightToLeft ?? false
        )
        // Side by side, a swipe goes one way and comes to rest quickly.
        scrollView.isDirectionalLockEnabled = isHorizontalFlow
        scrollView.decelerationRate = isHorizontalFlow ? .fast : .normal
    }

    /// The horizontal page flow: one page at a time.
    var isHorizontalFlow: Bool { flow?.isRow == true }

    /// The live page's place in the flow.
    var liveFlowIndex: Int? { flowPages.firstIndex { $0.id == livePageID } }

    /// The live page's place in the flow, in flow points.
    private var liveSlot: CGRect? {
        guard let flow, let k = liveFlowIndex, k < flow.slots.count else { return nil }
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
        placeLivePage(in: liveSlot ?? CGRect(origin: .zero, size: pageTurn.shownSize))
    }

    /// The page view keeps the page's own size and turns about the slot's center (PAG-28):
    /// the slot has the turned outline, and UIKit maps every touch back through the turn.
    private func placeLivePage(in slot: CGRect) {
        pageView.transform = .identity
        guard pageTurn.isTurned else {
            pageView.frame = slot
            return
        }
        pageView.bounds = CGRect(origin: pageView.bounds.origin, size: pageSize)
        pageView.center = CGPoint(x: slot.midX, y: slot.midY)
        pageView.transform = pageTurn.viewTransform
    }

    /// The visible part of the flow, in flow points.
    private var visibleFlowRect: CGRect {
        scrollView.convert(scrollView.bounds, to: flowView)
    }

    /// The view along the flow (down, or across side by side), in flow points.
    private var visibleAlongFlow: (start: CGFloat, length: CGFloat) {
        let visible = visibleFlowRect
        return isHorizontalFlow ? (visible.minX, visible.width) : (visible.minY, visible.height)
    }

    /// Side by side: shows the live page from its leading edge (its right
    /// edge in a right-to-left notebook), centred when it fits; from its top
    /// when it is taller than the view, else centred like a swiped-to page.
    func showLivePageInRow() {
        guard isHorizontalFlow, let flow, let k = liveFlowIndex else { return }
        let zoom = scrollView.zoomScale
        let length = scrollView.bounds.width / max(zoom, 0.01)
        let slot = pageView.frame
        let leading = (delegate?.canvasFlowRightToLeft ?? false) ? slot.maxX - length : slot.minX
        let x = flow.rest(page: k, start: leading, length: length) * zoom
        let fits = contentSize.height * zoom <= scrollView.bounds.height - scrollView.contentInset.top - scrollView.contentInset.bottom
        let y = (fits ? 0 : slot.minY * zoom) - scrollView.contentInset.top
        scrollView.setContentOffset(CGPoint(x: x, y: y), animated: false)
    }

    /// A swipe side by side starts: on the page the view is on, which is
    /// ahead of the live page while a previous swipe still glides.
    func flowWillBeginDragging() {
        guard let flow, flow.isRow else { return }
        let view = visibleAlongFlow
        flowSwipeFrom = flow.page(atStart: view.start, length: view.length)
    }

    /// A swipe side by side lifts: where it comes to rest is the core's. Also
    /// when the two fingers of a swipe zoomed a little on the way.
    func flowWillEndDragging(velocity: CGPoint, target: UnsafeMutablePointer<CGPoint>) {
        defer { flowSwipeFrom = nil }
        guard let flow, flow.isRow, let from = flowSwipeFrom ?? liveFlowIndex else { return }
        let zoom = max(scrollView.zoomScale, 0.01)
        let visible = visibleFlowRect
        // UIKit gives points per millisecond; the core takes views per second.
        let speed = velocity.x * 1000 / max(scrollView.bounds.width, 1)
        let rest = flow.settle(from: from, start: visible.minX, projected: target.pointee.x / zoom, length: visible.width, speed: speed)
        target.pointee.x = rest.start * zoom
        flowRestX = target.pointee.x
    }

    /// A pinch or double tap side by side ended: the view comes to rest on
    /// the page it is on, never between two.
    func flowDidEndZooming() {
        // Not after the app zoomed to a place (a link, following).
        guard let flow, flow.isRow, !flowKeepsLive, !scrollView.isDragging else { return }
        let view = visibleAlongFlow
        let k = flow.page(atStart: view.start, length: view.length)
        let x = flow.rest(page: k, start: view.start, length: view.length) * scrollView.zoomScale
        if abs(x - scrollView.contentOffset.x) > 0.5 {
            scrollView.setContentOffset(CGPoint(x: x, y: scrollView.contentOffset.y), animated: true)
        } else {
            flowDidSettle()
        }
    }

    /// The live page's slot moved (an endless page before it was trimmed,
    /// the reading direction turned the row around): the view moves with it,
    /// so the page stays where it was on screen.
    func keepLivePageOnScreen(slotWas before: CGPoint) {
        let zoom = scrollView.zoomScale
        scrollView.contentOffset.x += (pageView.frame.minX - before.x) * zoom
        scrollView.contentOffset.y += (pageView.frame.minY - before.y) * zoom
    }

    /// A swipe lifted without speed: UIKit leaves the view where it is, so
    /// it moves to its rest here. True when it does.
    func flowMovesToRest() -> Bool {
        defer { flowRestX = nil }
        guard let x = flowRestX, abs(scrollView.contentOffset.x - x) > 0.5 else { return false }
        scrollView.setContentOffset(CGPoint(x: x, y: scrollView.contentOffset.y), animated: true)
        return true
    }

    /// Pictures for the pages near the view; the others go.
    func updateFlowSlots() {
        guard let flow, !flowPages.isEmpty else {
            for view in flowSlotViews.values { view.removeFromSuperview() }
            flowSlotViews = [:]
            return
        }
        let view = visibleAlongFlow
        let near = flow.near(start: view.start, length: view.length, margin: view.length / 2)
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
        readAheadFlowPage()
    }

    /// While a scroll moves, the page it is on is read ahead when it is not
    /// the live page: it becomes live if the scroll rests there (#180).
    private func readAheadFlowPage() {
        guard let flow, !flowKeepsLive, scrollView.isDragging || scrollView.isDecelerating else { return }
        let view = visibleAlongFlow
        let k = flow.page(atStart: view.start, length: view.length)
        guard flowPages.indices.contains(k), flowPages[k].id != livePageID else { return }
        delegate?.canvasPrefetchFlowPage(flowPages[k].id)
    }

    /// A scroll came to rest: the page the view is on becomes live. Not while
    /// a stroke is in progress, nor after the app moved the view to a place on
    /// the live page.
    func flowDidSettle() {
        guard let flow, !flowKeepsLive, !pageView.isPenDown, !isZooming, !scrollView.isDragging else { return }
        let view = visibleAlongFlow
        let k = flow.page(atStart: view.start, length: view.length)
        guard flowPages.indices.contains(k), flowPages[k].id != livePageID else { return }
        activateFlowPage(flowPages[k].id)
    }

    /// Makes a page in the flow live, where the view is: it stays exactly
    /// where it was on screen, also when the page left before it changes size
    /// (an endless page is trimmed). True when it is live now.
    @discardableResult
    func activateFlowPage(_ id: String) -> Bool {
        guard id != livePageID else { return true }
        let before = flow.flatMap { flow in flowPages.firstIndex { $0.id == id }.map { flow.slots[$0].origin } }
        isActivatingFlowPage = true
        delegate?.canvasOpenFlowPage(id)
        isActivatingFlowPage = false
        guard livePageID == id else { return false }
        if let before { keepLivePageOnScreen(slotWas: before) }
        return true
    }

    /// The page that is being left keeps its picture as it was drawn, until
    /// the core's picture of it is new enough.
    func keepFlowSnapshot(leavingFor page: InkPageInfo) {
        // A turned page's picture is not turned: its slot waits for the core's turned one.
        guard let leaving = livePageID, leaving != page.id, flow != nil, !pageTurn.isTurned,
              let image = pageView.pageImage else { return }
        flowSnapshot = (leaving, UIImage(cgImage: image), pageSize)
    }

    /// The pages changed (moved, added, removed, synced): the flow follows,
    /// and the live page stays where it is on screen. When the notebook's
    /// page flow changed (here or synced), the view fits the live page anew.
    func refreshFlow() {
        guard !isWhiteboard, let id = livePageID, let page = delegate?.canvasFlowPages.first(where: { $0.id == id }) else { return }
        let wasPaged = isHorizontalFlow
        let visible = visibleFlowRect
        let fromLive = CGPoint(x: visible.minX - pageView.frame.minX, y: visible.minY - pageView.frame.minY)
        layOutFlow(around: page, size: pageTurn.shownSize)
        placeFlow()
        if isHorizontalFlow != wasPaged {
            refit()
        } else {
            let zoom = scrollView.zoomScale
            scrollView.contentOffset = CGPoint(x: (pageView.frame.minX + fromLive.x) * zoom, y: (pageView.frame.minY + fromLive.y) * zoom)
        }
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
        // 13 pt at the standard size, growing with the text size up to 20 (DS-4): a chip over the page, so it stops
        // there rather than cover the writing.
        label.font = UIFontMetrics(forTextStyle: .footnote)
            .scaledFont(for: .monospacedDigitSystemFont(ofSize: 13, weight: .semibold), maximumPointSize: 20)
        label.adjustsFontForContentSizeCategory = true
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

    /// Shows the number of the page in view, or of `pageID` when a page was just opened from
    /// elsewhere (the overview, the page panel, a link): the view may not have reached it yet,
    /// and the number must say what the title bar says.
    func showFlowPageNumber(for pageID: String? = nil) {
        guard let flow, flowPages.count > 1 else { return }
        let view = visibleAlongFlow
        let k = flow.page(atStart: view.start, length: view.length)
        // Counted among all pages, whiteboards too, as the title bar does.
        let all = delegate?.canvasFlowPages ?? flowPages
        let id = pageID ?? (flowPages.indices.contains(k) ? flowPages[k].id : nil)
        guard let id, let number = all.firstIndex(where: { $0.id == id }) else { return }
        // The title bar names the page the chip shows: told when it changes, not on every frame.
        if id != flowVisiblePageID {
            flowVisiblePageID = id
            delegate?.canvasFlowVisiblePage(id)
        }
        let locale = AppSettings.shared.locale
        let text = "\((number + 1).formatted(.number.locale(locale))) / \(all.count.formatted(.number.locale(locale)))"
        // Called on every scroll frame: the label is measured and placed only when its text or the view's size
        // changed (#180: no layout work per frame while scrolling).
        // The height follows the font (24 at the standard size), so a larger text size isn't cut off.
        let height = max(24, ceil(flowPageNumber.font.lineHeight) + 8)
        let placement = CGSize(width: bounds.width, height: bounds.height)
        if text != flowPageNumber.text || placement != flowNumberPlacement || height != flowNumberHeight {
            flowPageNumber.text = text
            flowNumberPlacement = placement
            flowNumberHeight = height
            let size = flowPageNumber.sizeThatFits(CGSize(width: 240, height: height))
            let width = size.width + 20
            let rtl = AppSettings.shared.isRightToLeft
            flowPageNumber.layer.cornerRadius = height / 2
            // Above the tool tray at the bottom.
            flowPageNumber.frame = CGRect(
                x: rtl ? 16 : bounds.width - width - 16, y: bounds.height - height - Self.trayClearance, width: width, height: height
            )
        }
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
    /// The bounds the shadow path was made for.
    private var shadowBounds: CGRect = .null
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
        layer.shadowColor = UIColor.black.cgColor // ink-native: a UIKit layer shadow, black as every InkDesign shadow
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
        // The shadow's path only when the page's size changed: show runs for every nearby page on every scroll
        // frame (#180).
        if shadowBounds != bounds {
            shadowBounds = bounds
            layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        }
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
