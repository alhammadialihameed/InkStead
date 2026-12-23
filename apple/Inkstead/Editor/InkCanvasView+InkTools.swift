// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// M10 on the canvas: the held finger (PEN-31), the fill's brush ring
// (PEN-32) and the live math answers (AUD-21). The page view calls these;
// the rules come from the core.

extension InkCanvasDelegate {
    var fingerModifierSettings: FingerModifierSettings { FingerModifierSettings(enabled: false) }
    var highlighterFills: Bool { false }
    func canvasBeginFill(at point: CGPoint) -> FillStrokeBackend? { nil }
    func canvasCommitFill(_ fill: FillStrokeBackend, style: InkStyle) -> InkPageChange? { nil }
    func canvasLiveMathTapped(_ line: LiveMathLine, rect: CGRect) {}
}

/// The touches of one page view: the core's touch model (ADR 0001), an id
/// per touch and what the held finger gives the current tool. On the main
/// actor: it reads the touches' phase and window.
@MainActor
final class PageTouchState {
    let model = PageTouches.makeModel()
    private var ids: [ObjectIdentifier: UInt64] = [:]
    /// The touches by id, held weakly: one UIKit has let go of shows here as gone or ended.
    private var touches: [UInt64: WeakTouch] = [:]
    /// Where (window points) and when each touch landed, for a tap on the chip.
    private var landings: [UInt64: (at: CGPoint, time: TimeInterval)] = [:]
    private var next: UInt64 = 1
    /// The behavior the held finger gives the current tool, while held.
    var behavior: FingerBehavior = .nothing
    /// The tool that was on when the finger was held: another tool lets it go.
    var heldTool: EditorTool?

    var isHeld: Bool { model.heldFinger != nil }

    func id(for touch: UITouch) -> UInt64 {
        let key = ObjectIdentifier(touch)
        if let id = ids[key] { return id }
        defer { next += 1 }
        ids[key] = next
        touches[next] = WeakTouch(touch)
        landings[next] = (touch.location(in: nil), touch.timestamp)
        return next
    }

    /// A touch that lifts at `point` (window points) at `time` was a tap: short and still, as the core's finger tap
    /// (FINGER_TAP_MS, MOVE_LIMIT_PT). A scroll, a long rest or an unknown touch is not.
    func wasTap(_ touch: UITouch, at point: CGPoint, time: TimeInterval) -> Bool {
        guard let id = ids[ObjectIdentifier(touch)], let landing = landings[id] else { return false }
        return Self.isTap(from: landing.at, at: landing.time, to: point, at: time)
    }

    static func isTap(from start: CGPoint, at startTime: TimeInterval, to end: CGPoint, at endTime: TimeInterval) -> Bool {
        endTime - startTime <= 0.5 && hypot(end.x - start.x, end.y - start.y) <= 10
    }

    func knows(_ touch: UITouch) -> Bool { ids[ObjectIdentifier(touch)] != nil }

    func forget(_ touch: UITouch) {
        if let id = ids.removeValue(forKey: ObjectIdentifier(touch)) {
            touches[id] = nil
            landings[id] = nil
        }
    }

    /// Cancels the touches the model still has down whose end never reached the page (PEN-31: a held
    /// finger stayed down and every stroke came out straight until the page closed). See `isLost`. `keep` names
    /// model touches without a UITouch (the zoom window's pen). `now` is the event's time (s, the touches' clock).
    /// Returns how many it cancelled.
    @discardableResult
    func dropLostTouches(alive: Set<UITouch>?, now: TimeInterval, keep: Set<UInt64> = []) -> Int {
        var dropped = 0
        for id in model.downIDs where !keep.contains(id) {
            let touch = touches[id]?.touch
            guard PageTouchState.isLost(touch, alive: alive, now: now) else { continue }
            _ = model.touch(id: id, pointer: .finger, phase: .cancel, at: .zero, radius: nil, timeMS: now * 1000, onObject: false)
            touches[id] = nil
            landings[id] = nil
            if let touch { ids.removeValue(forKey: ObjectIdentifier(touch)) } else { ids = ids.filter { $0.value != id } }
            dropped += 1
        }
        if !isHeld { behavior = .nothing }
        return dropped
    }

    /// How long an ended touch may wait for its end to reach the page (s): a tap recognizer that delays touches
    /// ended holds it back about 0.3 s, and UIKit can send the next Began first.
    static let lateEnd: TimeInterval = 1

    /// Whether a touch the model has down is gone for UIKit: released, or ended or cancelled more than `lateEnd`
    /// before `now` (its end is no longer on its way), or out of its window, or not among `alive` (the event's
    /// touches, when there is an event). An end still on its way is kept, so a quick tap before the pen is not lost.
    static func isLost(_ touch: UITouch?, alive: Set<UITouch>?, now: TimeInterval) -> Bool {
        guard let touch else { return true }
        if touch.phase == .ended || touch.phase == .cancelled { return now - touch.timestamp > lateEnd }
        if touch.window == nil { return true }
        if let alive, !alive.contains(touch) { return true }
        return false
    }

    /// The held finger lets go without lifting (a tap on the chip, another tool): until it lifts it is a palm.
    @discardableResult
    func letGoHeldFinger(atMS now: Double) -> Bool {
        behavior = .nothing
        heldTool = nil
        return model.letGoHeldFinger(atMS: now)
    }

    func reset() {
        model.reset()
        ids.removeAll()
        touches.removeAll()
        landings.removeAll()
        behavior = .nothing
        heldTool = nil
    }
}

/// A touch held without keeping it: UIKit owns touches.
struct WeakTouch {
    weak var touch: UITouch?

    init(_ touch: UITouch) { self.touch = touch }
}

extension FingerBehavior {
    /// The chip's name (flow 12, chip A1).
    func title(eraser: EraserMode) -> String {
        switch self {
        case .fill: CanvasL10n.tr("Fill")
        case .straightLine: CanvasL10n.tr("Straight line")
        case .otherEraser: eraser == .precise ? CanvasL10n.tr("Whole stroke") : CanvasL10n.tr("Precise")
        case .addToSelection: CanvasL10n.tr("Add to selection")
        case .removeFromSelection: CanvasL10n.tr("Take from selection")
        case .keepProportions: CanvasL10n.tr("Keep proportions")
        case .fromCenter: CanvasL10n.tr("From the center")
        case .nothing: CanvasL10n.tr("Nothing")
        }
    }

    var symbol: String {
        switch self {
        case .fill: "drop.fill"
        case .straightLine: "line.diagonal"
        case .otherEraser: "eraser"
        case .addToSelection: "plus.circle"
        case .removeFromSelection: "minus.circle"
        case .keepProportions: "square"
        case .fromCenter: "smallcircle.filled.circle"
        case .nothing: "hand.raised"
        }
    }
}

/// The pill just above the held finger: the behavior's icon in the accent
/// color and its name. It shifts inward near the screen edge.
final class ModifierChipView: UIView {
    private let icon = UIImageView()
    private let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .secondarySystemGroupedBackground
        layer.cornerRadius = 18
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        layer.borderColor = UIColor.separator.cgColor
        layer.shadowColor = UIColor.black.cgColor // ink-native: a UIKit layer shadow, black as every InkDesign shadow
        layer.shadowOpacity = 0.14
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 6)
        // Touches go through to the page, so the pen still writes over the chip; a finger tap on it is read there
        // (InkPageView.fingerTappedChip) and turns the held finger off, as VoiceOver's activate does.
        isUserInteractionEnabled = false
        icon.tintColor = .tintColor
        icon.contentMode = .scaleAspectFit
        icon.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        // A fixed-size font ignores adjustsFontForContentSizeCategory: scaled from 15 pt, up to 22 so the chip still
        // fits its 36 pt height over the finger (DS-4).
        label.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 15, weight: .semibold), maximumPointSize: 22)
        label.textColor = .label
        label.adjustsFontForContentSizeCategory = true
        let stack = UIStackView(arrangedSubviews: [icon, label])
        stack.spacing = 6
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 36),
        ])
        isAccessibilityElement = true
        accessibilityTraits = [.updatesFrequently, .button]
        accessibilityHint = CanvasL10n.tr("Turns it off.")
        accessibilityIdentifier = "canvas.fingerChip"
    }

    /// A tap on the chip (VoiceOver's activate): the pen goes back to its normal behavior.
    var onTurnOff: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        onTurnOff?()
        return onTurnOff != nil
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ behavior: FingerBehavior, eraser: EraserMode) {
        icon.image = UIImage(systemName: behavior.symbol)
        label.text = behavior.title(eraser: eraser)
        accessibilityLabel = label.text
    }

    /// Where the chip goes for a finger at `point` in `bounds`: centered
    /// just above the fingertip (about 23 pt) with a small gap, moved inward
    /// so it stays whole near the sides, and below the finger when the top
    /// leaves no room (T2).
    static func frame(fitting width: CGFloat, above point: CGPoint, in bounds: CGRect, topInset: CGFloat) -> CGRect {
        let width = min(max(width, 60), bounds.width - 16)
        var frame = CGRect(x: point.x - width / 2, y: point.y - 23 - 12 - 36, width: width, height: 36)
        frame.origin.x = min(max(frame.minX, 8), bounds.width - width - 8)
        if frame.minY < topInset + 4 { frame.origin.y = point.y + 23 + 12 }
        return frame
    }
}

extension InkCanvasView {
    private static let chipTag = 0x4D31
    private static let cardTag = 0x4D32
    private static let fingerRingTag = 0x4D33

    /// Shows the chip above `point` (canvas coordinates), shifted inward so it
    /// stays whole.
    func showModifierChip(_ behavior: FingerBehavior, eraser: EraserMode, above point: CGPoint) {
        let chip = (viewWithTag(Self.chipTag) as? ModifierChipView) ?? {
            let chip = ModifierChipView()
            chip.tag = Self.chipTag
            chip.alpha = 0
            addSubview(chip)
            return chip
        }()
        chip.show(behavior, eraser: eraser)
        chip.onTurnOff = { [weak self] in self?.pageView.letGoHeldFinger() }
        showFingerRing(at: point)
        let size = chip.systemLayoutSizeFitting(CGSize(width: 320, height: 36))
        chip.frame = ModifierChipView.frame(fitting: size.width, above: point, in: bounds, topInset: safeAreaInsets.top)
        bringSubviewToFront(chip)
        if chip.alpha < 1 {
            InkMotion.animate(Tokens.Motion.crossfade) { chip.alpha = 1 }
            UIAccessibility.post(notification: .announcement, argument: chip.accessibilityLabel)
        }
    }

    /// The soft ring under the held finger (f12_chip): 44 pt across, the accent at a quarter, so the hand sees which
    /// finger the page is reading. Not hittable and hidden from VoiceOver; the chip says it.
    private func showFingerRing(at point: CGPoint) {
        let ring = viewWithTag(Self.fingerRingTag) ?? {
            let ring = UIView(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
            ring.tag = Self.fingerRingTag
            ring.isUserInteractionEnabled = false
            ring.isAccessibilityElement = false
            ring.layer.cornerRadius = 22
            ring.backgroundColor = tintColor.withAlphaComponent(0.25)
            ring.alpha = 0
            addSubview(ring)
            return ring
        }()
        ring.center = point
        if ring.alpha < 1 { InkMotion.animate(Tokens.Motion.crossfade) { ring.alpha = 1 } }
    }

    /// Whether the chip shows at `point` (window points): a finger tap there turns the held finger off.
    func modifierChipContains(windowPoint point: CGPoint) -> Bool {
        guard let chip = viewWithTag(Self.chipTag), chip.alpha > 0 else { return false }
        return chip.frame.insetBy(dx: -8, dy: -8).contains(convert(point, from: nil))
    }

    /// The tool changed: a held finger lets go, so the chip never shows the old tool's behavior.
    func toolChanged() {
        pageView.letGoHeldFinger()
    }

    /// Fades the chip and the ring out (the finger lifted).
    func hideModifierChip() {
        if let ring = viewWithTag(Self.fingerRingTag) {
            InkMotion.animate(Tokens.Motion.crossfade, { ring.alpha = 0 }, completion: {
                if ring.alpha == 0 { ring.removeFromSuperview() }
            })
        }
        guard let chip = viewWithTag(Self.chipTag) else { return }
        InkMotion.animate(Tokens.Motion.crossfade, { chip.alpha = 0 }, completion: {
            if chip.alpha == 0 { chip.removeFromSuperview() }
        })
    }

    /// Opens a card under `pageRect` (page points), like the answer card of
    /// live math (flow 12, card A1). A tap elsewhere closes it.
    func showCard<Content: View>(_ content: Content, under pageRect: CGRect) {
        closeCard()
        // The card lives outside the SwiftUI tree: it gets the app's theme here (light, dark, contrast, e-ink).
        let host = UIHostingController(rootView: content.inkThemed())
        host.view.backgroundColor = .clear
        host.view.tag = Self.cardTag
        let anchor = pageView.convert(pageRect, to: self)
        let width = min(440, bounds.width - 24)
        let size = host.sizeThatFits(in: CGSize(width: width, height: 600))
        var frame = CGRect(x: anchor.minX, y: anchor.maxY + 8, width: width, height: size.height)
        frame.origin.x = min(max(frame.minX, 12), bounds.width - width - 12)
        if frame.maxY > bounds.height - safeAreaInsets.bottom - 90 {
            frame.origin.y = max(safeAreaInsets.top + 8, anchor.minY - size.height - 8)
        }
        host.view.frame = frame
        addSubview(host.view)
        host.view.accessibilityViewIsModal = false
        UIAccessibility.post(notification: .layoutChanged, argument: host.view)
        objc_setAssociatedObject(self, &cardHostKey, host, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    func closeCard() {
        viewWithTag(Self.cardTag)?.removeFromSuperview()
        objc_setAssociatedObject(self, &cardHostKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }

    var isShowingCard: Bool { viewWithTag(Self.cardTag) != nil }
}

nonisolated(unsafe) private var cardHostKey: UInt8 = 0

/// The answers, highlights and errors of live math, in page points
/// (flow 12: live math A1, errors A1).
final class LiveMathLayer: CALayer {
    /// Where each shown answer is, for taps.
    private(set) var answerRects: [(line: LiveMathLine, rect: CGRect)] = []
    private var reading = LiveMathReading()

    // ink-content-begin: live math writes its answers, names and warnings on the page, the same on every page
    static let accentTint = UIColor(red: 0, green: 0.408, blue: 0.478, alpha: 0.14)
    // The answers in ink blue #1F5FBF and problems in #7D4F00 on a warm plate #FBEFD6: 4.5:1 or more on white paper
    // (flow 12, live math A1). With Increase Contrast, #17478F and #553300.
    static var answerBlue: UIColor { highContrast ? UIColor(hexValue: 0x17478F) : UIColor(hexValue: 0x1F5FBF) }
    static var warning: UIColor { highContrast ? UIColor(hexValue: 0x553300) : UIColor(hexValue: 0x7D4F00) }
    static let warmPlate = UIColor(hexValue: 0xFBEFD6)
    // ink-content-end

    override init() {
        super.init()
        anchorPoint = .zero
        position = .zero
    }

    override init(layer: Any) { super.init(layer: layer) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    private static var highContrast: Bool { UIAccessibility.isDarkerSystemColorsEnabled }

    /// The answer font on the page.
    static func font(size: CGFloat) -> UIFont {
        // The UI font, not a handwriting one: an answer is the app's, not the user's ink (Ali, live math (5);
        // live-math-answer.json). Medium weight keeps it solid beside handwriting.
        .systemFont(ofSize: size, weight: .medium)
    }

    /// The handwriting look Keep as ink turns an answer into: then it is ink on the page.
    static func inkFont(size: CGFloat) -> UIFont {
        UIFont(name: "Noteworthy-Light", size: size) ?? .italicSystemFont(ofSize: size)
    }

    /// Draws a reading. `hidden` lines show no answer; `flash` lines and the
    /// `changed` names flash once in a warm tint.
    func show(_ reading: LiveMathReading, hidden: Set<Int>, flash: Bool, answerColor: UIColor? = nil) {
        self.reading = reading
        sublayers?.forEach { $0.removeFromSuperlayer() }
        answerRects = []
        guard reading.on else { return }
        let resolvedAnswerColor = answerColor ?? Self.answerBlue
        let scale = UIScreen.main.scale * 3
        let names = CAShapeLayer()
        names.fillColor = Self.accentTint.cgColor
        let namePath = CGMutablePath()
        // What changed: the changed name in a dashed ring, the answers it updated in solid rings (flow 12, what changed).
        let flashPath = CGMutablePath()
        let updatedPath = CGMutablePath()
        for line in reading.lines {
            if let span = line.nameSpan {
                namePath.addRoundedRect(in: span.insetBy(dx: -3, dy: -1), cornerWidth: 5, cornerHeight: 5)
                if flash, let name = line.name, reading.changed.contains(name) {
                    flashPath.addRoundedRect(in: span.insetBy(dx: -3, dy: -1), cornerWidth: 5, cornerHeight: 5)
                }
            }
            if line.duplicates.isEmpty == false, let span = line.nameSpan {
                // Both declarations of a name are marked (AUD-21).
                let mark = CAShapeLayer()
                mark.path = UIBezierPath(roundedRect: span.insetBy(dx: -3, dy: -1), cornerRadius: 5).cgPath
                mark.fillColor = nil
                mark.strokeColor = Self.warning.cgColor
                mark.lineWidth = 1.2
                mark.lineDashPattern = [2, 2]
                addSublayer(mark)
            }
            guard line.showsAnswer || line.isError, !hidden.contains(line.line) else { continue }
            let height = max(line.bbox.height, 14)
            let font = Self.font(size: height * 0.78)
            let text = line.shown
            let color = line.isError ? Self.warning : resolvedAnswerColor
            let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
            let size = attributed.size()
            let origin = line.showsAnswer ? CGPoint(x: line.answerAt.x + 6, y: line.bbox.minY)
                                          : CGPoint(x: line.bbox.maxX + 10, y: line.bbox.minY)
            let rect = CGRect(origin: origin, size: CGSize(width: ceil(size.width) + 2, height: height))
            if flash, reading.updated.contains(line.line) {
                updatedPath.addRoundedRect(in: rect.insetBy(dx: -4, dy: -2), cornerWidth: 6, cornerHeight: 6)
            }
            if line.isError {
                // "?", "Loop" and "Undefined" sit on a warm plate (live-math-answer.json).
                let plate = CAShapeLayer()
                plate.path = UIBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -1), cornerRadius: 5).cgPath
                plate.fillColor = Self.warmPlate.cgColor
                addSublayer(plate)
            }
            let textLayer = CATextLayer()
            textLayer.string = attributed
            textLayer.contentsScale = scale
            textLayer.frame = CGRect(x: rect.minX, y: rect.midY - size.height / 2, width: rect.width, height: size.height)
            addSublayer(textLayer)
            if line.isError {
                // "?" and "Loop": the warning color with a dotted underline.
                let underline = CAShapeLayer()
                let p = CGMutablePath()
                p.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                underline.path = p
                underline.strokeColor = Self.warning.cgColor
                underline.lineWidth = 1.2
                underline.lineDashPattern = [1.5, 2.5]
                underline.lineCap = .round
                addSublayer(underline)
            }
            answerRects.append((line, rect))
        }
        names.path = namePath
        insertSublayer(names, at: 0)
        if !flashPath.isEmpty || !updatedPath.isEmpty {
            let rings = CALayer()
            let changed = CAShapeLayer()
            changed.path = flashPath
            changed.fillColor = nil
            changed.strokeColor = Self.warning.cgColor
            changed.lineWidth = 1.5
            changed.lineDashPattern = [3, 2]
            let updated = CAShapeLayer()
            updated.path = updatedPath
            updated.fillColor = nil
            updated.strokeColor = resolvedAnswerColor.cgColor
            updated.lineWidth = 1.5
            rings.addSublayer(changed)
            rings.addSublayer(updated)
            addSublayer(rings)
            // About 2.5 s, then they fade. A fade, no pulse, so it shows under Reduce Motion too.
            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [1, 1, 0]
            fade.keyTimes = [0, 0.8, 1]
            fade.duration = 2.5
            rings.opacity = 0
            rings.add(fade, forKey: "changed")
        }
    }

    /// The answer at a page point, if any.
    func answer(at point: CGPoint) -> (line: LiveMathLine, rect: CGRect)? {
        answerRects.first { Self.tapRect($0.rect).contains(point) }
    }

    /// An answer's tap area: at least 44 points wide and high, even for "?" (QA-12-1).
    static func tapRect(_ rect: CGRect) -> CGRect {
        let grown = rect.insetBy(dx: -6, dy: -6)
        return grown.insetBy(dx: min(0, (grown.width - 44) / 2), dy: min(0, (grown.height - 44) / 2))
    }

    /// Rings the tapped answer (answer card A1).
    func ring(_ rect: CGRect?) {
        sublayers?.first { $0.name == "ring" }?.removeFromSuperlayer()
        guard let rect else { return }
        let ring = CAShapeLayer()
        ring.name = "ring"
        ring.path = UIBezierPath(roundedRect: rect.insetBy(dx: -4, dy: -3), cornerRadius: 6).cgPath
        ring.fillColor = nil
        ring.strokeColor = UIColor.tintColor.cgColor
        ring.lineWidth = 1.5
        addSublayer(ring)
    }
}

enum LiveMathInk {
    /// The answer as strokes in a handwriting font: each dark run of each row
    /// becomes one stroke of a thin pen (Keep as ink, AUD-21 step 6).
    static func strokes(_ text: String, at origin: CGPoint, height: CGFloat, step: CGFloat) -> [[InkSample]] {
        let font = LiveMathLayer.inkFont(size: height * 0.78)
        let scale = max(1, 1 / max(step, 0.25))
        let attributed = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: UIColor.black]) // ink-content: the answer drawn in black only to find its dark runs, never shown
        let size = attributed.size()
        let width = Int(ceil(size.width * scale)), rows = Int(ceil(size.height * scale))
        guard width > 0, rows > 0,
              let context = CGContext(data: nil, width: width, height: rows, bitsPerComponent: 8, bytesPerRow: width,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return [] }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: rows))
        UIGraphicsPushContext(context)
        context.translateBy(x: 0, y: CGFloat(rows))
        context.scaleBy(x: scale, y: -scale)
        attributed.draw(at: .zero)
        UIGraphicsPopContext()
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return [] }
        let top = origin.y + (height - size.height) / 2
        var strokes: [[InkSample]] = []
        var t: UInt32 = 0
        func sample(_ x: Int, _ y: Int) -> InkSample {
            t += 8
            return InkSample(x: Float(origin.x + CGFloat(x) / scale), y: Float(top + CGFloat(y) / scale),
                             pressure: 0.5, altitude: -1, azimuth: .nan, tMs: t)
        }
        for y in stride(from: 0, to: rows, by: 1) {
            var start: Int?
            for x in 0...width {
                let dark = x < width && data[y * width + x] < 128
                if dark, start == nil { start = x }
                if !dark, let s = start {
                    strokes.append([sample(s, y), sample(x - 1, y)])
                    start = nil
                }
            }
        }
        return strokes
    }
}

/// The answer card (flow 12, card A1) and the error card (errors A1).
struct LiveMathCard: View {
    let line: LiveMathLine
    let lines: [LiveMathLine]
    var keep: () -> Void
    var copy: () -> Void
    var hide: () -> Void
    /// Closes a problem card (QA-12-5).
    var done: () -> Void = {}
    /// Opens the formula sheet to type a line that can't be read.
    var typeInstead: () -> Void = {}
    var review: (() -> Void)? = nil
    var readFormula: (() -> Void)? = nil
    /// Where this answer is among the page's answers (0-based) and how many there are; nil for one answer alone.
    var position: (index: Int, count: Int)? = nil
    /// Moves the card to the previous (-1) or next (+1) answer on the page.
    var step: (Int) -> Void = { _ in }
    /// Tappable recognized values on this page that can be corrected (e.g. "Value of t").
    var editableValues: [LiveMathCorrection.EditableValue] = []
    /// Applies a corrected value for a recognized symbol.
    var correctValue: ((String, String) -> Void)? = nil

    @State private var editingSymbol: String?
    @State private var draftValue = ""
    @FocusState private var correctionFocused: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let review {
                InkButton(variant: .secondary, action: review) {
                    Text(verbatim: LumenMathStrings.tr("Review expression")).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("livemath.review")
            }
            if line.isError {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: line.status == "loop" ? "arrow.triangle.2.circlepath" : "questionmark.circle")
                        .foregroundStyle(Color(LiveMathLayer.warning))
                        .font(.title3)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.headline)
                        Text(explanation).font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        if line.status == "missing", let name = line.missing.first {
                            Text(MathL10n.format("Missing %@ · each page keeps its own names", name))
                                .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                HStack(spacing: 8) {
                    if !["missing", "loop", "undefined"].contains(line.status) {
                        InkButton(variant: .secondary, action: typeInstead) {
                            Text(math: "Type it instead").frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("livemath.typeInstead")
                    }
                    InkButton(variant: .secondary, action: done) { Text(math: "Done").frame(maxWidth: .infinity) }
                        .accessibilityIdentifier("livemath.done")
                }
                .controlSize(.large)
            } else {
                HStack(alignment: .firstTextBaseline) {
                    if let name = line.name {
                        // The result first: "g ≈ 9.86" (flow 12, card A1).
                        Text(verbatim: "\(name) ≈ \(line.answer)")
                            .font(.title2.weight(.semibold))
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer(minLength: 8)
                    if let position { answerNav(position) }
                }
                Text(line.filled.isEmpty ? line.text : line.filled)
                    .font(.system(.title3, design: .serif).italic())
                    .frame(maxWidth: .infinity, alignment: .center)
                    .environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(math: "Read as").font(.caption.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                        Text(line.latex).font(.system(.footnote, design: .monospaced))
                            .environment(\.layoutDirection, .leftToRight)
                            .textSelection(.enabled)
                    }
                    if let readFormula {
                        Spacer(minLength: 0)
                        InkIconButton(Text(math: "Formula"), systemImage: "function", action: readFormula)
                            .accessibilityIdentifier("livemath.formula")
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 10))
                if !editableValues.isEmpty, correctValue != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(math: "Tap a value to correct it")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(colors.onSurfaceMuted)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: Tokens.Spacing.s2) {
                                ForEach(editableValues) { item in
                                    let isEditing = editingSymbol == item.symbol
                                    InkTapArea {
                                        editingSymbol = item.symbol
                                        draftValue = item.currentValue
                                        correctionFocused = true
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(verbatim: "\(item.symbol) = \(item.currentValue)")
                                                .font(.footnote.monospacedDigit().weight(.medium))
                                                .environment(\.layoutDirection, .leftToRight)
                                            Image(systemName: "pencil")
                                                .font(.caption2.weight(.semibold))
                                                .accessibilityHidden(true)
                                        }
                                        .foregroundStyle(colors.onSurface)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: LumenFlags.shared.math ? 44 : 34)
                                        .inkSelected(isEditing, in: Capsule(), unselectedFill: colors.surfaceSunken)
                                        .contentShape(Capsule())
                                    }
                                    .accessibilityLabel(Text(verbatim: MathL10n.format("Value of %@", item.symbol) + ": " + item.currentValue))
                                    .accessibilityIdentifier("livemath.value.\(item.symbol)")
                                }
                            }
                        }
                    }
                }
                if let symbol = editingSymbol {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: MathL10n.format("Value of %@", symbol))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .accessibilityIdentifier("livemath.correct.title")
                        InkTextField(
                            Text(verbatim: MathL10n.format("Value of %@", symbol)),
                            text: $draftValue,
                            prompt: Text(verbatim: "0"),
                            leftToRight: true,
                            focus: $correctionFocused,
                            labelHidden: true
                        )
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("livemath.correct.field")
                        HStack(spacing: 8) {
                            InkButton(variant: .secondary) {
                                editingSymbol = nil
                                draftValue = ""
                            } label: {
                                Text(math: "Cancel").frame(maxWidth: .infinity)
                            }
                            .accessibilityIdentifier("livemath.correct.cancel")
                            InkButton(variant: .primary) {
                                let value = draftValue.trimmingCharacters(in: .whitespacesAndNewlines)
                                guard !value.isEmpty else { return }
                                editingSymbol = nil
                                correctValue?(symbol, value)
                            } label: {
                                Text(math: "Apply").frame(maxWidth: .infinity)
                            }
                            .disabled(draftValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityIdentifier("livemath.correct.apply")
                        }
                    }
                    .padding(10)
                    .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                if !line.uses.isEmpty {
                    Text(MathL10n.format("Uses %@", ListFormatter.localizedString(byJoining: line.uses)))
                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                }
                HStack(spacing: 8) {
                    InkButton(variant: .primary, action: keep) { Text(math: "Keep as ink").frame(maxWidth: .infinity) }
                        .accessibilityIdentifier("livemath.keep")
                    InkButton(variant: .secondary, action: copy) { Text(math: "Copy").frame(maxWidth: .infinity) }
                        .accessibilityIdentifier("livemath.copy")
                    InkButton(variant: .secondary, action: hide) { Text(math: "Hide").frame(maxWidth: .infinity) }
                        .accessibilityIdentifier("livemath.hide")
                }
                .controlSize(.large)
            }
        }
        .padding(16)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.lasso, lineWidth: 1))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 6) // ink-native: the card's lift shadow, as the other floating cards
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(math: line.isError ? "Problem" : "Answer"))
        .accessibilityIdentifier("livemath.card")
    }

    /// Previous and next answer on this page, with "1 / 8" between (card A1).
    private func answerNav(_ position: (index: Int, count: Int)) -> some View {
        HStack(spacing: 0) {
            InkTapArea { step(-1) } label: {
                Image(systemName: "chevron.backward")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .disabled(position.index == 0)
            .accessibilityLabel(Text(math: "Previous answer"))
            .accessibilityIdentifier("livemath.previous")
            Text(verbatim: "\(position.index + 1) / \(position.count)")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityHidden(true)
            InkTapArea { step(1) } label: {
                Image(systemName: "chevron.forward")
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .disabled(position.index >= position.count - 1)
            .accessibilityLabel(Text(math: "Next answer"))
            .accessibilityIdentifier("livemath.next")
        }
        .foregroundStyle(colors.onSurface)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(math: "Answers on this page"))
        .accessibilityValue(Text(verbatim: "\(position.index + 1) / \(position.count)"))
    }

    private var title: String {
        switch line.status {
        case "missing":
            MathL10n.format("%@ isn't on this page", line.missing.first ?? "?")
        case "loop":
            MathL10n.tr("These lines need each other")
        case "undefined":
            MathL10n.tr("Undefined")
        default:
            MathL10n.tr("This line can't be read yet")
        }
    }

    private var explanation: String {
        switch line.status {
        case "missing":
            MathL10n.format("Write %@ = … anywhere on this page and the answer fills in.", line.missing.first ?? "?")
        case "loop":
            (lines.filter { line.loopLines.contains($0.line) }.map(\.text)
                + [MathL10n.tr("Give one of them a number, or change one line so it doesn't use the other.")])
                .joined(separator: "\n")
        case "undefined":
            MathL10n.tr("A division by zero or a value outside the function's range.")
        default:
            MathL10n.tr("Check the line and write it again, or tap a word to correct it.")
        }
    }
}
