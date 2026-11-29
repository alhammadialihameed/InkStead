// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side types for the M5 math and graph API of the core (AUD-18,
// AUD-19): evaluating and solving formulas, LaTeX, reading a lasso selection
// as a formula, and sampling graphs. Like AudioTypes.swift they mirror the
// UniFFI records under their own names, so the app builds the same way with
// the real core and with the stub. CoreAdapter+Math.swift converts;
// StubMath.swift fakes.
//
// The parser, solver and sampler live in the core; the app only draws.

/// The math settings of AUD-18: decimal places, angles and the decimal
/// separator. The separator follows the app's language unless set.
struct InkMathSettings: Equatable, Hashable {
    var decimals: UInt32 = 4
    var degrees = false
    /// `.`, `,` or `٫`.
    var separator = "."

    private static let decimalsKey = "math.decimals"
    private static let degreesKey = "math.degrees"

    /// The settings on this device, with the separator of the app's locale.
    static var current: InkMathSettings {
        let defaults = UserDefaults.standard
        var settings = InkMathSettings()
        if let decimals = defaults.object(forKey: decimalsKey) as? Int {
            settings.decimals = UInt32(min(max(decimals, 0), 12))
        }
        settings.degrees = defaults.bool(forKey: degreesKey)
        settings.separator = AppSettings.shared.locale.decimalSeparator ?? "."
        return settings
    }

    static func setDecimals(_ value: Int) {
        UserDefaults.standard.set(min(max(value, 0), 12), forKey: decimalsKey)
    }

    static func setDegrees(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: degreesKey)
    }

    private static let answerPenColorKey = "math.answerPenColor"

    /// Math settings › Answer color (flow 12, A1): live math answers in the pen's color instead of ink blue. On this
    /// device, as the other math settings; the core does not need it.
    static var answerPenColor: Bool {
        UserDefaults.standard.bool(forKey: answerPenColorKey)
    }

    static func setAnswerPenColor(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: answerPenColorKey)
    }
}

/// Why the core could not evaluate, solve or read a formula. `code` is the
/// core's stable code (`syntax`, `undefined`, `no-solution`, ...).
struct InkMathFailure: Error, Equatable {
    var code: String
    var detail: String
}

struct InkMathAnswer: Equatable {
    var value: Double
    /// Formatted with the settings' decimals and separator.
    var text: String
    var latex: String
}

struct InkMathSolution: Equatable {
    var variable: String
    var values: [Double]
    var texts: [String]
    /// Linear and quadratic equations are solved exactly.
    var exact: Bool
}

/// What a formula offers; the sheet shows the matching buttons.
struct InkMathAbilities: Equatable {
    var evaluate = false
    var solve = false
    var graph = false
    var unknowns: [String] = []
}

struct InkMathCandidate: Equatable, Hashable {
    var latex: String
    var conf: Double
}

/// A lasso selection read as a formula: the best guess first, then
/// alternatives.
struct InkMathRecognition: Equatable {
    var candidates: [InkMathCandidate]
    var engine: String
    /// True when the text recognizer read the strokes, because no math
    /// engine is installed.
    var fromText: Bool
}

struct InkGraphCurve: Equatable {
    /// Each segment is a polyline in graph coordinates; lines break at jumps.
    var segments: [[CGPoint]]
    /// Single points (tables of points).
    var points: [CGPoint]
    var color: String
    /// `solid`, `dashed` or `dotted`.
    var style: String
    /// Set when the series could not be read; the input line shows it.
    var error: String?
    var label: String
}

struct InkGraphPlot: Equatable {
    var xmin: Double
    var xmax: Double
    var ymin: Double
    var ymax: Double
    var xTicks: [Double]
    var yTicks: [Double]
    var curves: [InkGraphCurve]

    static let empty = InkGraphPlot(xmin: -10, xmax: 10, ymin: -10, ymax: 10, xTicks: [], yTicks: [], curves: [])

    /// The view point of a graph point in a box of `size`.
    func point(_ p: CGPoint, in size: CGSize) -> CGPoint {
        let w = max(xmax - xmin, 1e-12)
        let h = max(ymax - ymin, 1e-12)
        return CGPoint(x: (Double(p.x) - xmin) / w * Double(size.width), y: (ymax - Double(p.y)) / h * Double(size.height))
    }

    /// The graph point under a view point in a box of `size`.
    func value(at p: CGPoint, in size: CGSize) -> CGPoint {
        let fx = size.width > 0 ? Double(p.x / size.width) : 0
        let fy = size.height > 0 ? Double(p.y / size.height) : 0
        return CGPoint(x: xmin + fx * (xmax - xmin), y: ymax - fy * (ymax - ymin))
    }
}

enum InkGraphFeatureKind: String, Equatable {
    case zero, minimum, maximum, intersection
}

struct InkGraphFeature: Equatable, Hashable {
    var kind: InkGraphFeatureKind
    var x: Double
    var y: Double
    var series: Int
    /// The other series of an intersection.
    var other: Int?
}

/// The window, series and sliders of a graph object, read from its JSON
/// for the graph sheet. The core reads the same fields.
struct InkGraphFields: Equatable {
    struct Series: Equatable, Identifiable {
        let id = UUID()
        var expr: String
        var color: String
        var style: String

        static func == (a: Series, b: Series) -> Bool {
            a.expr == b.expr && a.color == b.color && a.style == b.style
        }
    }

    struct Param: Equatable {
        var value: Double
        var min: Double
        var max: Double
    }

    var xmin: Double = -10
    var xmax: Double = 10
    /// `nil` is automatic.
    var ymin: Double?
    var ymax: Double?
    var grid = true
    var equal = false
    var series: [Series] = []
    var params: [String: Param] = [:]

    init() {}

    init(json: String) {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            self.init()
            return
        }
        self.init(object)
    }

    init(_ object: [String: Any]) {
        func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
        if let view = object["view"] as? [String: Any] {
            xmin = number(view["xmin"]) ?? -10
            xmax = number(view["xmax"]) ?? 10
            ymin = number(view["ymin"])
            ymax = number(view["ymax"])
            grid = (view["grid"] as? NSNumber)?.boolValue ?? true
            equal = (view["equal"] as? NSNumber)?.boolValue ?? false
        }
        for item in object["series"] as? [[String: Any]] ?? [] {
            series.append(Series(
                expr: item["expr"] as? String ?? "", color: item["color"] as? String ?? "#1F6FEB",
                style: item["style"] as? String ?? "solid"
            ))
        }
        for (name, value) in object["params"] as? [String: Any] ?? [:] {
            guard let value = value as? [String: Any] else { continue }
            params[name] = Param(value: number(value["value"]) ?? 1, min: number(value["min"]) ?? -5, max: number(value["max"]) ?? 5)
        }
    }

    /// The fields as an `update_object` patch (series, sliders, window).
    var patch: [String: Any] {
        func auto(_ value: Double?) -> Any {
            if let value { return value }
            return "auto"
        }
        var view: [String: Any] = ["xmin": xmin, "xmax": xmax, "ymin": auto(ymin), "ymax": auto(ymax), "grid": grid]
        if equal { view["equal"] = true }
        return [
            "view": view,
            "series": series.map { ["expr": $0.expr, "color": $0.color, "style": $0.style] },
            "params": params.mapValues { ["value": $0.value, "min": $0.min, "max": $0.max] },
        ]
    }

    /// The graph object's JSON with these fields, for sampling while the
    /// sheet is open (nothing is saved until the user inserts or saves).
    func json(base: [String: Any] = ["type": "graph"]) -> String {
        var object = base
        for (key, value) in patch { object[key] = value }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

// MARK: - Backends

/// The math and graph calls of the core. They take no library, so one
/// shared engine serves the whole app (`MathEngine.shared`).
protocol MathBackend: AnyObject {
    var hasMathModel: Bool { get }
    func evaluate(_ formula: String, settings: InkMathSettings) throws -> InkMathAnswer
    func solve(_ formula: String, settings: InkMathSettings, from: Double, to: Double) throws -> InkMathSolution
    func latex(_ formula: String, settings: InkMathSettings) throws -> String
    func displayText(_ formula: String, settings: InkMathSettings) throws -> String
    func abilities(_ formula: String, settings: InkMathSettings) throws -> InkMathAbilities
    func mathObjectJSON(latex: String, at point: CGPoint, fromStrokes: [String]) -> String
    /// A number with the settings' decimals and separator.
    func formatNumber(_ value: Double, settings: InkMathSettings) -> String

    func plot(_ objectJSON: String, size: CGSize, settings: InkMathSettings) -> InkGraphPlot
    func features(_ objectJSON: String, settings: InkMathSettings) -> [InkGraphFeature]
    func trace(_ objectJSON: String, series: Int, at point: CGPoint, settings: InkMathSettings) -> CGPoint?
    func graphObjectJSON(exprs: [String], at point: CGPoint, settings: InkMathSettings) -> String
    func parameters(_ exprs: [String], settings: InkMathSettings) -> [String]
}

/// "Math" on a lasso selection: a page that reads its strokes as a formula.
/// CorePageBackend conforms with the Vision text recognizer.
protocol MathPageBackend: AnyObject {
    /// Call off the main thread.
    func recognizeMath(strokes ids: [String], settings: InkMathSettings) throws -> InkMathRecognition
}

enum MathEngine {
    /// The core's math when it is linked, the stub otherwise.
    static let shared: MathBackend = {
        #if canImport(InksteadCore)
        CoreMath()
        #else
        StubMath()
        #endif
    }()
}

extension InkMathFailure {
    /// The message for the sheet, in the app's language.
    var message: String {
        switch code {
        case "undefined": MathL10n.tr("Undefined")
        case "no-solution": MathL10n.tr("No solution in this range")
        case "always-true": MathL10n.tr("True for every value")
        case "unknowns": MathL10n.tr("This has unknowns. Use Solve or Graph.")
        case "too-many-unknowns": MathL10n.tr("Solve works with one unknown")
        case "no-unknown": MathL10n.tr("There is nothing to solve for")
        case "unsupported": MathL10n.tr("Inkstead can show this but not compute it")
        // The parser's detail names the place in the formula; it is English.
        default: detail.isEmpty ? MathL10n.tr("Check the formula") : MathL10n.format("Check the formula: %@", detail)
        }
    }
}
