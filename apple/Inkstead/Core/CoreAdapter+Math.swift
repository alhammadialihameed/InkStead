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
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        // The search queue reads at utility priority: Vision may then take longer and use less.
        let qos = Thread.current.qualityOfService
        request.preferBackgroundProcessing = qos == .utility || qos == .background
        let supported = Set(languages())
        let wanted = langs.filter { supported.contains($0) }
        if !wanted.isEmpty { request.recognitionLanguages = wanted }
        do {
            try VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        } catch {
            return RecognizerOutput(words: [], error: error.localizedDescription)
        }
        let w = Double(width), h = Double(height)
        var words: [RecognizerWord] = []
        for (line, observation) in (request.results ?? []).enumerated() {
            let candidates = observation.topCandidates(3)
            guard let best = candidates.first else { continue }
            let box = observation.boundingBox
            let rect = Rect(
                x: Float(box.minX * w), y: Float((1 - box.maxY) * h),
                width: Float(box.width * w), height: Float(box.height * h)
            )
            words.append(RecognizerWord(
                text: best.string, alt: candidates.dropFirst().map(\.string), conf: Double(best.confidence),
                rect: rect, line: UInt32(line)
            ))
        }
        return RecognizerOutput(words: words, error: nil)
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
