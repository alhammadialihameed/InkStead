// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// Formulas and graphs (M5, AUD-18, AUD-19): the graph fields the sheet
/// edits, plot geometry, object detection, the stub and, with the core
/// linked, the core's evaluator, solver and sampler.
final class MathTests: XCTestCase {
    private let settings = InkMathSettings(decimals: 4, degrees: false, separator: ".")

    func testGraphFieldsRoundTrip() throws {
        let json = """
        {"type":"graph","id":"g1","x":10,"y":20,"w":440,"h":360,
         "view":{"xmin":-5,"xmax":5,"ymin":"auto","ymax":"auto","grid":true},
         "series":[{"expr":"y = a*x^2","color":"#1F6FEB","style":"solid"}],
         "params":{"a":{"value":2,"min":-5,"max":5}}}
        """
        let fields = InkGraphFields(json: json)
        XCTAssertEqual(fields.xmin, -5)
        XCTAssertEqual(fields.xmax, 5)
        XCTAssertNil(fields.ymin, "auto is read as no fixed value")
        XCTAssertEqual(fields.series.map(\.expr), ["y = a*x^2"])
        XCTAssertEqual(fields.params["a"]?.value, 2)

        let patch = fields.patch
        let view = try XCTUnwrap(patch["view"] as? [String: Any])
        XCTAssertEqual(view["ymin"] as? String, "auto")
        XCTAssertNil(view["equal"], "equal scale is only written when on")

        let again = InkGraphFields(json: fields.json(base: ["type": "graph", "id": "g1"]))
        XCTAssertEqual(again, fields)
        XCTAssertEqual(InkGraphFields(json: "not json"), InkGraphFields())
    }

    func testPlotMapsBothWays() {
        let plot = InkGraphPlot(xmin: -10, xmax: 10, ymin: -5, ymax: 5, xTicks: [], yTicks: [], curves: [])
        let size = CGSize(width: 200, height: 100)
        XCTAssertEqual(plot.point(CGPoint(x: 0, y: 0), in: size), CGPoint(x: 100, y: 50))
        XCTAssertEqual(plot.point(CGPoint(x: -10, y: 5), in: size), CGPoint(x: 0, y: 0))
        let back = plot.value(at: CGPoint(x: 150, y: 25), in: size)
        XCTAssertEqual(back.x, 5, accuracy: 1e-9)
        XCTAssertEqual(back.y, 2.5, accuracy: 1e-9)
    }

    func testTickText() {
        XCTAssertEqual(GraphDrawing.tickText(2, separator: "."), "2")
        XCTAssertEqual(GraphDrawing.tickText(0.5, separator: ","), "0,5")
        XCTAssertEqual(GraphDrawing.tickText(-1.25, separator: "."), "\u{2212}1.25")
    }

    func testObjectsAreRecognizedByType() {
        func object(_ json: String) -> InkObject {
            InkObject(
                id: "o", kind: .unknown, layer: "", z: "a0", x: 0, y: 0, w: 160, h: 40, rot: 0, locked: false,
                group: nil, link: nil, json: json, path: []
            )
        }
        XCTAssertTrue(object(#"{"type":"math","latex":"x^2"}"#).isFormula)
        XCTAssertTrue(object(#"{"type":"graph"}"#).isGraph)
        XCTAssertNil(object(#"{"type":"hologram"}"#).mathType)
    }

    func testFailureMessages() {
        XCTAssertEqual(InkMathFailure(code: "undefined", detail: "").message, MathL10n.tr("Undefined"))
        XCTAssertEqual(InkMathFailure(code: "syntax", detail: "").message, MathL10n.tr("Check the formula"))
    }

    func testStubMath() throws {
        let stub = StubMath()
        XCTAssertFalse(stub.hasMathModel)
        XCTAssertEqual(try stub.evaluate("1.5 + 2", settings: settings).text, "3.5")
        var comma = settings
        comma.separator = ","
        XCTAssertEqual(try stub.evaluate("1,5+1", settings: comma).text, "2,5")
        XCTAssertThrowsError(try stub.evaluate("x + 1", settings: settings)) { error in
            XCTAssertEqual((error as? InkMathFailure)?.code, "unknowns")
        }
        let graph = stub.graphObjectJSON(exprs: ["y = x", ""], at: CGPoint(x: 5, y: 6), settings: settings)
        XCTAssertEqual(InkGraphFields(json: graph).series.map(\.expr), ["y = x"])
        let formula = try XCTUnwrap(InkObjectJSON.parse(stub.mathObjectJSON(latex: "x^2", at: .zero, fromStrokes: ["s1"])))
        XCTAssertEqual(formula["latex"] as? String, "x^2")
        XCTAssertEqual(formula["fromStrokes"] as? [String], ["s1"])
    }

    #if canImport(InksteadCore)
    func testCoreEvaluatesSolvesAndPlots() throws {
        let math = CoreMath()
        XCTAssertEqual(try math.evaluate(#"\frac{3}{4}+2^5"#, settings: settings).value, 32.75, accuracy: 1e-9)
        XCTAssertThrowsError(try math.evaluate("1/0", settings: settings)) { error in
            XCTAssertEqual((error as? InkMathFailure)?.code, "undefined")
        }
        let solution = try math.solve("x^2 = 4", settings: settings, from: -100, to: 100)
        XCTAssertEqual(solution.variable, "x")
        XCTAssertEqual(solution.values, [-2, 2])
        XCTAssertTrue(solution.exact)

        let json = math.graphObjectJSON(exprs: ["y = a*x^2"], at: .zero, settings: settings)
        XCTAssertEqual(math.parameters(["y = a*x^2"], settings: settings), ["a"])
        let plot = math.plot(json, size: CGSize(width: 400, height: 300), settings: settings)
        XCTAssertEqual(plot.curves.count, 1)
        XCTAssertFalse(plot.curves[0].segments.isEmpty)
        XCTAssertNil(plot.curves[0].error)
    }
    #endif
}

/// JSON text to a dictionary, for tests.
enum InkObjectJSON {
    static func parse(_ json: String) -> [String: Any]? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
