// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Formulas on the iPad and iPhone (docs/spec/tools/formula.md): the sheet's handwriting preview
/// draws the strokes in the theme's ink on the sheet's color, sharp at the screen's scale (T3);
/// a formula object goes back to its handwriting (T6).
final class FormulaToolTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-formula-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let notebookID = try library.createNotebook(title: "Formula").id
        model = try NotebookEditorModel(library: library, notebookID: notebookID)
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: appearance)
        canvas.layoutIfNeeded()
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: T3 a clean preview

    /// A band 100 by 10 pt and a square 10 by 10 pt, as stroke outlines.
    private func knownStrokes() -> [InkStroke] {
        func band(_ id: String, _ rect: CGRect) -> InkStroke {
            let outline = [rect.minX, rect.minY, rect.maxX, rect.minY, rect.maxX, rect.maxY, rect.minX, rect.maxY].map { Float($0) }
            return InkStroke(id: id, style: InkStyle(tool: .ballpoint, color: "#000000FF", width: 2), bbox: rect, outline: outline, opacity: 1)
        }
        return [band("s1", CGRect(x: 200, y: 300, width: 100, height: 10)), band("s2", CGRect(x: 240, y: 320, width: 10, height: 10))]
    }

    /// The RGBA of the pixel at a point of the image (points, not pixels).
    private func pixel(_ image: UIImage, at point: CGPoint) throws -> [UInt8] {
        let cg = try XCTUnwrap(image.cgImage)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let data = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
        let x = Int(point.x * image.scale)
        let y = Int(point.y * image.scale)
        let i = (y * cg.width + x) * 4
        return [data[i], data[i + 1], data[i + 2], data[i + 3]]
    }

    private func rgba(_ color: UIColor) -> [UInt8] {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return [r, g, b, a].map { UInt8(($0 * 255).rounded()) }
    }

    private func assertClose(_ a: [UInt8], _ b: [UInt8], _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(zip(a, b).allSatisfy { abs(Int($0) - Int($1)) <= 3 }, "\(message): \(a) is not \(b)", file: file, line: line)
    }

    func testTheHandwritingPreviewDrawsTheStrokesInTheThemesInk() throws {
        let strokes = knownStrokes()
        let bounds = strokes.reduce(CGRect.null) { $0.union($1.bbox) }
        let size = MathHandwriting.size(of: bounds, maxWidth: 320)
        // The ink is scaled evenly inside a fixed 4 pt margin, so its own proportions stay.
        XCTAssertEqual((size.width - 8) / (size.height - 8), bounds.width / bounds.height, accuracy: 0.1, "the proportions changed")
        XCTAssertLessThanOrEqual(size.height, MathHandwriting.maxHeight)
        // Light and dark: the sheet's color around the ink, never a white blob on a dark sheet.
        let themes: [(ink: UIColor, sheet: UIColor)] = [
            (UIColor(Tokens.light.onSurface), UIColor(Tokens.light.surfaceRaised)),
            (UIColor(Tokens.dark.onSurface), UIColor(Tokens.dark.surfaceRaised)),
        ]
        for (ink, sheet) in themes {
            for scale: CGFloat in [2, 3] {
                let image = try XCTUnwrap(MathHandwriting.image(strokes: strokes, size: size, scale: scale, ink: ink, background: sheet))
                XCTAssertEqual(image.scale, scale, "not drawn at the screen's scale")
                // The middle of the band, a third of the way along it, as the strokes are fitted.
                let fit = min((size.width - 8) / bounds.width, (size.height - 8) / bounds.height)
                let origin = CGPoint(x: (size.width - bounds.width * fit) / 2, y: (size.height - bounds.height * fit) / 2)
                let onBand = CGPoint(x: origin.x + 33 * fit, y: origin.y + 5 * fit)
                assertClose(try pixel(image, at: onBand), rgba(ink), "the stroke is not in the theme's ink")
                assertClose(try pixel(image, at: CGPoint(x: 1, y: 1)), rgba(sheet), "the background is not the sheet's color")
                assertClose(try pixel(image, at: CGPoint(x: size.width - 2, y: size.height - 2)), rgba(sheet), "a blob in the corner")
            }
        }
        // Without a background it is clear, so the sheet shows through.
        let clear = try XCTUnwrap(MathHandwriting.image(strokes: strokes, size: size, scale: 2, ink: .black, background: nil))
        XCTAssertEqual(try pixel(clear, at: CGPoint(x: 1, y: 1))[3], 0)
        XCTAssertNil(MathHandwriting.image(strokes: [], size: size, scale: 2, ink: .black, background: nil))
    }

    // MARK: T6 back to handwriting

    /// Two strokes, read as a formula and inserted under them.
    private func formulaFromStrokes() throws -> (formula: String, strokes: [String]) {
        try XCTSkipUnless(model.hasCanvas, "formulas need the canvas")
        let style = InkPenStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 0.5)
        var ids: [String] = []
        for y: Float in [400, 420] {
            let points = (0...20).map { i in
                InkSample(x: 100 + Float(i) * 5, y: y, pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i * 8))
            }
            ids += model.commitStroke(style: style, points: points)?.added.map(\.id) ?? []
        }
        model.reloadCurrentPageContent()
        XCTAssertEqual(ids.count, 2)
        model.insertFormula("x+1", source: .strokes(ids))
        let formula = try XCTUnwrap(model.selectedMathObject, "the new formula is not selected")
        XCTAssertTrue(formula.isFormula)
        return (formula.id, ids)
    }

    func testTheSheetShowsTheHandwritingItReads() throws {
        let (formula, strokes) = try formulaFromStrokes()
        XCTAssertEqual(model.mathStrokes(for: .strokes(strokes)).map(\.id), strokes)
        XCTAssertEqual(Set(model.mathStrokes(for: .object(formula)).map(\.id)), Set(strokes))
        XCTAssertTrue(model.mathStrokes(for: .typed).isEmpty)
    }

    func testAFormulaGoesBackToItsHandwriting() throws {
        let (formula, strokes) = try formulaFromStrokes()
        XCTAssertEqual(Set(model.formulaStrokeIDs(formula)), Set(strokes))
        model.formulaBackToInk(formula)
        XCTAssertNil(canvas.pageView.object(formula), "the formula is still on the page")
        for id in strokes { XCTAssertNotNil(canvas.pageView.stroke(id), "the stroke \(id) went") }
        XCTAssertEqual(Set(model.canvasSelection.strokes), Set(strokes), "the handwriting is not selected")
    }

    func testATypedFormulaHasNoHandwritingToGoBackTo() throws {
        try XCTSkipUnless(model.hasCanvas, "formulas need the canvas")
        model.insertFormula("x+1", source: .typed)
        let formula = try XCTUnwrap(model.selectedMathObject)
        XCTAssertTrue(model.formulaStrokeIDs(formula.id).isEmpty)
        model.formulaBackToInk(formula.id)
        XCTAssertNotNil(canvas.pageView.object(formula.id), "a typed formula went away")
    }
}
