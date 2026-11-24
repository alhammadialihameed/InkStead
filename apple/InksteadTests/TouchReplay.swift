// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
#if !TOUCH_REPLAY_ON_MAC
// In the test target; scripts/touch-replay.sh compiles this file with the app's touch sources.
@testable import Inkstead
#endif

/// The touches recorded on devices (Phase 0, docs/perf/touch-recordings.md)
/// and what the core gives for each, as the core's tests keep them in
/// `core/crates/inkstead-core/tests/fixtures/touch/replayed/`. Played through
/// a `PageTouchModel` the way the page plays it, they must give the same:
/// the same meaning for every touch (so the same strokes, scrolls and taps)
/// and the same answers to the page's questions (long press, scroll waits,
/// hold to shape: no shapes). No XCTest here, so a plain macOS program can
/// run it too.
enum TouchReplay {
    /// The replay files, found from this source file in the repository.
    static func files(from source: String = #filePath) -> [URL] {
        var dir = URL(fileURLWithPath: source).deletingLastPathComponent()
        while dir.path != "/" {
            let candidate = dir.appending(path: "core/crates/inkstead-core/tests/fixtures/touch/replayed")
            if let names = try? FileManager.default.contentsOfDirectory(atPath: candidate.path) {
                return names.filter { $0.hasSuffix(".json") }.sorted().map { candidate.appending(path: $0) }
            }
            dir = dir.deletingLastPathComponent()
        }
        return []
    }

    private static func meaningName(_ m: PageTouchMeaning) -> String {
        switch m {
        case .drawingStroke: "drawing_stroke"
        case .scroll: "scroll"
        case .palm: "palm"
        case .heldFinger: "held_finger"
        case .objectTap: "object_tap"
        case .longPress: "long_press"
        }
    }

    /// Plays one replay file through `model`; the differences from the core
    /// (at most three), or a line saying the file can't be read.
    static func differences(_ file: URL, through model: PageTouchModel) -> [String] {
        let name = file.deletingPathExtension().lastPathComponent
        guard let data = try? Data(contentsOf: file),
              let replay = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let s = replay["settings"] as? [String: Any],
              let touches = replay["touches"] as? [[Any]],
              let steps = replay["steps"] as? [[String: Any]],
              touches.count == steps.count
        else { return ["\(name): can't be read"] }
        let hold: HoldToShape = switch s["hold_to_shape"] as? String {
        case "off": .off
        case "long": .long
        default: .short
        }
        model.setRules(PageTouchRules(
            fingerDrawing: s["finger_drawing"] as? Bool ?? false,
            palmRadius: CGFloat((s["palm_radius_pt"] as? NSNumber)?.doubleValue ?? 40),
            undoTap: s["undo_tap"] as? Bool ?? true,
            redoTap: s["redo_tap"] as? Bool ?? true,
            readMode: s["read_mode"] as? Bool ?? false,
            holdToShape: hold
        ))
        model.setWhiteboard(s["whiteboard"] as? Bool ?? false)
        var out: [String] = []
        for (n, t) in touches.enumerated() where out.count < 3 {
            let pointer: PageTouchPointer = switch t[1] as? String {
            case "pen": .pen
            case "mouse": .mouse
            default: .finger
            }
            let phase: PageTouchPhase = switch t[2] as? String {
            case "down": .down
            case "up": .up
            case "cancel": .cancel
            default: .move
            }
            let number = { (i: Int) in (t[i] as? NSNumber)?.doubleValue }
            let time = number(6) ?? 0
            let meaning = model.touch(
                id: (t[0] as? NSNumber)?.uint64Value ?? 0, pointer: pointer, phase: phase,
                at: CGPoint(x: number(3) ?? 0, y: number(4) ?? 0),
                radius: number(5).map { CGFloat($0) }, timeMS: time,
                onObject: t.count > 7 && (t[7] as? Bool ?? false)
            )
            let want = steps[n]
            let at = "\(name): touch \(n) (\(pointer) \(phase) at \(time) ms)"
            if meaningName(meaning) != want["meaning"] as? String {
                out.append("\(at): means \(meaningName(meaning)), the core \(want["meaning"] ?? "?")")
            }
            if pointer == .finger, phase == .move {
                let longPress = model.longPress(atMS: time)
                if longPress != want["long_press"] as? Bool {
                    out.append("\(at): long press \(longPress), the core \(want["long_press"] ?? "?")")
                }
                let blocked = model.scrollBlocked(atMS: time)
                if blocked != want["scroll_blocked"] as? Bool {
                    out.append("\(at): scroll waits \(blocked), the core \(want["scroll_blocked"] ?? "?")")
                }
            }
            if meaning == .drawingStroke, phase == .move {
                let hold = model.shapeHoldIn(atMS: time).map { ($0 * 1000).rounded() / 1000 }
                let core = (want["shape_hold_in"] as? NSNumber)?.doubleValue
                if hold != core {
                    out.append("\(at): shape in \(hold.map { "\($0)" } ?? "nil"), the core \(core.map { "\($0)" } ?? "nil")")
                }
            }
        }
        return out
    }
}
