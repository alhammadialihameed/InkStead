// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Replay strokes (flow 2 `e2-replay`): the page redraws its strokes in the order they were written.
/// Ink not reached yet is hidden; a dot rides where the pen is. Works on the strokes the page
/// already has, through the replay looks the canvas has for recordings (AUD-03), so the pen and the
/// renderer stay as they are.
struct StrokeReplayTimeline: Equatable {
    struct Item: Equatable {
        let id: String
        /// Replay time at 1×, in seconds.
        let start: Double
        let end: Double
        /// Points along the stroke, for the dot.
        let path: [CGPoint]
    }

    let items: [Item]
    var total: Double { items.last?.end ?? 0 }

    /// Writing speed at 1× (pt per second) and the pauses between strokes: a pause as long as it
    /// was, but at most this long.
    static let speed: Double = 220
    static let longestPause: Double = 0.6
    static let shortestStroke: Double = 0.12

    init(strokes: [InkStroke]) {
        // Written order: the time in the stroke's ULID, then the page's own order.
        let ordered = strokes.enumerated().sorted { a, b in
            let ta = Self.writtenMs(a.element.id), tb = Self.writtenMs(b.element.id)
            if let ta, let tb, ta != tb { return ta < tb }
            return a.offset < b.offset
        }.map(\.element)
        var items: [Item] = []
        var clock = 0.0
        var lastMs: UInt64?
        for stroke in ordered {
            let path = Self.centreLine(stroke.outline)
            if let lastMs, let ms = Self.writtenMs(stroke.id), ms > lastMs {
                clock += min(Double(ms - lastMs) / 1000, Self.longestPause)
            } else if !items.isEmpty {
                clock += 0.15
            }
            let length = zip(path, path.dropFirst()).reduce(0.0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
            let duration = max(Self.shortestStroke, length / Self.speed)
            items.append(Item(id: stroke.id, start: clock, end: clock + duration, path: path))
            clock += duration
            lastMs = Self.writtenMs(stroke.id) ?? lastMs
        }
        self.items = items
    }

    /// The strokes shown at `t`: every stroke begun by then.
    func shown(at t: Double) -> Set<String> {
        Set(items.filter { $0.start <= t }.map(\.id))
    }

    /// Where the pen is at `t`: along the stroke being written, or at the end of the last one.
    func dot(at t: Double) -> CGPoint? {
        guard let item = items.last(where: { $0.start <= t }), !item.path.isEmpty else { return nil }
        let f = item.end > item.start ? min(1, max(0, (t - item.start) / (item.end - item.start))) : 1
        let i = min(item.path.count - 1, Int((Double(item.path.count - 1) * f).rounded()))
        return item.path[i]
    }

    /// The time in a ULID (`s-01J…`), in milliseconds; nil for other ids.
    static func writtenMs(_ id: String) -> UInt64? {
        guard let dash = id.firstIndex(of: "-") else { return nil }
        let ulid = id[id.index(after: dash)...]
        guard ulid.count == 26 else { return nil }
        let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
        var value: UInt64 = 0
        for ch in ulid.prefix(10).uppercased() {
            guard let digit = alphabet.firstIndex(of: ch) else { return nil }
            value = value * 32 + UInt64(digit)
        }
        return value
    }

    /// One side of the stroke's outline (it goes along one edge and back the other), for the dot.
    static func centreLine(_ outline: [Float]) -> [CGPoint] {
        let points = stride(from: 0, to: outline.count - 1, by: 2).map { CGPoint(x: CGFloat(outline[$0]), y: CGFloat(outline[$0 + 1])) }
        guard points.count > 3 else { return points }
        return Array(points.prefix(points.count / 2))
    }
}

/// Where a replay is: its timeline, the time, playing or paused and the speed (1, 2, 4 or 8).
struct StrokeReplayState: Equatable {
    var timeline: StrokeReplayTimeline
    var time: Double = 0
    var playing = true
    var speed: Double = 1

    var isAtEnd: Bool { time >= timeline.total }
}

/// Drives the replay once a frame.
final class StrokeReplayTicker: NSObject {
    weak var model: NotebookEditorModel?
    private var last: CFTimeInterval?

    init(model: NotebookEditorModel) { self.model = model }

    @objc func tick(_ link: CADisplayLink) {
        defer { last = link.timestamp }
        guard let last, let model else { return }
        model.advanceStrokeReplay(by: link.timestamp - last)
    }
}

extension NotebookEditorModel {
    /// More › Replay strokes: the page's strokes redraw from the first.
    func startStrokeReplay() {
        flushSaves()
        guard let strokes = try? page?.strokes(), !strokes.isEmpty else {
            toast = EditorToast(message: L10n.tr("Nothing written on this page yet"))
            return
        }
        clearSelection()
        strokeReplay = StrokeReplayState(timeline: StrokeReplayTimeline(strokes: strokes))
        applyStrokeReplay()
        startStrokeReplayLink()
    }

    func stopStrokeReplay() {
        strokeReplayLink?.invalidate()
        strokeReplayLink = nil
        strokeReplay = nil
        canvas?.pageView.setReplay(nil)
        canvas?.setReplayDot(nil)
    }

    func toggleStrokeReplayPlaying() {
        guard var replay = strokeReplay else { return }
        if replay.isAtEnd { replay.time = 0 }
        replay.playing.toggle()
        strokeReplay = replay
        if replay.playing { startStrokeReplayLink() }
        applyStrokeReplay()
    }

    /// Dragging the timeline: scrubs while paused or playing.
    func seekStrokeReplay(to time: Double) {
        guard var replay = strokeReplay else { return }
        replay.time = min(max(0, time), replay.timeline.total)
        strokeReplay = replay
        applyStrokeReplay()
    }

    /// 1×, 2×, 4×, 8×, then 1× again.
    func cycleStrokeReplaySpeed() {
        guard var replay = strokeReplay else { return }
        replay.speed = replay.speed >= 8 ? 1 : replay.speed * 2
        strokeReplay = replay
    }

    func setStrokeReplaySpeed(_ speed: Double) {
        strokeReplay?.speed = speed
    }

    func advanceStrokeReplay(by seconds: Double) {
        guard var replay = strokeReplay, replay.playing else { return }
        replay.time = min(replay.timeline.total, replay.time + seconds * replay.speed)
        if replay.isAtEnd {
            replay.playing = false
            strokeReplayLink?.invalidate()
            strokeReplayLink = nil
        }
        strokeReplay = replay
        applyStrokeReplay()
    }

    private func startStrokeReplayLink() {
        guard strokeReplayLink == nil else { return }
        let link = CADisplayLink(target: StrokeReplayTicker(model: self), selector: #selector(StrokeReplayTicker.tick))
        link.add(to: .main, forMode: .common)
        strokeReplayLink = link
    }

    private func applyStrokeReplay() {
        guard let replay = strokeReplay else { return }
        let shown = replay.timeline.shown(at: replay.time)
        let looks = replay.timeline.items.map {
            InkItemReplay(id: $0.id, visible: shown.contains($0.id), opacity: 1, highlight: 0, outline: false)
        }
        canvas?.pageView.setReplay(looks)
        canvas?.setReplayDot(replay.time > 0 ? replay.timeline.dot(at: replay.time) : nil)
    }
}

extension InkCanvasView {
    private static let replayDotTag = 0x5EED

    /// The dot that rides where the pen is during Replay strokes, in page points; nil removes it.
    func setReplayDot(_ point: CGPoint?) {
        let existing = pageView.viewWithTag(Self.replayDotTag)
        guard let point else {
            existing?.removeFromSuperview()
            return
        }
        let dot = existing ?? {
            let view = UIView(frame: CGRect(x: 0, y: 0, width: 12, height: 12))
            view.layer.cornerRadius = 6
            view.layer.borderWidth = 2
            view.layer.borderColor = UIColor.white.cgColor // ink-content: the white ring keeps the replay dot visible on any ink
            view.backgroundColor = pageView.audioAccent
            view.tag = Self.replayDotTag
            view.isUserInteractionEnabled = false
            view.isAccessibilityElement = false
            pageView.addSubview(view)
            return view
        }()
        dot.center = CGPoint(x: point.x - pageView.origin.x, y: point.y - pageView.origin.y)
    }
}

/// The replay bar in the tray's place (`e2-replay`, `e2-phone-replay`): pause or play, the times,
/// the timeline (drag to scrub), the speed and close.
struct StrokeReplayBar: View {
    @Bindable var model: NotebookEditorModel
    let compact: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        if let replay = model.strokeReplay {
            HStack(spacing: Tokens.Spacing.s3) {
                barButton(replay.playing ? "pause.fill" : "play.fill",
                          label: replay.playing ? Text("Pause") : Text("Play"), id: "replay.play") {
                    model.toggleStrokeReplayPlaying()
                }
                // The timeline and its times run left to right in every language (UI-08; Ali, A2, 27 Nov); both times on
                // the phone too (e2-phone-replay, QA-2-32).
                HStack(spacing: Tokens.Spacing.s3) {
                    Text(verbatim: clock(replay.time))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(colors.onSurfaceMuted)
                    // The times stand beside it, so the slider's own label and value stay hidden (VoiceOver still reads them).
                    InkSlider(Text("Timeline"), value: Binding(get: { replay.time }, set: { model.seekStrokeReplay(to: $0) }),
                              in: 0...max(replay.timeline.total, 0.01),
                              valueText: Text(verbatim: "\(clock(replay.time)) / \(clock(replay.timeline.total))"), labelHidden: true)
                        .accessibilityIdentifier("replay.timeline")
                        .frame(minWidth: 120)
                    Text(verbatim: clock(replay.timeline.total))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .environment(\.layoutDirection, .leftToRight)
                if compact {
                    speedButton(replay)
                } else {
                    // The iPad has room for every speed at once (e2-replay).
                    InkSegmentedControl(Text("Speed"), selection: Binding(get: { replay.speed }, set: { model.setStrokeReplaySpeed($0) }),
                                        segments: [1.0, 2, 4, 8].map { InkSegment($0, Text(verbatim: "\(Int($0))×")) })
                        .fixedSize()
                        .accessibilityIdentifier("replay.speeds")
                }
                barButton("xmark", label: Text("Stop replay"), id: "replay.close") { model.stopStrokeReplay() }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: compact ? .infinity : 640)
            .background(Capsule().fill(colors.surfaceRaised).shadow(color: .black.opacity(0.12), radius: 12, y: 4))
            .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1)) // outline-ok: the replay bar's container
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("replay.bar")
        }
    }

    /// One button that goes 1×, 2×, 4×, 8×: "Speed 2 times, tap to change" (e2-phone-replay).
    private func speedButton(_ replay: StrokeReplayState) -> some View {
        InkTapArea {
            model.cycleStrokeReplaySpeed()
        } label: {
            Text(verbatim: "\(Int(replay.speed))×")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(colors.onSurface)
                .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text("Speed \(Int(replay.speed)) times, tap to change"))
        .accessibilityValue(Text(verbatim: "\(Int(replay.speed))×"))
        .accessibilityIdentifier("replay.speed")
    }

    private func barButton(_ symbol: String, label: Text, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func clock(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.down))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
