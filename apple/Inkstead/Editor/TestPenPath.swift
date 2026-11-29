// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import UIKit

/// UI tests only (DEBUG builds): pen paths played through the page's own pen input, for the tool tests that need a
/// curved stroke, a held end or pen taps (docs/spec/tools: lasso T1 and T11, shapes T1, T2, T10 and T11). XCUITest
/// drags in straight lines with a finger and has no Apple Pencil; this plays a path as the pen, in real time, through
/// the same `externalBegin`/`externalMove`/`externalEnd` the zoom window writes with, so the touch model, hold to
/// shape and circle to lasso see it as they see the pen.
///
/// `-test.penPaths "spec; spec; …"` puts a small button (`test.penPath`) at the canvas's left edge. Each tap plays the
/// next spec; when it is done the button's value is `done <n>: <summary>` (InkPageView.testSummary). Positions are
/// fractions of the page view, as `EditorPage.point` takes them:
///
/// - `ellipse cx cy rx ry [turns] [hold]`: one stroke round an ellipse, `turns` times (1.1 by default, so it closes);
/// - `poly x1 y1 x2 y2 … [hold]`: one stroke through the points;
/// - `taps x1 y1 x2 y2 …`: one pen tap per point, half a second apart;
/// - `drag x1 y1 x2 y2`: one straight pen stroke;
/// - `none`: nothing, only the summary (a test's starting point).
///
/// `hold` rests the pen at the end for 1.2 s before it lifts (hold to shape, circle to lasso).
enum TestPenPath {
    static let argument = "test.penPaths"

    /// One stroke of a path: its points as fractions of the page view, how long the pen rests at the end, and the
    /// pause after it lifts.
    struct Stroke: Equatable {
        var points: [CGPoint]
        var holdMs: Int = 0
        var gapMs: Int = 100
    }

    /// The specs of `-test.penPaths`, in order.
    static var specs: [String] {
        (UserDefaults.standard.string(forKey: argument) ?? "")
            .split(separator: ";")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// The strokes of one spec; empty when it can't be read.
    static func strokes(_ spec: String) -> [Stroke] {
        var words = spec.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        let kind = words.removeFirst()
        let hold = words.last == "hold"
        if hold { words.removeLast() }
        let numbers = words.compactMap(Double.init).map { CGFloat($0) }
        guard numbers.count == words.count else { return [] }
        let holdMs = hold ? 1200 : 0
        switch kind {
        case "ellipse" where numbers.count == 4 || numbers.count == 5:
            let (cx, cy, rx, ry) = (numbers[0], numbers[1], numbers[2], numbers[3])
            let turns = numbers.count == 5 ? numbers[4] : 1.1
            let steps = max(24, Int(72 * turns))
            let points = (0...steps).map { k -> CGPoint in
                let a = 2 * CGFloat.pi * turns * CGFloat(k) / CGFloat(steps) - CGFloat.pi / 2
                return CGPoint(x: cx + rx * cos(a), y: cy + ry * sin(a))
            }
            return [Stroke(points: points, holdMs: holdMs)]
        case "poly" where numbers.count >= 4 && numbers.count.isMultiple(of: 2):
            return [Stroke(points: pairs(numbers), holdMs: holdMs)]
        case "drag" where numbers.count == 4:
            return [Stroke(points: pairs(numbers), holdMs: holdMs)]
        case "taps" where numbers.count >= 2 && numbers.count.isMultiple(of: 2):
            return pairs(numbers).map { Stroke(points: [$0], gapMs: 500) }
        case "none":
            return []
        default:
            return []
        }
    }

    /// Points no more than `step` apart along the lines between `points` (view points).
    static func dense(_ points: [CGPoint], step: CGFloat = 6) -> [CGPoint] {
        guard var last = points.first else { return [] }
        var result = [last]
        for next in points.dropFirst() {
            let count = max(1, Int((hypot(next.x - last.x, next.y - last.y) / step).rounded(.up)))
            for k in 1...count {
                let t = CGFloat(k) / CGFloat(count)
                result.append(CGPoint(x: last.x + (next.x - last.x) * t, y: last.y + (next.y - last.y) * t))
            }
            last = next
        }
        return result
    }

    /// The `type` of a stroke's shape JSON (`{"type":"circle",…}`), nil for plain ink.
    static func shapeType(_ shape: String?) -> String? {
        guard let data = shape?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return object["type"] as? String
    }

    private static func pairs(_ numbers: [CGFloat]) -> [CGPoint] {
        stride(from: 0, to: numbers.count - 1, by: 2).map { CGPoint(x: numbers[$0], y: numbers[$0 + 1]) }
    }
}

extension InkCanvasView {
    /// The test button, when `-test.penPaths` names paths (InkCanvasView.setUp).
    func installTestPenPath() {
        guard !TestPenPath.specs.isEmpty else { return }
        let button = UIButton(type: .system) // ink-native: a DEBUG-only hook for the UI tests, never in a release build
        button.accessibilityIdentifier = "test.penPath"
        button.accessibilityLabel = "Play the next test pen path"
        button.accessibilityValue = "ready"
        // A title, not a fill: something to see and hit, in the system tint.
        button.setTitle("▶︎", for: .normal)
        // At the left edge, halfway down: the tests draw in the page's lower part.
        button.frame = CGRect(x: 0, y: bounds.midY - 22, width: 44, height: 44)
        button.autoresizingMask = [.flexibleTopMargin, .flexibleBottomMargin, .flexibleRightMargin]
        button.addAction(UIAction { [weak self, weak button] _ in
            guard let self, let button else { return }
            let specs = TestPenPath.specs
            let number = button.tag + 1
            guard number <= specs.count else {
                button.accessibilityValue = "no path \(number)"
                return
            }
            button.tag = number
            button.accessibilityValue = "playing \(number)"
            Task { @MainActor in
                await self.playTestPenPath(specs[number - 1])
                button.accessibilityValue = "done \(number): \(self.pageView.testSummary)"
            }
        }, for: .primaryActionTriggered)
        addSubview(button)
    }

    /// Plays one spec as the pen, in real time: two samples a frame, the rest at the end, then the lift.
    private func playTestPenPath(_ spec: String) async {
        let page = pageView
        let size = page.bounds.size
        for stroke in TestPenPath.strokes(spec) {
            let points = TestPenPath.dense(stroke.points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) })
            guard let first = points.first else { continue }
            let start = CACurrentMediaTime()
            func sample(_ point: CGPoint) -> InkSample {
                let p = page.pagePoint(fromView: point)
                return InkSample(x: Float(p.x), y: Float(p.y), pressure: 0.5, altitude: 1.2, azimuth: 0,
                                 tMs: UInt32(max(0, CACurrentMediaTime() - start) * 1000))
            }
            page.externalBegin(sample(first), pencil: true)
            var rest = points.dropFirst()
            while !rest.isEmpty {
                try? await Task.sleep(nanoseconds: 16_000_000)
                let batch = Array(rest.prefix(2))
                rest = rest.dropFirst(batch.count)
                page.externalMove(batch.map(sample))
            }
            if stroke.holdMs > 0 {
                try? await Task.sleep(nanoseconds: UInt64(stroke.holdMs) * 1_000_000)
            } else if points.count == 1 {
                // A tap: down briefly, as a pen tap is.
                try? await Task.sleep(nanoseconds: 60_000_000)
            }
            page.externalEnd()
            try? await Task.sleep(nanoseconds: UInt64(stroke.gapMs) * 1_000_000)
        }
        // The core answers and the page reloads its strokes.
        try? await Task.sleep(nanoseconds: 400_000_000)
    }
}
#endif
