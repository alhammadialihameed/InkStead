// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Step 2 of 3 of the first run (flow 11, Hand and pen): which hand someone
/// writes with, a strip to try the pen on that is never saved, whether a
/// pen was seen, and what double-tapping the pen does.
struct HandStep: View {
    let onContinue: () -> Void
    /// The Lumen first run's Skip, a plain button under Continue (board FirstRun). The classic first run has its Skip
    /// in the bar.
    var onSkip: (() -> Void)?
    /// The Lumen first run's look (LumenFlags.firstRun): a centred title, larger hand cards and a taller strip. Off,
    /// the step is as it was.
    var lumen = false

    @Environment(\.inkColors) private var colors
    @Environment(\.self) private var environment
    @State private var hand = WritingHandSetting.shared.hand
    /// The hand the resting palm points to, before one is picked.
    @State private var guess: WritingHand?
    @State private var strokes = 0
    @State private var clear = 0
    @State private var sawPencil = PenInputSettings.seenPencil
    @State private var finger = PenInputSettings.fingerDrawing == "always"
    @Bindable private var canvas = CanvasSettings.shared

    private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
            VStack(alignment: lumen ? .center : .leading, spacing: Tokens.Spacing.s2) {
                Text("Which hand do you write with?")
                    .font(lumen ? .system(size: Self.isPad ? 34 : 30, weight: .bold) : .title2.weight(.semibold))
                    .tracking(lumen ? -0.8 : 0)
                    .foregroundStyle(colors.onSurface)
                    .multilineTextAlignment(lumen ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                // iPhone: no pen to try, a finger writes on the strip (hand-phone). Lumen names Apple Pencil, the
                // platform's word.
                Group {
                    if lumen, Self.isPad {
                        Text(verbatim: LumenFirstRunStrings.tr("Try Apple Pencil below. Inkstead can suggest a hand from where your palm rests."))
                    } else {
                        Text(Self.isPad ? "Try your pen below. Inkstead can suggest a hand from where your palm rests."
                                        : "Try it below with your finger.")
                    }
                }
                    .font(lumen ? .body : .subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .multilineTextAlignment(lumen ? .center : .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: lumen ? .center : .leading)
            handCards
            strip
            Label {
                Text(verbatim: handHint)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("onboarding.handHint")
            } icon: {
                Image(systemName: "hand.raised")
                    .foregroundStyle(colors.accent)
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                penRow
                if Self.isPad, !finger { doubleTapRow }
            }
            // The Button element's primary variant, which draws its own disabled colors (no opacity).
            VStack(spacing: Tokens.Spacing.s2) {
                InkButton(action: onContinue) {
                    Text("Continue")
                        .frame(maxWidth: .infinity)
                }
                // Lumen shows the right hand chosen until another is picked, as a hand not set works as right.
                .disabled(hand == nil && !lumen)
                .accessibilityHint(hand == nil && !lumen ? Text("Tap Left hand or Right hand first. Or Skip, which picks right.") : Text(verbatim: ""))
                .accessibilityIdentifier("onboarding.handNext")
                if let onSkip {
                    // Skip leaves the hand not set, which works as right.
                    InkButton(variant: .quiet, action: onSkip) {
                        Text("Skip")
                    }
                    .accessibilityHint(Text("Right hand is used."))
                    .accessibilityIdentifier("onboarding.skip")
                }
            }
        }
    }

    // MARK: Hands

    private var handHint: String {
        // Lumen shows the right hand chosen while none is set and no palm suggested one, so it says what that does.
        if let hand = hand ?? (lumen && guess == nil ? .right : nil) {
            return hand == .right
                ? L10n.tr("Right hand: menus and pop-ups open on the left, away from your hand.")
                : L10n.tr("Left hand: menus and pop-ups open on the right, away from your hand.")
        }
        switch guess {
        case .right?: return L10n.tr("Your palm rested to the right of the pen, so we suggest the right hand. Tap a hand to confirm.")
        case .left?: return L10n.tr("Your palm rested to the left of the pen, so we suggest the left hand. Tap a hand to confirm.")
        case nil: return L10n.tr("Rest your hand on the screen while you write. Inkstead ignores your palm.")
        }
    }

    /// Left hand on the left, also in Arabic: the cards are about the
    /// physical hands.
    private var handCards: some View {
        // Lumen: a hand not set works as right, so the right card shows chosen until another is picked.
        HandCardRow(hand: lumen ? (hand ?? .right) : hand, guess: lumen ? (guess ?? .right) : guess,
                    alwaysSuggests: lumen) { picked in
            hand = picked
            WritingHandSetting.shared.set(picked)
            UIAccessibility.post(notification: .announcement, argument: picked.effect)
        }
    }

    // MARK: The strip

    /// The strip's corner: the card radius, 18 in Lumen.
    private var stripShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: lumen ? 18 : Tokens.Radius.l, style: .continuous)
    }

    /// The strip's paper: Lumen uses the tinted page (white in light, the board's dark page #15171D in dark), so the
    /// ink in `onSurface` shows in both; the classic strip keeps the page.
    private var stripPage: Color { lumen ? colors.pageTinted : colors.page }

    /// The ink, resolved in this view's environment, so it follows the same theme as the paper behind it.
    private var stripInk: UIColor {
        UIColor(Color(colors.onSurface.resolve(in: environment)))
    }

    private var strip: some View {
        PracticeStrip(fingerMode: finger, clear: clear, ink: stripInk) { event in
            switch event {
            case .stroke:
                strokes += 1
            case .pencil:
                sawPencil = true
            case .palm(let side):
                if hand == nil { guess = side }
            }
        }
        .frame(height: lumen ? (Self.isPad ? 190 : 170) : 112)
        .background {
            ZStack {
                stripShape.fill(stripPage)
                if lumen { LumenStripLines() }
            }
        }
        .clipShape(stripShape)
        .overlay(stripShape.strokeBorder(colors.outline))
        .overlay {
            if strokes == 0 && lumen {
                Text(verbatim: LumenFirstRunStrings.tr("Write your name"))
                    .font(.custom("Caveat-Medium", size: 30, relativeTo: .title2))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            } else if strokes == 0 {
                Text(verbatim: finger ? L10n.tr("Write here with your finger") : L10n.tr("Write here with your pen"))
                    .font(.reading(size: 22, weight: .regular, relativeTo: .title3))
                    .italic()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .overlay(alignment: .topLeading) {
            HStack {
                Text("Practice strip · not saved")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .allowsHitTesting(false)
                Spacer()
                if strokes > 0 && lumen {
                    // Lumen: a round glass button (solid where glass gives way), 40 by 40 in a full hit target.
                    InkTapArea {
                        clear += 1
                        strokes = 0
                    } label: {
                        Image(systemName: "eraser")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .frame(width: 40, height: 40)
                            .lumenGlass(in: Circle())
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(Text("Clear the practice strip"))
                    .accessibilityIdentifier("onboarding.clearStrip")
                } else if strokes > 0 {
                    InkTapArea {
                        clear += 1
                        strokes = 0
                    } label: {
                        Text("Clear")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .frame(minWidth: Tokens.Size.hitTarget, minHeight: 32)
                    }
                    .accessibilityLabel(Text("Clear the practice strip"))
                    .accessibilityIdentifier("onboarding.clearStrip")
                }
            }
            .padding(.leading, Tokens.Spacing.s3)
            .padding(.trailing, Tokens.Spacing.s1)
            .padding(.top, Tokens.Spacing.s1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Practice strip. Write here to try your pen. You can skip it."))
        .accessibilityIdentifier("onboarding.strip")
    }

    // MARK: Pen

    private var penRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            if finger {
                statusIcon("hand.point.up.left", tint: colors.accent, fill: colors.accentContainer)
                (Text("Writing with your finger").fontWeight(.semibold)
                    + Text(verbatim: " · ") + Text("two fingers scroll").foregroundColor(colors.onSurfaceMuted))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
                InkTapArea {
                    finger = false
                    PenInputSettings.fingerDrawing = "automatic"
                } label: {
                    Text("Use a pen").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
                .accessibilityIdentifier("onboarding.usePen")
            } else {
                if sawPencil {
                    statusIcon("checkmark", tint: colors.success, fill: colors.successContainer)
                    (Text(verbatim: L10n.tr("Apple Pencil detected")).fontWeight(.semibold)
                        + Text(verbatim: " · ") + Text("pressure and tilt work").foregroundColor(colors.onSurfaceMuted))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurface)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("onboarding.penStatus")
                } else {
                    statusIcon("pencil.tip", tint: colors.onSurfaceMuted, fill: colors.surfaceSunken)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: L10n.tr("Waiting for the pen"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                        Text(verbatim: L10n.tr("Touch the strip with your Apple Pencil."))
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("onboarding.penStatus")
                }
                InkTapArea {
                    finger = true
                    PenInputSettings.fingerDrawing = "always"
                } label: {
                    Text("No pen?").font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(colors.accent)
                .frame(minHeight: Tokens.Size.hitTarget)
                .accessibilityHint(Text("Write with your finger instead"))
                .accessibilityIdentifier("onboarding.noPen")
            }
        }
    }

    private func statusIcon(_ name: String, tint: Color, fill: Color) -> some View {
        Image(systemName: name)
            .font(.caption.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 24, height: 24)
            .background(Circle().fill(fill))
            .accessibilityHidden(true)
    }

    /// The double-tap action, as in Settings › Pen and handwriting (iPad).
    private var doubleTapRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "applepencil.tip")
                .foregroundStyle(colors.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            (doubleTapLead + Text(verbatim: " ") + Text(verbatim: Self.doubleTapTitle(canvas.doubleTapAction)).fontWeight(.semibold))
                .font(.footnote)
                .foregroundStyle(colors.onSurface)
                .frame(maxWidth: .infinity, alignment: .leading)
            InkMenuButton {
                InkPicker(selection: $canvas.doubleTapAction, kind: .inline) {
                    ForEach(Self.doubleTapActions, id: \.self) { Text(verbatim: Self.doubleTapTitle($0)).tag($0) }
                } label: { EmptyView() }
            } label: {
                Text("Change").font(.subheadline.weight(.semibold))
                    .frame(minHeight: Tokens.Size.hitTarget)
            }
            .foregroundStyle(colors.accent)
            .accessibilityLabel(Text("Change what double-tapping the pen does"))
            .accessibilityValue(Text(verbatim: Self.doubleTapTitle(canvas.doubleTapAction)))
            .accessibilityIdentifier("onboarding.doubleTap")
        }
    }

    private var doubleTapLead: Text {
        lumen ? Text(verbatim: LumenFirstRunStrings.tr("Double-tap Apple Pencil:")) : Text("Double-tap the pen:")
    }

    static let doubleTapActions = ["system", "eraser", "previous", "palette", "undo", "nothing"]

    static func doubleTapTitle(_ action: String) -> String {
        switch action {
        case "eraser": CanvasL10n.tr("Switch to eraser")
        case "previous": CanvasL10n.tr("Switch to previous tool")
        case "palette": CanvasL10n.tr("Show color palette")
        case "undo": CanvasL10n.tr("Undo")
        case "nothing": CanvasL10n.tr("Nothing")
        default: CanvasL10n.tr("Follow system")
        }
    }
}

/// The two hand cards, the left hand always on the physical left.
private struct HandCardRow: View {
    let hand: WritingHand?
    let guess: WritingHand?
    /// Lumen: the suggested hand keeps its badge also when it is the chosen one (board FirstRun), and the cards take
    /// the Lumen look.
    var alwaysSuggests = false
    let onPick: (WritingHand) -> Void

    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Tokens.Spacing.s2)) : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s2))
        layout {
            card(.left)
            card(.right)
        }
        // Lumen: both cards as tall as the taller one, which carries the Suggested badge.
        .fixedSize(horizontal: false, vertical: alwaysSuggests)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Writing hand"))
    }

    private func card(_ value: WritingHand) -> some View {
        HandCard(hand: value, selected: hand == value, suggested: (alwaysSuggests || hand == nil) && guess == value,
                 lumen: alwaysSuggests) { onPick(value) }
            .environment(\.layoutDirection, direction)
    }
}

private struct HandCard: View {
    let hand: WritingHand
    let selected: Bool
    let suggested: Bool
    var lumen = false
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            // Lumen: a big card, the hand above its name and the radio in the corner, so the name keeps its line on
            // an iPhone; otherwise one row.
            let layout = lumen ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s3))
                               : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
            layout {
                Image(systemName: lumen ? "hand.raised" : "hand.draw")
                    .font(lumen ? .system(size: 46, weight: .light) : .title2)
                    .foregroundStyle(selected ? colors.accent : colors.onSurfaceMuted)
                    // The symbol is a right hand; a left hand is its mirror image.
                    .scaleEffect(x: hand == .left ? -1 : 1)
                    .frame(width: lumen ? 56 : 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: hand.title)
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                    if suggested {
                        Text("Suggested")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(lumen ? colors.accent : colors.onAccentContainer)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(lumen ? colors.tintSoft : colors.accentContainer))
                    }
                }
                if !lumen {
                    Spacer(minLength: 0)
                    radio
                }
            }
            .padding(lumen ? Tokens.Spacing.s4 : Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: 64, maxHeight: lumen ? .infinity : nil, alignment: .leading)
            .overlay(alignment: .topTrailing) {
                if lumen { radio.padding(Tokens.Spacing.s4) }
            }
            // The one selected look (fill and accent edge); not selected, the outline, in accent on the suggested hand.
            .inkSelected(selected, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous),
                         unselectedFill: colors.surfaceRaised)
            .overlay {
                if !selected {
                    RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                        .strokeBorder(suggested ? colors.accent : colors.outline, lineWidth: 1)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityValue(suggested ? Text("Suggested") : Text(verbatim: ""))
        .accessibilityHint(Text(verbatim: hand.effect))
        .accessibilityIdentifier("onboarding.hand.\(hand.rawValue)")
    }

    private var radio: some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(selected ? colors.accent : colors.outlineStrong)
            .accessibilityHidden(true)
    }
}

// MARK: - Practice strip

/// Which side of the pen a resting palm was on. Only a palm touch that came
/// while the pen was down, or just after, counts.
enum HandGuess {
    /// The palm must be at least this far beside the pen tip, in points.
    static let margin: CGFloat = 12

    static func side(penX: CGFloat, palmX: CGFloat) -> WritingHand? {
        if palmX > penX + margin { return .right }
        if palmX < penX - margin { return .left }
        return nil
    }
}

/// A strip to try the pen on. Nothing drawn on it is kept. Apple Pencil
/// always draws; a finger draws in finger mode, or as the editor would let
/// it (Draw with finger). Wide touches anywhere in the window are palms: they
/// never draw, and say which hand is writing.
struct PracticeStrip: UIViewRepresentable {
    enum Event { case stroke, pencil, palm(WritingHand) }

    let fingerMode: Bool
    let clear: Int
    let ink: UIColor
    let onEvent: (Event) -> Void

    func makeUIView(context: Context) -> StripView {
        let view = StripView()
        view.onEvent = onEvent
        return view
    }

    func updateUIView(_ view: StripView, context: Context) {
        view.onEvent = onEvent
        view.fingerMode = fingerMode
        view.ink = ink
        if view.cleared != clear {
            view.cleared = clear
            view.clearAll()
        }
    }

    static func dismantleUIView(_ view: StripView, coordinator: ()) {
        view.detachPalmWatcher()
    }

    final class StripView: UIView {
        var onEvent: ((Event) -> Void)?
        var fingerMode = false
        var ink: UIColor = .label { didSet { setNeedsDisplay() } }
        var cleared = 0
        private var strokes: [[(CGPoint, CGFloat)]] = []
        /// The pen tip in window coordinates, while it is down and for a moment after.
        fileprivate var penPoint: (point: CGPoint, time: TimeInterval)?
        private var palmWatcher: PalmWatcher?

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear
            isOpaque = false
            contentMode = .redraw
            isMultipleTouchEnabled = true
            isAccessibilityElement = true
            accessibilityTraits = .allowsDirectInteraction
            let draw = StripRecognizer()
            draw.strip = self
            addGestureRecognizer(draw)
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detachPalmWatcher()
            guard let window else { return }
            let watcher = PalmWatcher()
            watcher.strip = self
            window.addGestureRecognizer(watcher)
            palmWatcher = watcher
        }

        func detachPalmWatcher() {
            if let palmWatcher { palmWatcher.view?.removeGestureRecognizer(palmWatcher) }
            palmWatcher = nil
        }

        func clearAll() {
            strokes.removeAll()
            setNeedsDisplay()
        }

        fileprivate func draws(_ touch: UITouch) -> Bool {
            switch touch.type {
            case .pencil: true
            case .direct:
                touch.majorRadius < PenInputSettings.palmSize.radius
                    && (fingerMode || PenInputSettings.fingerDraws)
            default: false
            }
        }

        fileprivate func began(_ touch: UITouch) {
            if touch.type == .pencil {
                if !PenInputSettings.seenPencil { PenInputSettings.seenPencil = true }
                onEvent?(.pencil)
            }
            strokes.append([(touch.location(in: self), width(touch))])
            notePen(touch)
            setNeedsDisplay()
        }

        fileprivate func moved(_ touch: UITouch, event: UIEvent) {
            for sample in event.coalescedTouches(for: touch) ?? [touch] {
                strokes[strokes.count - 1].append((sample.location(in: self), width(sample)))
            }
            notePen(touch)
            setNeedsDisplay()
        }

        fileprivate func ended(cancelled: Bool) {
            if cancelled {
                if !strokes.isEmpty { strokes.removeLast() }
                setNeedsDisplay()
            } else {
                onEvent?(.stroke)
            }
        }

        private func notePen(_ touch: UITouch) {
            guard touch.type == .pencil, let window else { return }
            penPoint = (touch.location(in: window), touch.timestamp)
        }

        /// A palm touch somewhere in the window.
        fileprivate func palm(at point: CGPoint, time: TimeInterval) {
            guard let pen = penPoint, time - pen.time < 1.5,
                  let side = HandGuess.side(penX: pen.point.x, palmX: point.x) else { return }
            onEvent?(.palm(side))
        }

        private func width(_ touch: UITouch) -> CGFloat {
            guard touch.type == .pencil, touch.maximumPossibleForce > 0 else { return 2.5 }
            return 1.5 + touch.force / touch.maximumPossibleForce * 3
        }

        override func draw(_ rect: CGRect) {
            guard let context = UIGraphicsGetCurrentContext() else { return }
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(ink.cgColor)
            for stroke in strokes {
                guard var last = stroke.first else { continue }
                if stroke.count == 1 {
                    context.setLineWidth(last.1)
                    context.move(to: last.0)
                    context.addLine(to: CGPoint(x: last.0.x + 0.1, y: last.0.y))
                    context.strokePath()
                }
                for next in stroke.dropFirst() {
                    context.setLineWidth(next.1)
                    context.move(to: last.0)
                    context.addLine(to: next.0)
                    context.strokePath()
                    last = next
                }
            }
        }
    }
}

/// Takes the strip's touches from the first one on, so the scroll view
/// around it doesn't take a stroke for a scroll. One stroke at a time; a
/// second finger cancels a finger stroke.
private final class StripRecognizer: UIGestureRecognizer {
    weak var strip: PracticeStrip.StripView?
    private var drawing: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let strip else { state = .failed; return }
        if let drawing {
            if drawing.type == .direct, touches.contains(where: { $0.type == .direct && strip.draws($0) }) {
                strip.ended(cancelled: true)
                self.drawing = nil
                state = .cancelled
            }
            return
        }
        guard let touch = touches.first(where: { strip.draws($0) }) else {
            if state == .possible { state = .failed }
            return
        }
        drawing = touch
        strip.began(touch)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let drawing, touches.contains(drawing) else { return }
        strip?.moved(drawing, event: event)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let drawing, touches.contains(drawing) else { return }
        strip?.ended(cancelled: false)
        self.drawing = nil
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let drawing, touches.contains(drawing) else { return }
        strip?.ended(cancelled: true)
        self.drawing = nil
        state = .cancelled
    }

    override func reset() {
        drawing = nil
    }
}

/// Watches the whole window for resting palms while the strip shows. It
/// never recognizes, so it takes nothing from the views under it.
private final class PalmWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    weak var strip: PracticeStrip.StripView?

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    convenience init() { self.init(target: nil, action: nil) }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { look(touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { look(touches) }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true { state = .failed }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    private func look(_ touches: Set<UITouch>) {
        guard let strip, let window = view else { return }
        for touch in touches where touch.type == .direct && touch.majorRadius >= PenInputSettings.palmSize.radius {
            strip.palm(at: touch.location(in: window), time: touch.timestamp)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

/// The Lumen practice strip's ruled lines, as on paper. Decoration.
private struct LumenStripLines: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        Canvas { context, size in
            var y: CGFloat = 44
            while y < size.height {
                context.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) },
                               with: .color(colors.templateLineTinted), lineWidth: 1)
                y += 36
            }
        }
        .accessibilityHidden(true)
    }
}
