// SPDX-License-Identifier: GPL-3.0-or-later

// Small rules behind the flow 8 settings that need no core: an accessibility
// choice that follows the system or overrides it, the estimated sunrise and
// sunset for eye comfort, and moving a tool one place in the toolbar.

import Foundation

/// Follow the system, or always on or off (flow 8, spec 09 UI-22).
enum A11yChoice: String, CaseIterable, Identifiable {
    case system, on, off

    var id: String { rawValue }

    /// On or off now, given the system's own setting.
    func resolve(system: Bool) -> Bool {
        switch self {
        case .system: system
        case .on: true
        case .off: false
        }
    }
}

/// Sunrise and sunset estimated from the time zone alone (flow 8, Eye comfort
/// › Schedule › Sunset to sunrise). Inkstead doesn't ask for the location: the
/// longitude is the middle of the time zone and the latitude a fixed 45°
/// (north, or south for southern time zones), so the times can be off by
/// up to about an hour.
enum SunTimes {
    /// The latitude used everywhere, in degrees.
    static let latitude = 45.0

    /// Time zones south of the equator, by the start of their identifier.
    static let southern = [
        "Australia/", "Antarctica/", "Pacific/Auckland", "Pacific/Chatham", "Pacific/Fiji", "Pacific/Tongatapu",
        "America/Argentina", "America/Santiago", "America/Sao_Paulo", "America/Montevideo", "America/Asuncion",
        "America/La_Paz", "America/Lima", "Africa/Johannesburg", "Africa/Maputo", "Africa/Harare", "Africa/Windhoek",
        "Indian/Mauritius", "Indian/Reunion", "Atlantic/Stanley",
    ]

    /// Minutes after local midnight of sunrise and sunset on `date`.
    static func times(on date: Date, timeZone: TimeZone) -> (sunrise: Int, sunset: Int) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let day = Double(calendar.ordinality(of: .day, in: .year, for: date) ?? 1)
        let south = southern.contains { timeZone.identifier.hasPrefix($0) }
        let phi = (south ? -latitude : latitude) * .pi / 180
        // The sun's declination and the equation of time, in the usual short forms.
        let delta = -23.44 * .pi / 180 * cos(2 * .pi / 365 * (day + 10))
        let b = 2 * .pi / 365 * (day - 81)
        let equation = 9.87 * sin(2 * b) - 7.53 * cos(b) - 1.5 * sin(b)
        let cosOmega = max(-1, min(1, (sin(-0.833 * .pi / 180) - sin(phi) * sin(delta)) / (cos(phi) * cos(delta))))
        let halfDay = acos(cosOmega) * 180 / .pi * 4
        // The middle of the time zone: its standard offset in degrees.
        let offset = Double(timeZone.secondsFromGMT(for: date)) / 60
        let standard = offset - timeZone.daylightSavingTimeOffset(for: date) / 60
        let longitude = standard / 4
        let noon = 720 - 4 * longitude - equation + offset
        let wrap = { (m: Double) in (Int(m.rounded()) % 1440 + 1440) % 1440 }
        return (wrap(noon - halfDay), wrap(noon + halfDay))
    }

    /// The eye comfort value with today's sunset and sunrise as its window,
    /// when the schedule follows the sun; otherwise as it is.
    static func schedule(_ value: EyeComfortValue, sunset: Bool, date: Date, timeZone: TimeZone) -> EyeComfortValue {
        guard sunset, value.scheduled else { return value }
        let sun = times(on: date, timeZone: timeZone)
        var shifted = value
        shifted.fromMinute = sun.sunset
        shifted.toMinute = sun.sunrise
        return shifted
    }
}

/// Moving a tool one place up or down the toolbar, for VoiceOver's Move up
/// and Move down (flow 8, set-toolbar). The tools that must stay keep the end.
enum ToolbarOrder {
    static func move(_ tools: [String], _ id: String, by step: Int, keepLast required: [String] = []) -> [String] {
        guard let from = tools.firstIndex(of: id), !required.contains(id) else { return tools }
        let to = from + step
        guard tools.indices.contains(to), !required.contains(tools[to]) else { return tools }
        var moved = tools
        moved.swapAt(from, to)
        return moved
    }
}
