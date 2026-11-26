// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 10 System: Widget, Live Activity and Control Center control (design/elements/*.json). These are native:
// WidgetKit, ActivityKit and ControlWidgetButton own the shape, the wallpaper, the lock screen's vibrant look, the
// Dynamic Island, the press and the focus ring. What we give them lives here: the widget's and the activity's inside
// in our tokens, a button style that works with Button(intent:) and Link, and the control's symbol and tint. The
// extension keeps its configurations and intents; it builds these views inside them. Light and dark follow the
// system, so the extension puts `Tokens.light` or `Tokens.dark` in `inkColors` from its color scheme.

// MARK: Widget

/// The fill the widget's `containerBackground` takes, and the other widget colors, from the element tokens.
public enum InkWidget {
    public static func fill(_ colors: Tokens.Color) -> Color { WidgetTokens.fill(colors) }

    /// The theme for the system's color scheme: widgets follow light and dark only.
    public static func theme(dark: Bool) -> Tokens.Theme { dark ? .dark : .light }
}

/// Widget (group 10, element 1), its buttons: Write filled in the accent (the main one, marked accentable for the
/// tinted looks), Type and Photo on the sunken fill with their edge. Works on Button(intent:) and Link.
public struct InkWidgetButtonStyle: ButtonStyle {
    let isMain: Bool

    public init(isMain: Bool) {
        self.isMain = isMain
    }

    public func makeBody(configuration: Configuration) -> some View {
        InkWidgetButtonBody(configuration: configuration, isMain: isMain)
    }
}

private struct InkWidgetButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isMain: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        configuration.label
            .font(.headline)
            .foregroundStyle(isMain ? WidgetTokens.buttonLabel(colors) : WidgetTokens.button2Label(colors))
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
            .background(shape.fill(isMain ? WidgetTokens.button(colors) : WidgetTokens.button2(colors)))
            .overlay { if !isMain { shape.strokeBorder(WidgetTokens.button2Edge(colors), lineWidth: 1) } }
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// The widget's title line: the mark in the accent and the title.
public struct InkWidgetTitle: View {
    let title: Text
    let systemImage: String

    @Environment(\.inkColors) private var colors

    public init(_ title: Text, systemImage: String) {
        self.title = title
        self.systemImage = systemImage
    }

    public var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: systemImage).foregroundStyle(WidgetTokens.icon(colors)).accessibilityHidden(true)
            title.font(.headline).foregroundStyle(WidgetTokens.title(colors))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A line of Today: a task's mark (an event's calendar in the accent), its words, the time; overdue in danger with
/// the word (never color alone). VoiceOver: "Hand in lab report, overdue." (`overdue`).
public struct InkWidgetLine: View {
    let text: String
    let isEvent: Bool
    let time: String?
    let overdue: Text?

    @Environment(\.inkColors) private var colors

    public init(_ text: String, isEvent: Bool = false, time: String? = nil, overdue: Text? = nil) {
        self.text = text
        self.isEvent = isEvent
        self.time = time
        self.overdue = overdue
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: isEvent ? "calendar" : "square").font(.caption)
                .foregroundStyle(overdue != nil ? WidgetTokens.overdue(colors) : isEvent ? WidgetTokens.icon(colors) : WidgetTokens.taskMark(colors))
                .accessibilityHidden(true)
            Text(verbatim: text).font(.subheadline).foregroundStyle(WidgetTokens.text(colors)).lineLimit(1)
            Spacer(minLength: 0)
            if let overdue {
                overdue.font(.caption.weight(.semibold)).foregroundStyle(WidgetTokens.overdue(colors))
            } else if let time {
                Text(verbatim: time).font(.caption.monospacedDigit()).foregroundStyle(WidgetTokens.meta(colors))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// When a widget has nothing to show it says why, in the meta color with its icon; never dimmed.
public struct InkWidgetEmpty: View {
    let text: Text
    let systemImage: String

    @Environment(\.inkColors) private var colors

    public init(_ text: Text, systemImage: String = "checkmark.circle") {
        self.text = text
        self.systemImage = systemImage
    }

    public var body: some View {
        Label { text } icon: { Image(systemName: systemImage) }
            .font(.subheadline)
            .foregroundStyle(WidgetTokens.meta(colors))
    }
}

// MARK: Live Activity

/// What a Live Activity shows: the study timer (focus or break), paused, or a recording; its symbol.
public enum InkActivityKind: String, CaseIterable, Sendable {
    case focus, breakTime, paused, recording

    public var systemImage: String {
        switch self {
        case .focus: "timer"
        case .breakTime: "cup.and.saucer"
        case .paused: "pause.circle"
        case .recording: "waveform"
        }
    }
}

/// Live Activity (group 10, element 2), on the lock screen: the kind's icon in the accent (a recording's dot in
/// danger), the title and line, the time (the system's Text(timerInterval:) from the extension), the progress and at
/// most two buttons (Pause or Resume, Leave focus or Stop) that the extension makes with Button(intent:) and
/// InkActivityButtonStyle. VoiceOver reads it as one group: "Focus, Biology, Block 2 of 4, 18 minutes 42 seconds left."
public struct InkActivityView<Time: View, Buttons: View>: View {
    let kind: InkActivityKind
    let title: Text
    let line: Text?
    let progress: Double?
    let time: Time
    let buttons: Buttons

    @Environment(\.inkColors) private var colors

    public init(kind: InkActivityKind, title: Text, line: Text? = nil, progress: Double? = nil, @ViewBuilder time: () -> Time,
                @ViewBuilder buttons: () -> Buttons) {
        self.kind = kind
        self.title = title
        self.line = line
        self.progress = progress
        self.time = time()
        self.buttons = buttons()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s3) {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: kind.systemImage).font(.title2).foregroundStyle(LiveActivityTokens.icon(colors))
                    if kind == .recording {
                        Circle().fill(LiveActivityTokens.recording(colors)).frame(width: 8, height: 8).offset(x: 3, y: -2)
                    }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    title.font(.headline).foregroundStyle(LiveActivityTokens.title(colors))
                    if let line { line.font(.caption).foregroundStyle(LiveActivityTokens.text(colors)) }
                }
                Spacer(minLength: Tokens.Spacing.s2)
                time.font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(LiveActivityTokens.time(colors))
            }
            if let progress {
                ProgressView(value: min(1, max(0, progress)))
                    .tint(LiveActivityTokens.progress(colors))
                    .background(Capsule().fill(LiveActivityTokens.track(colors)))
            }
            HStack(spacing: Tokens.Spacing.s2) { buttons }
        }
        .padding(Tokens.Spacing.s4)
    }
}

/// A Live Activity's button (Pause, Resume, Leave focus, Stop): the sunken fill with its edge. Works on
/// Button(intent:).
public struct InkActivityButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        InkActivityButtonBody(configuration: configuration)
    }
}

private struct InkActivityButtonBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = Capsule()
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(LiveActivityTokens.buttonLabel(colors))
            .padding(.horizontal, Tokens.Spacing.s4)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(shape.fill(LiveActivityTokens.button(colors)))
            .overlay(shape.strokeBorder(LiveActivityTokens.buttonEdge(colors), lineWidth: 1))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// The Live Activity's tint for `activityBackgroundTint`, and the Dynamic Island's colors (always black, its content
/// in the dark appearance).
public enum InkActivity {
    public static func fill(_ colors: Tokens.Color) -> Color { LiveActivityTokens.fill(colors) }

    /// The Dynamic Island's content color: the dark theme's accent, which reaches 10.7:1 on its black.
    public static var islandAccent: Color { LiveActivityTokens.icon(Tokens.Theme.dark.colors) }
}

// MARK: Control Center control

/// Control Center control (group 10, element 3): what we give the system's ControlWidgetButton, the symbol and the
/// tint. The tint is one fixed color, the light theme's accent: the system may put white on it, which the light accent
/// holds at 6.4:1 and the dark accent only at 2.0:1. VoiceOver: "Quick note, Inkstead, button" (the system's).
public enum InkQuickNoteControl {
    public static let systemImage = "square.and.pencil"
    public static var tint: Color { ControlCenterControlTokens.symbol(Tokens.Theme.light.colors) }
}

/// A picture of the control as the system draws it, for the gallery and the docs: the tile, the symbol in the tint,
/// the title and Inkstead under it. The app never draws this itself.
public struct InkControlTile: View {
    let title: Text
    let subtitle: Text
    let isActive: Bool

    @Environment(\.inkColors) private var colors

    public init(title: Text, subtitle: Text, isActive: Bool = false) {
        self.title = title
        self.subtitle = subtitle
        self.isActive = isActive
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: InkQuickNoteControl.systemImage).font(.title3)
                .foregroundStyle(isActive ? ControlCenterControlTokens.activeLabel(colors) : InkQuickNoteControl.tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(isActive ? ControlCenterControlTokens.active(colors) : .clear))
            VStack(alignment: .leading, spacing: 0) {
                title.font(.subheadline.weight(.semibold)).foregroundStyle(ControlCenterControlTokens.title(colors))
                subtitle.font(.caption).foregroundStyle(ControlCenterControlTokens.subtitle(colors))
            }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(width: 160, height: 72, alignment: .leading)
        .background(shape.fill(ControlCenterControlTokens.tile(colors)))
        .accessibilityElement(children: .combine)
    }
}
