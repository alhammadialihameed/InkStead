// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The study timer in Study's title bar (flow 6, F1 and F2): while it runs a pill with its ring and the time left,
// which opens the timer panel; Study timer on the plan starts a focus block at once and opens the panel too. The
// panel is the ring, Pause or Resume, Skip and Stop, and Focus where it is offered (not on the iPhone, F3). Over
// other screens the small floating timer stays.

extension StudyTimer {
    /// How far the phase has run, 0 to 1 (1 for the stopwatch).
    func progress(_ seconds: Int) -> Double {
        guard state.durationMs > 0 else { return 1 }
        return Double(seconds) / (Double(state.durationMs) / 1000)
    }

    /// "Block 2 of 4 · Biology" for focus, the phase's name otherwise.
    var subtitle: String {
        let s = state
        if s.phase == "focus" {
            let subject = Self.subjectName(s.subject)
            let block = SL.tr("Block \(s.block) of \(s.longEvery)")
            return subject.isEmpty ? block : "\(block) · \(subject)"
        }
        return Self.phaseTitle(s.phase.isEmpty ? s.next : s.phase)
    }

    /// What VoiceOver says for the ring and the pill: "18:42 left, Block 2 of 4".
    func spoken(_ seconds: Int) -> String {
        SL.tr("\(InkTimerText.format(seconds)) left, \(subtitle)")
    }
}

/// The pill in Study's title bar while the timer runs or a phase waits; a tap opens the panel.
struct StudyTimerBarItem: View {
    let onOpen: () -> Void
    @State private var timer = StudyTimer.shared

    var body: some View {
        if timer.isVisible {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = timer.display(at: context.date)
                InkTimerPill(progress: timer.progress(seconds), time: Text(verbatim: InkTimerText.format(seconds)),
                             spoken: Text(verbatim: SL.tr("Study timer")) + Text(verbatim: ", " + timer.spoken(seconds)),
                             action: onOpen)
                .onChange(of: seconds) { _, value in
                    let s = timer.state
                    if value == 0 && s.running && !s.paused && s.phase != "stopwatch" { timer.tick() }
                }
            }
            .accessibilityIdentifier("study.timerPill")
        }
    }
}

/// The timer panel: the ring and what to do with the timer.
struct StudyTimerPanel: View {
    @State private var timer = StudyTimer.shared
    @State private var focus = FocusMode.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Tokens.Spacing.s6) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        let seconds = timer.display(at: context.date)
                        InkStudyTimer(progress: timer.isVisible ? timer.progress(seconds) : 0,
                                      time: Text(verbatim: InkTimerText.format(seconds)),
                                      label: Text(verbatim: timer.subtitle),
                                      spoken: Text(verbatim: timer.spoken(seconds)),
                                      side: typeSize.isAccessibilitySize ? 260 : 200)
                        .onChange(of: seconds) { _, value in
                            let s = timer.state
                            if value == 0 && s.running && !s.paused && s.phase != "stopwatch" { timer.tick() }
                        }
                    }
                    .padding(.top, Tokens.Spacing.s4)
                    presets
                    controls
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: .infinity)
            }
            .background(colors.surface)
            .navigationTitle(Text(s: "Study timer"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(Text(s: "Done")) { dismiss() }
                        .accessibilityIdentifier("timer.panel.done")
                }
            }
        }
        .accessibilityIdentifier("timer.panel")
    }

    /// Focus 25, Break 5, Long 15, Stopwatch: the phase running is chosen; another starts in its place.
    private var presets: some View {
        let s = timer.state
        return HStack(spacing: Tokens.Spacing.s2) {
            ForEach(TimerPreset.allCases) { preset in
                InkChip(Text(verbatim: preset.title(timer.settings)), isOn: Binding(
                    get: { s.running && s.phase == preset.rawValue },
                    set: { on in
                        guard on else { return }
                        if s.running { timer.stop() }
                        timer.start(preset.rawValue, subject: s.subject)
                    }
                ))
                .accessibilityIdentifier("timer.preset.\(preset.rawValue)")
            }
        }
        .frame(maxWidth: 420)
    }

    @ViewBuilder
    private var controls: some View {
        let s = timer.state
        VStack(spacing: Tokens.Spacing.s3) {
            if s.running {
                InkButton(variant: .primary) { s.paused ? timer.resume() : timer.pause() } label: {
                    SLabel(s.paused ? "Resume" : "Pause", systemImage: s.paused ? "play.fill" : "pause.fill")
                        .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("timer.pause")
                HStack(spacing: Tokens.Spacing.s3) {
                    InkButton(variant: .secondary) { timer.skip() } label: {
                        SLabel("Skip to the next phase", systemImage: "forward.end").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("timer.skip")
                    InkButton(variant: .secondary, role: .destructive) { timer.stop() } label: {
                        SLabel("Stop timer", systemImage: "stop").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("timer.stop")
                }
            } else {
                let next = s.next.isEmpty ? "focus" : s.next
                InkButton(variant: .primary) { timer.start(next, subject: s.subject) } label: {
                    Text(SL.tr("Start \(StudyTimer.phaseTitle(next))")).frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("timer.start")
            }
            // Focus mode is for the iPad; on the iPhone the system's Focus does this (F3).
            if sizeClass != .compact {
                InkButton(variant: .quiet) {
                    focus.isActive.toggle()
                    if focus.isActive { dismiss() }
                } label: {
                    SLabel(focus.isActive ? "Leave focus" : "Focus", systemImage: "scope")
                }
                .accessibilityIdentifier("timer.focus")
            }
        }
        .frame(maxWidth: 420)
    }
}
