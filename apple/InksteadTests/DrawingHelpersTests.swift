// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

final class SVGPathTests: XCTestCase {
    func testAbsoluteAndRelativeLines() {
        let path = SVGPath.parse("M1 2L5 2l0 4h-4V2z")
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.minX, 1, accuracy: 0.001)
        XCTAssertEqual(box.maxX, 5, accuracy: 0.001)
        XCTAssertEqual(box.minY, 2, accuracy: 0.001)
        XCTAssertEqual(box.maxY, 6, accuracy: 0.001)
    }

    func testCompactNumbers() {
        // "1.5.5" is 1.5 then .5; "-1-2" is -1 then -2.
        let path = SVGPath.parse("M1.5.5l-1-2")
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.minX, 0.5, accuracy: 0.001)
        XCTAssertEqual(box.maxY, 0.5, accuracy: 0.001)
        XCTAssertEqual(box.minY, -1.5, accuracy: 0.001)
    }

    func testArcBecomesAHalfCircle() {
        // Half circle of radius 10 from (0,0) to (20,0), bulging down (sweep 1).
        let path = SVGPath.parse("M0 0a10 10 0 0 0 20 0")
        let box = path.boundingBoxOfPath
        XCTAssertEqual(box.width, 20, accuracy: 0.01)
        XCTAssertEqual(box.height, 10, accuracy: 0.05)
    }

    func testEveryIconParsesInsideItsViewBox() {
        let icons: [InkIcon] = [
            .pen, .fountainPen, .pencil, .highlighter, .eraser, .lasso, .undo, .redo, .sidebar, .plus, .more,
            .play, .pause, .stop, .send, .skipBack, .skipForward, .tablet, .phone, .laptop,
        ]
        for icon in icons {
            let box = SVGPath.parse(icon.pathData).boundingBoxOfPath
            XCTAssertFalse(box.isNull, "\(icon)")
            XCTAssertTrue(CGRect(x: 0, y: 0, width: 24, height: 24).insetBy(dx: -0.5, dy: -0.5).contains(box), "\(icon): \(box)")
        }
    }

    /// The media and device icons are the paths of design/icons (#637), letter for letter.
    func testTheMediaAndDeviceIconsMatchTheDesignFiles() throws {
        let files: [(InkIcon, String)] = [
            (.play, "play"), (.pause, "pause"), (.stop, "stop"), (.send, "send"), (.skipBack, "skip-back"),
            (.skipForward, "skip-forward"), (.tablet, "tablet"), (.phone, "phone"), (.laptop, "laptop"),
        ]
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        for (icon, name) in files {
            let url = root.appendingPathComponent("design/icons/\(name).svg")
            guard let svg = try? String(contentsOf: url, encoding: .utf8) else { continue }  // Not on a device run.
            let paths = svg.components(separatedBy: " d=\"").dropFirst().compactMap { $0.components(separatedBy: "\"").first }
            XCTAssertEqual(icon.pathData, paths.joined(separator: " "), name)
        }
    }
}

final class SVGImageTests: XCTestCase {
    func testReadsPathsGroupsAndOpacity() throws {
        let text = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 200">
          <rect x="0" y="0" width="100" height="200" fill="#ffffff"/>
          <g opacity="0.5" transform="translate(10 20)">
            <path d="M0 0L10 0L10 10Z" fill="#1F5FBF" fill-opacity="0.5"/>
          </g>
          <line x1="0" y1="10" x2="100" y2="10" stroke="#BCD0E2" stroke-width="0.5"/>
        </svg>
        """
        let svg = try XCTUnwrap(SVGImage(text))
        XCTAssertEqual(svg.viewBox, CGRect(x: 0, y: 0, width: 100, height: 200))
        XCTAssertEqual(svg.shapes.count, 3)
        let triangle = svg.shapes[1]
        XCTAssertEqual(triangle.opacity, 0.5, accuracy: 0.001)
        XCTAssertEqual(triangle.fill?.alpha ?? 0, 0.5, accuracy: 0.001)
        XCTAssertEqual(triangle.path.boundingBoxOfPath.minX, 10, accuracy: 0.001)
        XCTAssertEqual(triangle.path.boundingBoxOfPath.minY, 20, accuracy: 0.001)
        XCTAssertNotNil(svg.shapes[2].stroke)
    }

    func testRejectsGarbage() {
        XCTAssertNil(SVGImage("not svg"))
    }
}

final class InkColorTests: XCTestCase {
    func testParsesAndFormatsHex() throws {
        let color = try XCTUnwrap(InkColor(hex: "#1F5FBF80"))
        XCTAssertEqual(color.hex, "#1F5FBF80")
        XCTAssertEqual(InkColor(hex: "1f5fbf")?.hex, "#1F5FBFFF")
        XCTAssertNil(InkColor(hex: "#12345"))
        XCTAssertNil(InkColor(hex: "#GGGGGG"))
    }

    func testPaletteMatchesTheSpec() {
        // PEN-08 default palette, read from the generated tokens.
        let pens = InkPalette.pens.map(\.hex)
        XCTAssertEqual(pens.first, "#1A1A1AFF")
        XCTAssertTrue(pens.contains("#1F5FBFFF"))
        XCTAssertTrue(pens.contains("#D62828FF"))
        XCTAssertEqual(pens.count, 12)
        XCTAssertEqual(InkPalette.highlighters.map(\.hex), ["#FFE14DFF", "#9BE67AFF", "#FF9CCBFF", "#8CCBFFFF"])
        XCTAssertEqual(InkPalette.name(for: "#1f5fbfff"), "Blue")
        // A custom color reads as the closest palette name, not its code.
        XCTAssertEqual(InkPalette.name(for: "#2050C0FF"), "Blue")
        XCTAssertEqual(InkPalette.name(for: "#C81E1E"), "Red")
        XCTAssertEqual(InkPalette.name(for: "#FFFFF0FF"), "White")
    }
}

final class GeometryTests: XCTestCase {
    func testPointInPolygon() {
        let square = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 0, y: 10)]
        XCTAssertTrue(InkGeometry.polygon(square, contains: CGPoint(x: 5, y: 5)))
        XCTAssertFalse(InkGeometry.polygon(square, contains: CGPoint(x: 15, y: 5)))
    }

    func testOutlineHitTest() {
        let outline: [Float] = [0, 0, 10, 0, 10, 2, 0, 2]
        XCTAssertTrue(InkGeometry.outline(outline, isWithin: 1, of: CGPoint(x: 5, y: 1)))
        XCTAssertTrue(InkGeometry.outline(outline, isWithin: 3, of: CGPoint(x: 5, y: 4)))
        XCTAssertFalse(InkGeometry.outline(outline, isWithin: 1, of: CGPoint(x: 5, y: 6)))
    }

    func testUnits() {
        XCTAssertEqual(Units.mm(25.4), 72, accuracy: 0.0001)
        XCTAssertEqual(Units.toMM(72), 25.4, accuracy: 0.0001)
    }
}
