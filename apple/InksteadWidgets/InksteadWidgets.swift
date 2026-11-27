// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import InkDesign
import SwiftUI
import WidgetKit

// The widgets of ORG-14: quick capture (Write and Type), Today (tasks and
// agenda written by the app), and a Control Center control for "Quick note".

@main
struct InksteadWidgets: WidgetBundle {
    init() {
        // M9: a crash of the extension waits in the app group for the app (PLT-14).
        if let folder = SharedCrashes.folder {
            CrashCapture.install(dir: folder, launchMs: 0, process: "widgets")
        }
    }

    var body: some Widget {
        CaptureWidget()
        TodayWidget()
        QuickNoteControl()
        #if canImport(ActivityKit)
        StudyTimerLiveActivity()
        #endif
    }
}

private func tr(_ key: String.LocalizationValue) -> String {
    String(localized: key, table: "Knowledge")
}

/// Widgets follow the system's light and dark only: the design system's theme for the scheme.
private struct WidgetTheme: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let colors = InkWidget.theme(dark: scheme == .dark).colors
        content
            .environment(\.inkColors, colors)
            .containerBackground(InkWidget.fill(colors), for: .widget)
    }
}

// MARK: - Capture

struct CaptureEntry: TimelineEntry {
    let date: Date
}

struct CaptureProvider: TimelineProvider {
    func placeholder(in context: Context) -> CaptureEntry { CaptureEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (CaptureEntry) -> Void) { completion(CaptureEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<CaptureEntry>) -> Void) {
        completion(Timeline(entries: [CaptureEntry(date: .now)], policy: .never))
    }
}

struct CaptureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CaptureShared.captureKind, provider: CaptureProvider()) { _ in
            CaptureWidgetView()
                .modifier(WidgetTheme())
        }
        .configurationDisplayName(tr("Quick capture"))
        .description(tr("Start a handwritten or typed note in one tap."))
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

private struct CaptureWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "square.and.pencil").font(.title2)
            }
            .widgetURL(URL(string: "inkstead://capture?via=widget"))
            .accessibilityLabel(Text(verbatim: tr("Quick note")))
        case .accessoryRectangular:
            HStack {
                Image(systemName: "square.and.pencil")
                Text(verbatim: tr("Quick note")).font(.headline)
            }
            .widgetURL(URL(string: "inkstead://capture?via=widget"))
        default:
            VStack(spacing: 8) {
                captureButton(kind: "notebook", title: tr("Write"), icon: "pencil.tip")
                captureButton(kind: "note", title: tr("Type"), icon: "keyboard")
                if family == .systemMedium {
                    Link(destination: URL(string: "inkstead://daily")!) {
                        Label { Text(verbatim: tr("Today's note")) } icon: { Image(systemName: "calendar") }
                            .font(.subheadline)
                    }
                }
            }
        }
    }

    private func captureButton(kind: String, title: String, icon: String) -> some View {
        // The Widget element's buttons: Write is the main one in the accent, Type on the sunken fill.
        Link(destination: URL(string: "inkstead://capture?kind=\(kind)&via=widget")!) {
            Label { Text(verbatim: title) } icon: { Image(systemName: icon) }
        }
        .buttonStyle(InkWidgetButtonStyle(isMain: kind == "notebook"))
    }
}

// MARK: - Today

struct TodayEntry: TimelineEntry {
    let date: Date
    let snapshot: CaptureShared.TodaySnapshot?
}

struct TodayProvider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: .now, snapshot: CaptureShared.TodaySnapshot(
            date: "", items: [CaptureShared.TodayItem(text: tr("Read chapter 4"), time: "09:00", isEvent: false)], openCount: 1
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry(date: .now, snapshot: CaptureShared.readToday()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // The app reloads this widget when its tasks change; midnight starts a new day.
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(86_400))
        completion(Timeline(entries: [TodayEntry(date: .now, snapshot: CaptureShared.readToday())], policy: .after(midnight)))
    }
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: CaptureShared.todayKind, provider: TodayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .modifier(WidgetTheme())
                .widgetURL(URL(string: "inkstead://tasks"))
        }
        .configurationDisplayName(tr("Today"))
        .description(tr("Today's tasks and agenda."))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

private struct TodayWidgetView: View {
    let entry: TodayEntry
    @Environment(\.widgetFamily) private var family
    @Environment(\.inkColors) private var colors

    private var items: [CaptureShared.TodayItem] {
        guard let snapshot = entry.snapshot else { return [] }
        let today = ISO8601DateFormatter.string(from: entry.date, timeZone: .current, formatOptions: [.withFullDate])
        guard snapshot.date == today else { return [] }
        return snapshot.items
    }

    private var limit: Int {
        switch family {
        case .systemSmall: 3
        case .systemMedium: 4
        default: 10
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.date, format: .dateTime.weekday(.wide).day())
                    .font(.headline)
                Spacer()
                Link(destination: URL(string: "inkstead://capture?via=widget")!) {
                    Image(systemName: "square.and.pencil").foregroundStyle(colors.accent)
                }
                .accessibilityLabel(Text(verbatim: tr("Quick note")))
            }
            if entry.snapshot?.locked == true {
                Spacer()
                InkWidgetEmpty(Text(verbatim: tr("Open Inkstead to see today.")), systemImage: "lock.fill")
                Spacer()
            } else if items.isEmpty {
                Spacer()
                InkWidgetEmpty(Text(verbatim: tr("Nothing due today.")))
                Spacer()
            } else {
                ForEach(Array(items.prefix(limit).enumerated()), id: \.offset) { _, item in
                    InkWidgetLine(item.text, isEvent: item.isEvent, time: item.time)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Control

struct QuickNoteControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: CaptureShared.controlKind) {
            ControlWidgetButton(action: QuickNoteIntent()) {
                Label { Text(verbatim: tr("Quick note")) } icon: { Image(systemName: InkQuickNoteControl.systemImage) }
            }
            .tint(InkQuickNoteControl.tint)
        }
        .displayName(LocalizedStringResource("Quick note", table: "Knowledge"))
        .description(LocalizedStringResource("Opens a new note in the Inbox folder.", table: "Knowledge"))
    }
}

#if canImport(ActivityKit)
import ActivityKit

/// The study timer on the Lock Screen and in the Dynamic Island (LRN-09).
/// The countdown is drawn by the system from the end time, so it runs
/// while the app is closed.
struct StudyTimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StudyTimerAttributes.self) { context in
            // The Live Activity element, in the theme for the lock screen's scheme.
            LockScreenTimer(context: context, title: title(context), kind: kind(context)) { countdown(context) }
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: kind(context).systemImage).foregroundStyle(InkActivity.islandAccent) }
                DynamicIslandExpandedRegion(.center) { Text(title(context)).font(.headline) }
                DynamicIslandExpandedRegion(.trailing) { countdown(context).monospacedDigit() }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                countdown(context).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }

    private func kind(_ context: ActivityViewContext<StudyTimerAttributes>) -> InkActivityKind {
        if context.state.pausedRemaining != nil { return .paused }
        return context.state.phase == "focus" ? .focus : .breakTime
    }

    private func title(_ context: ActivityViewContext<StudyTimerAttributes>) -> String {
        if context.state.pausedRemaining != nil { return context.attributes.pausedTitle }
        return context.state.phase == "focus" ? context.attributes.focusTitle : context.attributes.breakTitle
    }

    @ViewBuilder
    private func countdown(_ context: ActivityViewContext<StudyTimerAttributes>) -> some View {
        if let left = context.state.pausedRemaining {
            Text(String(format: "%d:%02d", Int(left) / 60, Int(left) % 60))
        } else {
            Text(timerInterval: Date()...max(Date(), context.state.endsAt), countsDown: true)
        }
    }
}
/// The lock screen's Live Activity: the element's icon, title, subject and time on its tint.
private struct LockScreenTimer<Time: View>: View {
    let context: ActivityViewContext<StudyTimerAttributes>
    let title: String
    let kind: InkActivityKind
    @ViewBuilder let time: () -> Time
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors = InkWidget.theme(dark: scheme == .dark).colors
        InkActivityView(kind: kind, title: Text(verbatim: title),
                        line: context.attributes.subject.isEmpty ? nil : Text(verbatim: context.attributes.subject)) {
            time()
        } buttons: {
            EmptyView()
        }
        .environment(\.inkColors, colors)
        .activityBackgroundTint(InkActivity.fill(colors))
    }
}
#endif
