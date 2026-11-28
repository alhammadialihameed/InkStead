// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M5 math and graph API of the UniFFI module `InksteadCore` to
// the protocols in MathTypes.swift, and reads lasso selections with Vision
// for "Math" (AUD-18). Compiled only when the core is linked.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore
import Vision

// MARK: - Conversions

extension InkMathSettings {
    var core: MathSettings {
        MathSettings(decimals: decimals, degrees: degrees, separator: separator)
    }
}

private func mathCall<T>(_ body: () throws -> T) throws -> T {
    do {
        return try body()
    } catch MathError.Failed(let code, let detail) {
        throw InkMathFailure(code: code, detail: detail)
    }
}

private func cgPoints(_ flat: [Double]) -> [CGPoint] {
    stride(from: 0, to: flat.count - 1, by: 2).map { CGPoint(x: flat[$0], y: flat[$0 + 1]) }
}

extension InkGraphPlot {
    init(_ p: GraphPlot) {
        self.init(
            xmin: p.xmin, xmax: p.xmax, ymin: p.ymin, ymax: p.ymax, xTicks: p.xTicks, yTicks: p.yTicks,
            curves: p.curves.map {
                InkGraphCurve(
                    segments: $0.segments.map(cgPoints), points: cgPoints($0.points), color: $0.color, style: $0.style,
                    error: $0.error, label: $0.label
                )
            }
        )
    }
}

extension InkGraphFeature {
    init(_ f: GraphFeature) {
        let kind: InkGraphFeatureKind = switch f.kind {
        case .zero: .zero
        case .minimum: .minimum
        case .maximum: .maximum
        case .intersection: .intersection
        }
        self.init(kind: kind, x: f.x, y: f.y, series: Int(f.series), other: f.other.map(Int.init))
    }
}

// MARK: - Math

final class CoreMath: MathBackend {
    var hasMathModel: Bool { mathEngineAvailable() }

    func evaluate(_ formula: String, settings: InkMathSettings) throws -> InkMathAnswer {
        let a = try mathCall { try mathEvaluate(formula: formula, settings: settings.core) }
        return InkMathAnswer(value: a.value, text: a.text, latex: a.latex)
    }

    func solve(_ formula: String, settings: InkMathSettings, from: Double, to: Double) throws -> InkMathSolution {
        let s = try mathCall { try mathSolve(formula: formula, settings: settings.core, from: from, to: to) }
        return InkMathSolution(variable: s.variable, values: s.values, texts: s.texts, exact: s.exact)
    }

    func latex(_ formula: String, settings: InkMathSettings) throws -> String {
        try mathCall { try mathLatex(formula: formula, settings: settings.core) }
    }

    func displayText(_ formula: String, settings: InkMathSettings) throws -> String {
        try mathCall { try mathDisplayText(formula: formula, settings: settings.core) }
    }

    func abilities(_ formula: String, settings: InkMathSettings) throws -> InkMathAbilities {
        let a = try mathCall { try mathAbilities(formula: formula, settings: settings.core) }
        return InkMathAbilities(evaluate: a.evaluate, solve: a.solve, graph: a.graph, unknowns: a.unknowns)
    }

    func mathObjectJSON(latex: String, at point: CGPoint, fromStrokes: [String]) -> String {
        mathObjectJson(latex: latex, x: Double(point.x), y: Double(point.y), fromStrokes: fromStrokes)
    }

    func formatNumber(_ value: Double, settings: InkMathSettings) -> String {
        mathFormatNumber(value: value, settings: settings.core)
    }

    func plot(_ objectJSON: String, size: CGSize, settings: InkMathSettings) -> InkGraphPlot {
        let width = UInt32(max(1, min(4096, size.width.rounded())))
        let height = UInt32(max(1, min(4096, size.height.rounded())))
        return InkGraphPlot(graphPlot(objectJson: objectJSON, widthPx: width, heightPx: height, settings: settings.core))
    }

    func features(_ objectJSON: String, settings: InkMathSettings) -> [InkGraphFeature] {
        graphFeatures(objectJson: objectJSON, settings: settings.core).map(InkGraphFeature.init)
    }

    func trace(_ objectJSON: String, series: Int, at point: CGPoint, settings: InkMathSettings) -> CGPoint? {
        graphTrace(objectJson: objectJSON, series: UInt32(max(0, series)), x: Double(point.x), y: Double(point.y), settings: settings.core)
            .map { CGPoint(x: $0.x, y: $0.y) }
    }

    func graphObjectJSON(exprs: [String], at point: CGPoint, settings: InkMathSettings) -> String {
        graphObjectJson(exprs: exprs, x: Double(point.x), y: Double(point.y), settings: settings.core)
    }

    func parameters(_ exprs: [String], settings: InkMathSettings) -> [String] {
        graphParameters(exprs: exprs, settings: settings.core)
    }
}

// MARK: - Reading a selection

extension CorePageBackend: MathPageBackend {
    func recognizeMath(strokes ids: [String], settings: InkMathSettings) throws -> InkMathRecognition {
        let recognize = RecognizeSettings(
            langs: VisionTextReader.preferredLanguages, ignoreMarks: true, coreOnly: false, context: nil
        )
        let r = try page.recognizeMath(ids: ids, platform: VisionTextReader(), settings: recognize, mathSettings: settings.core)
        return InkMathRecognition(
            candidates: r.candidates.map { InkMathCandidate(latex: $0.latex, conf: $0.conf) },
            engine: r.engine, fromText: r.fromText
        )
    }
}

/// Apple Vision as the core's text recognizer (AUD-12 iPad notes). The core
/// draws the strokes into a gray picture; Vision reads its lines. Language
/// correction is off: it "corrects" formulas into words.
final class VisionTextReader: TextRecognizerAdapter, @unchecked Sendable {
    /// The reader's tags for the requested ones: the same tag, or else one of the same language. "Automatic" asks
    /// for the app language with the device region ("nl-US", "ar-NL"), which Vision does not list as such; matched
    /// exactly, Dutch and Arabic were dropped and the page was read as English only (flow 10, C5).
    static func matching(_ requested: [String], supported: [String]) -> [String] {
        func language(_ tag: String) -> String? { Locale.Language(identifier: tag).languageCode?.identifier }
        var out: [String] = []
        for tag in requested {
            let found = supported.first { $0 == tag } ?? supported.first { language($0) != nil && language($0) == language(tag) }
            if let found, !out.contains(found) { out.append(found) }
        }
        return out
    }

    /// The app's language first, then English, as BCP 47 tags.
    static var preferredLanguages: [String] {
        var langs = [AppSettings.shared.locale.identifier(.bcp47)]
        if !langs.contains(where: { $0.hasPrefix("en") }) { langs.append("en-US") }
        return langs
    }

    func info() -> RecognizerInfo {
        RecognizerInfo(id: "apple-vision", version: "3", input: .image)
    }

    func languages() -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return (try? request.supportedRecognitionLanguages()) ?? ["en-US"]
    }

    func recognizeImage(
        width: UInt32, height: UInt32, pixels: Data, langs: [String], context: String?, printed: Bool
    ) -> RecognizerOutput {
        guard let image = Self.grayImage(width: Int(width), height: Int(height), pixels: pixels) else {
            return RecognizerOutput(words: [], error: "could not read the picture")
        }
        let wanted = Self.matching(langs, supported: languages())
        let read: [ScanTextLine]
        do {
            read = try Self.readLines(image, langs: wanted, printed: printed)
        } catch {
            return RecognizerOutput(words: [], error: error.localizedDescription)
        }
        let w = Double(width), h = Double(height)
        var words: [RecognizerWord] = []
        for (line, found) in read.enumerated() {
            // `box` is in the picture's own space, top-left origin, 0…1.
            let box = found.box
            let rect = Rect(
                x: Float(box.minX * w), y: Float(box.minY * h),
                width: Float(box.width * w), height: Float(box.height * h)
            )
            words.append(RecognizerWord(
                text: found.text, alt: found.alternatives, conf: found.confidence, rect: rect, line: UInt32(line)
            ))
        }
        return RecognizerOutput(words: words, error: nil)
    }

    /// One line Vision read, its box in the picture's own space (top-left origin, 0…1).
    struct ScanTextLine {
        var text: String
        var alternatives: [String]
        var confidence: Double
        var box: CGRect
    }

    /// Vision reads upright lines only. A printed page that reads (almost) nothing upright is read turned a quarter
    /// either way too, and the read with the most confident text wins: a page photographed or scanned sideways is
    /// found in search (flow 10). Handwriting and math are read upright only: they come from strokes, which are drawn
    /// upright, and must not pay for two more reads.
    static func readLines(_ image: CGImage, langs: [String], printed: Bool) throws -> [ScanTextLine] {
        let upright = try read(image, orientation: .up, langs: langs)
        guard printed, letters(upright) < sidewaysBelow else { return upright }
        var best = upright
        for orientation in [CGImagePropertyOrientation.right, .left] {
            let turned = try read(image, orientation: orientation, langs: langs)
            if score(turned) > score(best) { best = turned }
        }
        return best
    }

    /// Fewer letters than this upright, and a printed page is read sideways too.
    static let sidewaysBelow = 12

    private static func letters(_ lines: [ScanTextLine]) -> Int {
        lines.reduce(0) { $0 + $1.text.filter(\.isLetter).count }
    }

    private static func score(_ lines: [ScanTextLine]) -> Double {
        lines.reduce(0) { $0 + Double($1.text.filter(\.isLetter).count) * $1.confidence }
    }

    private static func read(_ image: CGImage, orientation: CGImagePropertyOrientation, langs: [String]) throws -> [ScanTextLine] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        // The search queue reads at utility priority: Vision may then take longer and use less.
        let qos = Thread.current.qualityOfService
        request.preferBackgroundProcessing = qos == .utility || qos == .background
        if !langs.isEmpty { request.recognitionLanguages = langs }
        try VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            let candidates = observation.topCandidates(3)
            guard let best = candidates.first else { return nil }
            return ScanTextLine(
                text: best.string, alternatives: candidates.dropFirst().map(\.string), confidence: Double(best.confidence),
                box: pictureBox(observation.boundingBox, orientation: orientation)
            )
        }
    }

    /// A Vision box (bottom-left origin, 0…1, in the picture as turned by `orientation`) in the picture's own space
    /// (top-left origin, 0…1). `.right`: the picture is shown turned a quarter clockwise; `.left`: anticlockwise.
    static func pictureBox(_ box: CGRect, orientation: CGImagePropertyOrientation) -> CGRect {
        // In the turned picture, top-left origin.
        let turned = CGRect(x: box.minX, y: 1 - box.maxY, width: box.width, height: box.height)
        func back(_ p: CGPoint) -> CGPoint {
            switch orientation {
            // Shown turned clockwise: a picture point (u, v) shows at (1 - v, u).
            case .right: CGPoint(x: p.y, y: 1 - p.x)
            // Shown turned anticlockwise: (u, v) shows at (v, 1 - u).
            case .left: CGPoint(x: 1 - p.y, y: p.x)
            default: p
            }
        }
        let corners = [CGPoint(x: turned.minX, y: turned.minY), CGPoint(x: turned.maxX, y: turned.minY),
                       CGPoint(x: turned.minX, y: turned.maxY), CGPoint(x: turned.maxX, y: turned.maxY)].map(back)
        let xs = corners.map(\.x), ys = corners.map(\.y)
        return CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func recognizeInk(traces: [RecognizerTrace], langs: [String], context: String?) -> RecognizerOutput {
        RecognizerOutput(words: [], error: "Vision reads pictures, not strokes")
    }

    private static func grayImage(width: Int, height: Int, pixels: Data) -> CGImage? {
        guard width > 0, height > 0, pixels.count >= width * height,
              let provider = CGDataProvider(data: pixels as CFData) else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
        )
    }
}
#endif
