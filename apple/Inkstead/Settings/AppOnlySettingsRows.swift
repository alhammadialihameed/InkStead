// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// The rows of flow 8 that the app-only round adds: the text size inside the
// app and the daily study reminder.

/// Settings › Appearance (and Accessibility) › Text size: a slider of five
/// stops between a small and a large A, with the size in percent.
struct TextSizeRow: View {
    let identifier: String
    @Environment(\.inkColors) private var colors
    @State private var position: Double = 1

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        let stops = TextScale.stops
        let shown = stops[min(max(Int(position.rounded()), 0), stops.count - 1)]
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                SettingLabel(Text(verbatim: AO.tr("Text size")), detail: Text(verbatim: AO.tr("Interface and markdown text")), scope: .followsYou)
                Spacer(minLength: Tokens.Spacing.s2)
                Text(verbatim: AO.percent(shown))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "textformat.size.smaller")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                Slider(value: $position, in: 0...Double(stops.count - 1), step: 1) { editing in
                    if !editing { settings.setTextScale(stops[Int(position.rounded())]) }
                }
                .accessibilityLabel(Text(verbatim: AO.tr("Text size")))
                .accessibilityValue(Text(verbatim: AO.percent(shown)))
                .accessibilityIdentifier(identifier)
                Image(systemName: "textformat.size.larger")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
        .onAppear { position = Double(stops.firstIndex(of: settings.textScale) ?? 1) }
        .onChange(of: settings.textScale) { _, value in position = Double(stops.firstIndex(of: value) ?? 1) }
        .settingsRow(identifier)
    }
}

/// Settings › Study › Daily reminder: on or off, and the time. Turning it on
/// asks for notifications; when they are off, it says where to turn them on.
struct StudyReminderRow: View {
    @Environment(\.inkColors) private var colors
    @Environment(\.openURL) private var openURL
    @State private var denied = false

    private var settings: AppSettings { AppSettings.shared }

    var body: some View {
        Toggle(isOn: Binding(get: { settings.studyReminder != nil }, set: { on in
            let time: StudyReminderTime? = on ? StudyReminderTime.standard : nil
            settings.setStudyReminder(time)
            Task { await plan(time, ask: on) }
        })) {
            SettingLabel(Text(verbatim: AO.tr("Daily reminder")), detail: Text(verbatim: AO.tr("A notification once a day, at a time you choose")),
                         scope: .followsYou)
        }
        .accessibilityIdentifier("settings.studyReminder")
        .settingsRow("settings.studyReminder")
        if let time = settings.studyReminder {
            DatePicker(selection: Binding(get: { time.date }, set: { date in
                let next = StudyReminderTime(date)
                settings.setStudyReminder(next)
                Task { await plan(next, ask: false) }
            }), displayedComponents: .hourAndMinute) {
                Text(verbatim: AO.tr("Time"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(colors.onSurface)
            }
            .accessibilityIdentifier("settings.studyReminder.time")
        }
        if denied, settings.studyReminder != nil {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                Label {
                    Text(verbatim: AO.tr("Notifications are off for Inkstead. Turn them on in Settings to get the reminder."))
                        .font(.footnote)
                        .multilineTextAlignment(.leading)
                } icon: {
                    Image(systemName: "bell.slash")
                }
                .foregroundStyle(colors.warning)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("settings.studyReminder.denied")
        }
    }

    @MainActor
    private func plan(_ time: StudyReminderTime?, ask: Bool) async {
        let allowed = await StudyReminder.apply(time, ask: ask)
        denied = !allowed
        guard ask || time == nil else { return }
        if let time {
            if allowed {
                SettingsNotice.shared.show(AO.tr("Study reminder at \(time.date.formatted(date: .omitted, time: .shortened))"))
            }
        } else {
            SettingsNotice.shared.show(AO.tr("Study reminder off"))
        }
    }
}
