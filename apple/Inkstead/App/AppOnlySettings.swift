// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import UserNotifications

// The settings of flow 8 that need no core change: the text size inside the
// app, the tap timeout and the study reminder. They follow you with the same
// keys and values as on Android and HarmonyOS (SYN-10). Their strings live in
// Resources/AppOnly.xcstrings (en, nl, ar), apart from the main table, so
// parallel branches merge cleanly.

/// Strings of the app-only rounds, in the in-app language.
enum AO {
    static let table = "AppOnly"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }

    /// "62%" in the in-app language's digits and sign.
    static func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.precision(.fractionLength(0)).locale(AppSettings.shared.locale))
    }
}

extension SyncedSetting {
    /// Settings › Appearance › Text size, in percent (an integer).
    static let textScale = "md.fontScale"
    /// Settings › Gestures and keyboard › Tap timeout, in milliseconds (an integer).
    static let tapTimeout = "ui.gestures.tapTimeout"
    /// Settings › Study › Daily reminder: "19:00", or "off".
    static let studyReminder = "study.dailyReminder"

    /// An integer value; JSON numbers and strings of digits both count.
    static func int(_ json: String?) -> Int? {
        guard let json else { return nil }
        let trimmed = json.trimmingCharacters(in: CharacterSet(charactersIn: " \n\"")).trimmingCharacters(in: .whitespaces)
        if let value = Int(trimmed) { return value }
        return Double(trimmed).map { Int($0.rounded()) }
    }
}

/// Settings › Appearance › Text size (flow 8): interface and Markdown text,
/// in percent on top of the size set for the device. The five stops of the
/// slider are those of Android and HarmonyOS; on the iPad each stop is a step
/// of Dynamic Type.
enum TextScale {
    static let `default` = 100
    static let stops = [85, 100, 115, 130, 150]

    /// The stop nearest `percent`; the default for none.
    static func clean(_ percent: Int?) -> Int {
        guard let percent else { return Self.default }
        return stops.min { abs($0 - percent) < abs($1 - percent) } ?? Self.default
    }

    /// How many Dynamic Type steps a stop moves: -1, 0, 1, 2 or 3.
    static func steps(_ percent: Int) -> Int {
        (stops.firstIndex(of: clean(percent)) ?? 1) - 1
    }

    /// The device's size moved by the app's steps, within the sizes there are.
    static func size(_ system: DynamicTypeSize, percent: Int) -> DynamicTypeSize {
        let all = DynamicTypeSize.allCases
        guard let index = all.firstIndex(of: system) else { return system }
        let moved = min(max(index + steps(percent), 0), all.count - 1)
        return all[moved]
    }
}

/// Settings › Gestures and keyboard › Tap timeout (flow 8): how long a two- or
/// three-finger tap on the page may take. The values are Android's.
enum TapTimeout: Int, CaseIterable, Identifiable {
    case short = 200
    case normal = 250
    case long = 350

    var id: Int { rawValue }
    var ms: Int { rawValue }
    var seconds: TimeInterval { TimeInterval(rawValue) / 1000 }

    /// The nearest of the three; Normal when there is none.
    static func from(ms: Int?) -> TapTimeout {
        guard let ms else { return .normal }
        return allCases.min { abs($0.ms - ms) < abs($1.ms - ms) } ?? .normal
    }

    var title: String {
        switch self {
        case .short: AO.tr("Short")
        case .normal: AO.tr("Normal")
        case .long: AO.tr("Long")
        }
    }
}

/// A tap of two or three fingers that counts only when the fingers come up
/// within the tap timeout.
final class TimedTapGestureRecognizer: UITapGestureRecognizer {
    /// When the first touch of the tap landed (seconds, `UITouch.timestamp`).
    private(set) var began: TimeInterval?
    /// False for a double tap, which takes longer than one tap.
    var enforcesTimeout = true

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if began == nil { began = event.timestamp }
        super.touchesBegan(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if enforcesTimeout, let began, event.timestamp - began > AppSettings.shared.tapTimeout.seconds {
            state = .failed
            return
        }
        super.touchesEnded(touches, with: event)
    }

    override func reset() {
        super.reset()
        began = nil
    }
}

/// Settings › Study › Daily reminder: a time of day on this device's clock.
struct StudyReminderTime: Equatable {
    let hour: Int
    let minute: Int

    init?(hour: Int, minute: Int) {
        guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    /// The time the row offers when the reminder is turned on, as in the design.
    static let standard = StudyReminderTime(hour: 19, minute: 0)!

    /// "19:00", or "off" for no reminder.
    static func encode(_ time: StudyReminderTime?) -> String {
        guard let time else { return "off" }
        return String(format: "%02d:%02d", time.hour, time.minute)
    }

    static func decode(_ value: String?) -> StudyReminderTime? {
        let parts = (value ?? "").trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else { return nil }
        return StudyReminderTime(hour: hour, minute: minute)
    }

    var components: DateComponents { DateComponents(hour: hour, minute: minute) }

    /// The next time it rings after `now`: today at this time if that is
    /// still ahead, else tomorrow.
    func next(after now: Date, calendar: Calendar = .current) -> Date {
        calendar.nextDate(after: now, matching: components, matchingPolicy: .nextTime) ?? now
    }

    /// A date today at this time, for the time picker.
    var date: Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }

    init(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        hour = parts.hour ?? 19
        minute = parts.minute ?? 0
    }
}

/// The daily study notification: one repeating request on this device. The
/// time follows you; each device schedules its own.
enum StudyReminder {
    static let identifier = "inkstead.study.reminder"

    /// Plans or removes the notification for `time`. Asks for permission
    /// only when `ask` is set (the person just turned it on); returns
    /// false when notifications are not allowed.
    @discardableResult
    static func apply(_ time: StudyReminderTime?, ask: Bool = false) async -> Bool {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let time else { return true }
        // StatesStudySyncUITests: notifications are off for Inkstead.
        if SSSTestState.isOn(.notificationsOff) { return false }
        let status = await center.notificationSettings().authorizationStatus
        var allowed = [.authorized, .provisional, .ephemeral].contains(status)
        if !allowed, status == .notDetermined, ask {
            allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        }
        guard allowed else { return false }
        try? await center.add(request(time))
        return true
    }

    static func request(_ time: StudyReminderTime) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = AO.tr("Time to study")
        content.body = AO.tr("A few minutes of cards keeps them fresh.")
        content.sound = .default
        content.userInfo = ["study": true]
        let trigger = UNCalendarNotificationTrigger(dateMatching: time.components, repeats: true)
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }
}

/// Applies Settings › Text size to everything under it: the device's size
/// moved by the app's steps. Applied once, where the theme is.
struct InkTextScale: ViewModifier {
    @Environment(\.dynamicTypeSize) private var system
    @Environment(\.inkTextScaled) private var scaled
    private let settings = AppSettings.shared

    func body(content: Content) -> some View {
        if scaled || settings.textScale == TextScale.default {
            content
        } else {
            content
                .dynamicTypeSize(TextScale.size(system, percent: settings.textScale))
                .environment(\.inkTextScaled, true)
        }
    }
}

private struct InkTextScaledKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The app's text size was applied above this view already.
    var inkTextScaled: Bool {
        get { self[InkTextScaledKey.self] }
        set { self[InkTextScaledKey.self] = newValue }
    }
}

/// The core's Rust crates for Settings › About › Licenses, from
/// Resources/CoreCrates.json, which tools/licenses writes from core/Cargo.lock.
enum CoreCrates {
    struct Crate: Decodable, Hashable, Identifiable {
        let name: String
        let version: String
        let license: String
        var id: String { name + "@" + version }
    }

    private struct File: Decodable {
        let crates: [Crate]
    }

    static func parse(_ data: Data) -> [Crate] {
        (try? JSONDecoder().decode(File.self, from: data))?.crates ?? []
    }

    static let all: [Crate] = {
        guard let url = Bundle.main.url(forResource: "CoreCrates", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return parse(data)
    }()
}
