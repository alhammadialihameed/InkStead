// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 8 Recording and assistant, the first three: Recording bar, Audio player and Transcript
// (design/elements/*.json). iOS has no control for any of them, so they are our own views from the element tokens.
// The waveform's numbers (bars a width holds, the played part, a skip arrow's symbol) are plain functions, so they
// are checked on the Mac too. The same names as on Android and HarmonyOS.

/// A button that draws only its own label (in the element's tokens, disabled colors included) with the press scale:
/// unlike `.plain` it doesn't fade a disabled button, since disabled uses on-surface-disabled, never opacity (#237).
struct InkPressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkPressButtonBody(configuration: configuration)
    }
}

private struct InkPressButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.96 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
    }
}

// MARK: Waveform

/// The numbers of a waveform: how many bars a width holds (3 pt bar, 2 pt gap), sampled from the levels, and how
/// many of them are played.
public enum InkWave {
    public static let bar: CGFloat = 3
    public static let gap: CGFloat = 2

    /// The bars `width` holds, each 0.12…1, sampled from `levels`.
    public static func bars(_ levels: [Double], width: CGFloat) -> [Double] {
        let n = max(1, Int(width / (bar + gap)))
        return (0..<n).map { i in
            let at = levels.isEmpty ? 0 : levels[min(levels.count - 1, i * levels.count / n)]
            return min(1, max(0.12, at))
        }
    }

    /// How many of `count` bars are played at `share` (0…1).
    public static func played(_ count: Int, share: Double) -> Int {
        Int((Double(count) * min(1, max(0, share))).rounded())
    }
}

/// A waveform with the played part, the playhead and the numbered marks (shares of the length). Decoration: the time
/// beside it and the position (an adjustable element) carry it.
public struct InkWaveform: View {
    let levels: [Double]
    let share: Double
    let marks: [Double]
    let height: CGFloat
    let played: Color
    let wave: Color
    let head: Color?
    let mark: Color
    let markNumber: Color

    public init(levels: [Double], share: Double, marks: [Double] = [], height: CGFloat = 28, played: Color, wave: Color,
                head: Color? = nil, mark: Color, markNumber: Color) {
        self.levels = levels
        self.share = share
        self.marks = marks
        self.height = height
        self.played = played
        self.wave = wave
        self.head = head
        self.mark = mark
        self.markNumber = markNumber
    }

    public var body: some View {
        GeometryReader { proxy in
            let bars = InkWave.bars(levels, width: proxy.size.width)
            let playedCount = InkWave.played(bars.count, share: share)
            ZStack(alignment: .leading) {
                HStack(spacing: InkWave.gap) {
                    ForEach(Array(bars.enumerated()), id: \.offset) { i, level in
                        Capsule()
                            .fill(i < playedCount ? played : wave)
                            .frame(width: InkWave.bar, height: max(3, level * height))
                    }
                }
                .frame(height: height)
                if let head {
                    Rectangle().fill(head).frame(width: 2, height: height + 6)
                        .offset(x: proxy.size.width * min(1, max(0, share)) - 1)
                }
                ForEach(Array(marks.enumerated()), id: \.offset) { i, at in
                    Text(verbatim: "\(i + 1)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(markNumber)
                        .padding(.horizontal, 3)
                        .background(RoundedRectangle(cornerRadius: 3).fill(mark))
                        .offset(x: proxy.size.width * min(1, max(0, at)) - 6, y: -height / 2 - 8)
                }
            }
            .frame(height: height)
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

// MARK: Recording bar

/// Recording bar (group 8, element 1), the capsule in the title bar: while recording the danger container with its
/// 1.5 pt danger edge (2.5 pt while the card is open), the breathing dot (still in e-ink and with Reduce Motion) and
/// the time; paused the warning container with the two bars and the word Paused. A tap opens the card.
/// VoiceOver: "Recording, 12 minutes 48 seconds, button. Double-tap to open recording controls." (`spoken`, `hint`).
public struct InkRecordingCapsule: View {
    let time: Text
    let isPaused: Bool
    let isOpen: Bool
    let pausedLabel: Text
    let spoken: Text
    let hint: Text?
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkEInk) private var eink
    @State private var breathe = false

    public init(time: Text, isPaused: Bool, isOpen: Bool = false, pausedLabel: Text, spoken: Text, hint: Text? = nil,
                action: @escaping () -> Void) {
        self.time = time
        self.isPaused = isPaused
        self.isOpen = isOpen
        self.pausedLabel = pausedLabel
        self.spoken = spoken
        self.hint = hint
        self.action = action
    }

    public var body: some View {
        let motion = InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
        let shape = Capsule()
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                if isPaused {
                    Image(systemName: "pause.fill").font(.caption.weight(.bold))
                        .foregroundStyle(RecordingBarTokens.pausedIcon(colors))
                    pausedLabel.font(.subheadline.weight(.semibold)).foregroundStyle(RecordingBarTokens.time(colors))
                } else {
                    Circle().fill(RecordingBarTokens.dot(colors)).frame(width: 8, height: 8)
                        .opacity(motion.moves && breathe ? 0.45 : 1)
                }
                time.font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(RecordingBarTokens.time(colors))
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 32)
            .background(shape.fill(isPaused ? RecordingBarTokens.paused(colors) : RecordingBarTokens.capsule(colors)))
            .overlay(shape.strokeBorder(isPaused ? RecordingBarTokens.pausedEdge(colors) : RecordingBarTokens.capsuleEdge(colors),
                                        lineWidth: isOpen ? 2.5 : 1.5))
            .frame(minHeight: motion.hitTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: RecordingBarTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(spoken)
        .accessibilityHint(hint ?? Text(verbatim: ""))
        .onAppear {
            guard motion.moves, !isPaused else { return }
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) { breathe = true }
        }
    }
}

/// A button of the recording card: Mark moment, Pause, Resume and Ask on the tonal fill; Stop on the danger fill with
/// its square. Disabled (Mark moment while paused) keeps its place, dimmed.
public struct InkRecordingButton: View {
    let systemImage: String
    let label: Text
    let isStop: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(systemImage: String, label: Text, isStop: Bool = false, action: @escaping () -> Void) {
        self.systemImage = systemImage
        self.label = label
        self.isStop = isStop
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label { label } icon: { Image(systemName: systemImage) }
        }
        .buttonStyle(InkTokenButtonStyle(
            fill: isStop ? RecordingBarTokens.stop(colors) : RecordingBarTokens.button(colors),
            label: isStop ? RecordingBarTokens.stopIcon(colors) : RecordingBarTokens.buttonLabel(colors),
            disabledFill: RecordingBarTokens.button(colors),
            disabledLabel: RecordingBarTokens.disabled(colors),
            focus: RecordingBarTokens.focus(colors)
        ))
    }
}

/// The recording card that grows from the capsule: the large time, the timeline so far with its numbered marks, the
/// live transcript (settled words, and the ones still settling muted) and the screen's buttons.
public struct InkRecordingCard<Buttons: View>: View {
    let time: Text
    let timelineLabel: Text
    let recorded: Double
    let marks: [Double]
    let live: Text?
    let tentative: Text?
    let buttons: Buttons

    @Environment(\.inkColors) private var colors

    public init(time: Text, timelineLabel: Text, recorded: Double, marks: [Double] = [], live: Text? = nil,
                tentative: Text? = nil, @ViewBuilder buttons: () -> Buttons) {
        self.time = time
        self.timelineLabel = timelineLabel
        self.recorded = recorded
        self.marks = marks
        self.live = live
        self.tentative = tentative
        self.buttons = buttons()
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            time.font(.largeTitle.weight(.semibold).monospacedDigit()).foregroundStyle(RecordingBarTokens.title(colors))
            timelineLabel.font(.caption).foregroundStyle(RecordingBarTokens.label(colors))
            InkTimeline(share: recorded, marks: marks)
                .padding(.top, Tokens.Spacing.s3)
            if live != nil || tentative != nil {
                (live.map { $0.foregroundColor(RecordingBarTokens.live(colors)) } ?? Text(verbatim: ""))
                    + Text(verbatim: " ")
                    + (tentative.map { $0.foregroundColor(RecordingBarTokens.tentative(colors)) } ?? Text(verbatim: ""))
            }
            HStack(spacing: Tokens.Spacing.s2) { buttons }
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(RecordingBarTokens.card(colors)))
        .overlay(shape.strokeBorder(RecordingBarTokens.cardEdge(colors), lineWidth: 1))
    }
}

/// The timeline so far: the track, the recorded part and the numbered marks. Decoration: the time carries it.
struct InkTimeline: View {
    let share: Double
    let marks: [Double]

    @Environment(\.inkColors) private var colors

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(RecordingBarTokens.track(colors)).frame(height: 4)
                Capsule().fill(RecordingBarTokens.recorded(colors))
                    .frame(width: proxy.size.width * min(1, max(0, share)), height: 4)
                ForEach(Array(marks.enumerated()), id: \.offset) { i, at in
                    Text(verbatim: "\(i + 1)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(RecordingBarTokens.markNumber(colors))
                        .padding(.horizontal, 3)
                        .background(RoundedRectangle(cornerRadius: 3).fill(RecordingBarTokens.mark(colors)))
                        .offset(x: proxy.size.width * min(1, max(0, at)) - 6, y: -12)
                }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}

// MARK: Audio player

/// The audio player's play button: the accent circle with Play or Pause, read as what it does now ("Play, button").
public struct InkPlayButton: View {
    let isPlaying: Bool
    let playLabel: Text
    let pauseLabel: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    public init(isPlaying: Bool, playLabel: Text, pauseLabel: Text, action: @escaping () -> Void) {
        self.isPlaying = isPlaying
        self.playLabel = playLabel
        self.pauseLabel = pauseLabel
        self.action = action
    }

    public var body: some View {
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.title3)
                .foregroundStyle(isEnabled ? AudioPlayerTokens.playIcon(colors) : AudioPlayerTokens.disabled(colors))
                .frame(width: side, height: side)
                .background(Circle().fill(isEnabled ? AudioPlayerTokens.play(colors) : AudioPlayerTokens.progressTrack(colors)))
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Circle(), color: AudioPlayerTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(isPlaying ? pauseLabel : playLabel)
    }
}

/// The audio player's skip button: the system's gobackward.N or goforward.N arrow with the chosen seconds drawn in it
/// (5, 10, 15, 30, 45, 60, 75 or 90), so the setting shows once and as set; another number gets the plain arrow with
/// the number written in. The full touch target; VoiceOver reads `label` ("Back 15 seconds, button").
public struct InkSkipButton: View {
    let isBack: Bool
    let seconds: Int
    let label: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @Environment(\.inkEInk) private var eink

    public init(isBack: Bool, seconds: Int, label: Text, action: @escaping () -> Void) {
        self.isBack = isBack
        self.seconds = seconds
        self.label = label
        self.action = action
    }

    /// The SF Symbols that carry their own number.
    static let numbered: Set<Int> = [5, 10, 15, 30, 45, 60, 75, 90]

    /// The symbol for a skip of `seconds`, and whether the number must be written in.
    static func symbol(back: Bool, seconds: Int) -> (name: String, writesNumber: Bool) {
        let base = back ? "gobackward" : "goforward"
        return numbered.contains(seconds) ? ("\(base).\(seconds)", false) : (base, true)
    }

    public var body: some View {
        let side = eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
        let symbol = Self.symbol(back: isBack, seconds: seconds)
        let color = isEnabled ? AudioPlayerTokens.icon(colors) : AudioPlayerTokens.disabled(colors)
        Button(action: action) {
            ZStack {
                Image(systemName: symbol.name).font(.title3).foregroundStyle(color)
                if symbol.writesNumber {
                    Text(verbatim: "\(seconds)").font(.system(size: 8, weight: .bold).monospacedDigit()).foregroundStyle(color)
                        .padding(.top, 2)
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: Circle(), color: AudioPlayerTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
    }
}

/// Audio player (group 8, element 2): the title, play with the skip buttons on either side, the waveform with the
/// played part and the numbered marks, the time and the speed button. The waveform is the position for VoiceOver:
/// "Position, 14 minutes 2 seconds of 48 minutes, adjustable" (`position`); swiping up or down skips.
public struct InkAudioPlayer: View {
    let title: Text
    let isPlaying: Bool
    let levels: [Double]
    let share: Double
    let marks: [Double]
    let time: Text
    let speed: Text
    let position: Text
    let positionLabel: Text
    let skipSeconds: Int
    let labels: Labels
    let onPlay: () -> Void
    let onSkip: (_ back: Bool) -> Void
    let onSpeed: () -> Void

    /// The words of the player's buttons, from the app.
    public struct Labels {
        let play: Text
        let pause: Text
        let back: Text
        let forward: Text
        let speed: Text

        public init(play: Text, pause: Text, back: Text, forward: Text, speed: Text) {
            self.play = play
            self.pause = pause
            self.back = back
            self.forward = forward
            self.speed = speed
        }
    }

    @Environment(\.inkColors) private var colors

    public init(title: Text, isPlaying: Bool, levels: [Double], share: Double, marks: [Double] = [], time: Text,
                speed: Text, position: Text, positionLabel: Text, skipSeconds: Int = 15, labels: Labels,
                onPlay: @escaping () -> Void, onSkip: @escaping (_ back: Bool) -> Void, onSpeed: @escaping () -> Void) {
        self.title = title
        self.isPlaying = isPlaying
        self.levels = levels
        self.share = share
        self.marks = marks
        self.time = time
        self.speed = speed
        self.position = position
        self.positionLabel = positionLabel
        self.skipSeconds = skipSeconds
        self.labels = labels
        self.onPlay = onPlay
        self.onSkip = onSkip
        self.onSpeed = onSpeed
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            title.font(.subheadline.weight(.semibold)).foregroundStyle(AudioPlayerTokens.title(colors)).lineLimit(1)
            HStack(spacing: Tokens.Spacing.s1) {
                InkSkipButton(isBack: true, seconds: skipSeconds, label: labels.back) { onSkip(true) }
                InkPlayButton(isPlaying: isPlaying, playLabel: labels.play, pauseLabel: labels.pause, action: onPlay)
                InkSkipButton(isBack: false, seconds: skipSeconds, label: labels.forward) { onSkip(false) }
                InkWaveform(levels: levels, share: share, marks: marks, played: AudioPlayerTokens.played(colors),
                            wave: AudioPlayerTokens.wave(colors), head: AudioPlayerTokens.head(colors),
                            mark: AudioPlayerTokens.mark(colors), markNumber: AudioPlayerTokens.markNumber(colors))
                    .padding(.leading, Tokens.Spacing.s2)
                    .accessibilityHidden(false)
                    .accessibilityElement()
                    .accessibilityLabel(positionLabel)
                    .accessibilityValue(position)
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: onSkip(false)
                        case .decrement: onSkip(true)
                        @unknown default: break
                        }
                    }
            }
            HStack {
                time.font(.caption.monospacedDigit()).foregroundStyle(AudioPlayerTokens.time(colors))
                Spacer()
                Button(action: onSpeed) {
                    speed.font(.footnote.monospacedDigit()).foregroundStyle(AudioPlayerTokens.icon(colors))
                        .padding(.horizontal, Tokens.Spacing.s2)
                        .frame(minHeight: 28)
                        .overlay(Capsule().strokeBorder(AudioPlayerTokens.speedEdge(colors), lineWidth: 1))
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(InkPressButtonStyle())
                .accessibilityLabel(labels.speed)
                .accessibilityValue(speed)
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(AudioPlayerTokens.bar(colors)))
        .overlay(shape.strokeBorder(AudioPlayerTokens.edge(colors), lineWidth: 1))
    }
}

// MARK: Transcript

/// The part of a passage to show on the accent: the word playing now, by character offsets. Pure, for the tests.
public enum InkTranscriptWord {
    /// `text` split at the word from `start` to `end` (character offsets); out of range gives everything before.
    public static func split(_ text: String, start: Int, end: Int) -> (before: String, word: String, after: String) {
        guard start >= 0, end > start, end <= text.count else { return (text, "", "") }
        let a = text.index(text.startIndex, offsetBy: start)
        let b = text.index(text.startIndex, offsetBy: end)
        return (String(text[..<a]), String(text[a..<b]), String(text[b...]))
    }
}

/// Transcript (group 8, element 3), one passage: the speaker and start time, a marked moment's number, and the words.
/// The passage playing now has the accent container with its 1.5 pt accent edge and the word on the accent. A tap
/// plays from here. VoiceOver: "Sam, 4 minutes 10 seconds. The period does not depend on the mass. Playing." with the
/// playing state in `spoken`; extra actions (Copy text, Insert as text box, Edit cue) come from the screen.
public struct InkTranscriptPassage: View {
    let speaker: Text
    let time: Text
    let text: String
    let mark: Int?
    let isCurrent: Bool
    let word: (start: Int, end: Int)?
    let spoken: Text
    let onPlay: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(speaker: Text, time: Text, text: String, mark: Int? = nil, isCurrent: Bool = false,
                word: (start: Int, end: Int)? = nil, spoken: Text, onPlay: @escaping () -> Void) {
        self.speaker = speaker
        self.time = time
        self.text = text
        self.mark = mark
        self.isCurrent = isCurrent
        self.word = word
        self.spoken = spoken
        self.onPlay = onPlay
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        let textColor = isCurrent ? TranscriptTokens.currentText(colors) : TranscriptTokens.text(colors)
        Button(action: onPlay) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                HStack(spacing: Tokens.Spacing.s2) {
                    if let mark {
                        Text(verbatim: "\(mark)").font(.caption2.weight(.semibold)).foregroundStyle(TranscriptTokens.markNumber(colors))
                            .padding(.horizontal, 4)
                            .background(RoundedRectangle(cornerRadius: 3).fill(TranscriptTokens.mark(colors)))
                    }
                    speaker.font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCurrent ? TranscriptTokens.currentText(colors) : TranscriptTokens.speaker(colors))
                    time.font(.caption.monospacedDigit())
                        .foregroundStyle(isCurrent ? TranscriptTokens.currentText(colors) : TranscriptTokens.time(colors))
                }
                passageText(textColor)
                    .font(.body)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Tokens.Spacing.s3)
            .background(shape.fill(isCurrent ? TranscriptTokens.current(colors) : .clear))
            .overlay { if isCurrent { shape.strokeBorder(TranscriptTokens.currentEdge(colors), lineWidth: 1.5) } }
            .contentShape(shape)
        }
        .buttonStyle(InkPressButtonStyle())
        .modifier(InkFocusRing(shape: shape, color: TranscriptTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func passageText(_ color: Color) -> Text {
        guard isCurrent, let word else { return Text(verbatim: text).foregroundColor(color) }
        let parts = InkTranscriptWord.split(text, start: word.start, end: word.end)
        var highlighted = AttributedString(parts.word)
        highlighted.backgroundColor = TranscriptTokens.word(colors)
        highlighted.foregroundColor = TranscriptTokens.wordText(colors)
        return Text(verbatim: parts.before).foregroundColor(color) + Text(highlighted)
            + Text(verbatim: parts.after).foregroundColor(color)
    }
}

/// The card while the transcript is made: "Still transcribing, 40 % ready", what it means, the progress and Stop.
public struct InkTranscribingCard: View {
    let text: Text
    let detail: Text
    let fraction: Double
    let actionLabel: Text
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    public init(text: Text, detail: Text, fraction: Double, actionLabel: Text, action: @escaping () -> Void) {
        self.text = text
        self.detail = detail
        self.fraction = fraction
        self.actionLabel = actionLabel
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            text.font(.subheadline.weight(.semibold)).foregroundStyle(TranscriptTokens.cardText(colors))
            detail.font(.footnote).foregroundStyle(TranscriptTokens.cardDetail(colors))
            ProgressView(value: min(1, max(0, fraction)))
                .tint(TranscriptTokens.progress(colors))
            Button(action: action) { actionLabel }
                .buttonStyle(InkTokenButtonStyle(fill: nil, label: TranscriptTokens.cardAction(colors), disabledFill: nil,
                                                 disabledLabel: TranscriptTokens.disabled(colors), focus: TranscriptTokens.focus(colors)))
        }
        .padding(Tokens.Spacing.s3)
        .background(shape.fill(TranscriptTokens.card(colors)))
    }
}
