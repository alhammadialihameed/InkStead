// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class PencilGrainTests: XCTestCase {
    /// core/crates/inkstead-core/src/ink/grain.rs: shaders_can_check_themselves_against_these_values
    func testMatchesTheCoresReferenceValues() {
        XCTAssertEqual(PencilGrain.seed(""), 0x811c_9dc5)
        let seed = PencilGrain.seed("s-test")
        XCTAssertEqual(seed, 0xf529_8b5d)
        let cells = [(0.0, 0.0), (0.5, 0.0), (0.0, 0.5), (123.4, 567.8)].map {
            Int((PencilGrain.at(seed, x: $0.0, y: $0.1) * 16_777_215).rounded())
        }
        XCTAssertEqual(cells, [4_058_969, 7_832_548, 12_091_307, 5_114_111])
    }

    func testTheGrainSitsOnThePaper() {
        let seed = PencilGrain.seed("s-test")
        XCTAssertEqual(PencilGrain.at(seed, x: 10, y: 20), PencilGrain.at(seed, x: 10.49, y: 20.49))
        XCTAssertNotEqual(PencilGrain.at(seed, x: -0.25, y: -0.25), PencilGrain.at(seed, x: 0.25, y: 0.25))
    }
}
