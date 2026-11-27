// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The watercolor pen in the pen box (PEN-34, flow 12 watercolor): Wetness as Dry, Medium and Wet (Ali, I2: "Wet"
/// everywhere), the same steps as the core's, and the pen keeping what was chosen.
final class WatercolorPenBoxTests: XCTestCase {
    func testTheStepsAreTheCoresDryMediumWet() {
        XCTAssertEqual(PenBoxView.wetnessSteps, StubLibraryBackend().watercolorWetnessSteps())
    }

    func testAWetnessReadsAsItsNearestStep() {
        XCTAssertEqual(PenBoxView.wetnessStep(0), 0)
        XCTAssertEqual(PenBoxView.wetnessStep(0.2), 0)
        XCTAssertEqual(PenBoxView.wetnessStep(0.5), 1)
        XCTAssertEqual(PenBoxView.wetnessStep(0.8), 2)
        XCTAssertEqual(PenBoxView.wetnessStep(1), 2)
    }

    @MainActor
    func testThePenKeepsItsWetnessAndTexture() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Paint")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        model.watercolorWetness = PenBoxView.wetnessSteps[2]
        model.watercolorTexture = false
        XCTAssertEqual(model.watercolorWetness, 1)
        XCTAssertFalse(model.watercolorTexture)
    }
}
