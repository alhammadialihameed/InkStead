// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The ruler for VoiceOver (PEN-21, HIG Accessibility): an element of the page with its name and
/// angle, adjustable in steps of 15°.
final class RulerAccessibilityTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-ruler-ax-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let notebookID = try library.createNotebook(title: "Ruler").id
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
        try XCTSkipUnless(model.hasCanvas, "the ruler needs the canvas")
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    private func rulerElement() -> UIAccessibilityElement? {
        (canvas.pageView.accessibilityElements ?? [])
            .compactMap { $0 as? UIAccessibilityElement }
            .first { $0.accessibilityIdentifier == "editor.ruler" }
    }

    func testTheRulerIsAnElementWithItsNameAndAngle() throws {
        XCTAssertNil(rulerElement(), "a ruler element with no ruler")
        model.toggleRuler(kind: "ruler")
        let element = try XCTUnwrap(rulerElement(), "no ruler element")
        XCTAssertEqual(element.accessibilityLabel, CanvasL10n.tr("Ruler"))
        XCTAssertEqual(element.accessibilityValue, "0°")
        // Where it lies on the page (the screen frame needs a live window, which a unit test lacks).
        XCTAssertFalse(element.accessibilityFrameInContainerSpace.isEmpty, "the ruler element has no frame")
        XCTAssertTrue(element.accessibilityFrameInContainerSpace.intersects(canvas.pageView.bounds), "the ruler element is off the page")
        XCTAssertTrue(element.accessibilityTraits.contains(.adjustable), "the angle can't be adjusted")
    }

    func testIncrementAndDecrementTurnTheRulerBy15Degrees() throws {
        model.toggleRuler(kind: "ruler")
        let element = try XCTUnwrap(rulerElement())
        element.accessibilityIncrement()
        XCTAssertEqual(Double(try XCTUnwrap(model.ruler).angleDeg), 15, accuracy: 0.01)
        XCTAssertEqual(try XCTUnwrap(rulerElement()).accessibilityValue, "15°")
        try XCTUnwrap(rulerElement()).accessibilityDecrement()
        try XCTUnwrap(rulerElement()).accessibilityDecrement()
        XCTAssertEqual(Double(try XCTUnwrap(model.ruler).angleDeg), 345, accuracy: 0.01)
    }
}
