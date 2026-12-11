// SPDX-License-Identifier: GPL-3.0-or-later

// The custom toolbar and eye comfort rules of M9. With the core linked these
// call its `display` module, so the three apps read and write the same JSON;
// without it a small stand-in keeps the app usable.

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

/// Where the toolbar sits.
enum ToolbarPlacement: String, CaseIterable, Identifiable {
    case top, left, right, floating

    var id: String { rawValue }

    var title: String {
        switch self {
        case .top: DL.tr("Top")
        case .left: DL.tr("Left")
        case .right: DL.tr("Right")
        case .floating: DL.tr("Floating")
        }
    }

    var isVertical: Bool { self == .left || self == .right }
}

/// The tools on this device's toolbar, in order, and where it sits.
struct ToolbarSetup: Equatable {
    var tools: [String]
    var placement: ToolbarPlacement
}

/// What a toolbar can hold: the tools this app has, the ones it starts with,
/// and the ones that stay (the slot that opens every other tool).
struct ToolbarChoices: Equatable {
    var available: [String]
    var defaults: [String]
    var required: [String]
}

/// Eye comfort (synced): a warm tint with less blue light.
struct EyeComfortValue: Equatable {
    var on = false
    /// 0 to 1.
    var strength = 0.5
    var scheduled = false
    /// Minutes after midnight.
    var fromMinute = 21 * 60
    var toMinute = 7 * 60
}

struct ComfortTint: Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double
}

enum DisplayRules {
    static func parseToolbar(_ json: String?, choices: ToolbarChoices) -> ToolbarSetup {
        #if canImport(InksteadCore)
        return ToolbarSetup(toolbarLayoutParse(json: json, offer: choices.core))
        #else
        guard let data = json?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return defaultToolbar(choices)
        }
        return cleanToolbar(ToolbarSetup(
            tools: object["tools"] as? [String] ?? choices.defaults,
            placement: ToolbarPlacement(rawValue: object["position"] as? String ?? "") ?? .floating
        ), choices: choices)
        #endif
    }

    static func defaultToolbar(_ choices: ToolbarChoices) -> ToolbarSetup {
        #if canImport(InksteadCore)
        return ToolbarSetup(toolbarLayoutDefault(offer: choices.core))
        #else
        return cleanToolbar(ToolbarSetup(tools: choices.defaults, placement: .floating), choices: choices)
        #endif
    }

    /// Without unknown or repeated tools, and with the required ones.
    static func cleanToolbar(_ setup: ToolbarSetup, choices: ToolbarChoices) -> ToolbarSetup {
        #if canImport(InksteadCore)
        return ToolbarSetup(toolbarLayoutClean(layout: setup.core, offer: choices.core))
        #else
        var tools: [String] = []
        for tool in setup.tools where choices.available.contains(tool) && !tools.contains(tool) { tools.append(tool) }
        if tools.allSatisfy(choices.required.contains) { tools = choices.defaults }
        for tool in choices.required where !tools.contains(tool) { tools.append(tool) }
        return ToolbarSetup(tools: tools, placement: setup.placement)
        #endif
    }

    static func toolbarJSON(_ setup: ToolbarSetup) -> String {
        #if canImport(InksteadCore)
        return toolbarLayoutJson(layout: setup.core)
        #else
        let object: [String: Any] = ["v": 1, "tools": setup.tools, "position": setup.placement.rawValue]
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
        #endif
    }

    static let eyeComfortKey = "eyeComfort"

    static func parseEyeComfort(_ json: String?) -> EyeComfortValue {
        #if canImport(InksteadCore)
        return EyeComfortValue(eyeComfortParse(json: json))
        #else
        guard let data = json?.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return EyeComfortValue() }
        var value = EyeComfortValue()
        value.on = object["on"] as? Bool ?? false
        value.strength = min(max(object["strength"] as? Double ?? 0.5, 0), 1)
        value.scheduled = object["scheduled"] as? Bool ?? false
        if let from = object["from"] as? Int, (0..<1440).contains(from) { value.fromMinute = from }
        if let to = object["to"] as? Int, (0..<1440).contains(to) { value.toMinute = to }
        return value
        #endif
    }

    static func eyeComfortJSON(_ value: EyeComfortValue) -> String {
        #if canImport(InksteadCore)
        return eyeComfortJson(comfort: value.core)
        #else
        let object: [String: Any] = [
            "on": value.on, "strength": (value.strength * 100).rounded() / 100, "scheduled": value.scheduled,
            "from": value.fromMinute, "to": value.toMinute,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
        #endif
    }

    /// The overlay at `minute` after midnight; clear when off.
    static func tint(_ value: EyeComfortValue, minute: Int) -> ComfortTint {
        #if canImport(InksteadCore)
        let t = eyeComfortTint(comfort: value.core, minute: UInt32(max(0, minute) % 1440))
        return ComfortTint(red: t.red, green: t.green, blue: t.blue, alpha: t.alpha)
        #else
        let from = value.fromMinute, to = value.toMinute, m = minute % 1440
        let inWindow = from == to || (from < to ? (from..<to).contains(m) : (m >= from || m < to))
        let level = value.on && (!value.scheduled || inWindow) ? value.strength : 0
        return ComfortTint(red: 1, green: 0.58, blue: 0.16, alpha: level * 0.4)
        #endif
    }

    /// Minutes until the schedule starts or ends, or nil.
    static func minutesToChange(_ value: EyeComfortValue, minute: Int) -> Int? {
        #if canImport(InksteadCore)
        return eyeComfortMinutesToChange(comfort: value.core, minute: UInt32(max(0, minute) % 1440)).map(Int.init)
        #else
        guard value.on, value.scheduled, value.fromMinute != value.toMinute else { return nil }
        let m = minute % 1440
        let until = { (edge: Int) in (edge + 1440 - m - 1) % 1440 + 1 }
        return min(until(value.fromMinute), until(value.toMinute))
        #endif
    }
}

#if canImport(InksteadCore)
private extension ToolbarChoices {
    var core: ToolbarOffer { ToolbarOffer(available: available, defaults: defaults, required: required) }
}

private extension ToolbarSetup {
    // The bottom dock is this app's bottom-centre tray (`.floating`). A
    // freely placed tray shows there too until the pen tray drag lands.
    init(_ layout: ToolbarLayout) {
        let placement: ToolbarPlacement
        switch layout.position {
        case .top: placement = .top
        case .left: placement = .left
        case .right: placement = .right
        case .bottom, .floating: placement = .floating
        }
        self.init(tools: layout.tools, placement: placement)
    }

    var core: ToolbarLayout {
        let position: ToolbarPosition
        switch placement {
        case .top: position = .top
        case .left: position = .left
        case .right: position = .right
        case .floating: position = .bottom
        }
        return ToolbarLayout(tools: tools, position: position)
    }
}

private extension EyeComfortValue {
    init(_ c: EyeComfort) {
        self.init(on: c.on, strength: c.strength, scheduled: c.scheduled, fromMinute: Int(c.fromMinute), toMinute: Int(c.toMinute))
    }

    var core: EyeComfort {
        EyeComfort(on: on, strength: strength, scheduled: scheduled, fromMinute: UInt32(fromMinute), toMinute: UInt32(toMinute))
    }
}
#endif
