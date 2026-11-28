// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The laser pointer (PEN-23, #170): its trail is a line along the pen, not a
/// filled shape, and only the dot at the tip is filled.
final class LaserTests: XCTestCase {
    /// The alpha of each pixel after drawing the trail and dot layers.
    private func render(_ points: [CGPoint], trail: Bool = true, dot: Bool = true) -> (CGPoint) -> UInt8 {
        let size = CGSize(width: 200, height: 200)
        let line = CAShapeLayer()
        let tip = CAShapeLayer()
        line.addSublayer(tip)
        line.frame = CGRect(origin: .zero, size: size)
        LaserLook.style(trail: line, dot: tip, color: UIColor.red.cgColor, zoom: 1)
        line.shadowOpacity = 0  // the glow is not what this test looks at
        let paths = LaserLook.paths(points: points, trail: trail, dot: dot, width: 4)
        line.lineWidth = 4
        line.path = paths.trail
        tip.path = paths.dot
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            line.render(in: context.cgContext)
        }
        let cg = image.cgImage!
        let data = CFDataGetBytePtr(cg.dataProvider!.data!)!
        let bytesPerRow = cg.bytesPerRow
        let alphaOffset = cg.alphaInfo == .premultipliedFirst || cg.alphaInfo == .first ? 0 : 3
        return { p in data[Int(p.y) * bytesPerRow + Int(p.x) * 4 + alphaOffset] }
    }

    func testTheTrailIsALineNotAFilledShape() {
        // A turn: a straight move out and back at an angle, as in the beta's recording.
        let alpha = render([CGPoint(x: 20, y: 20), CGPoint(x: 180, y: 20), CGPoint(x: 100, y: 160)])
        XCTAssertGreaterThan(alpha(CGPoint(x: 100, y: 20)), 128, "the line along the pen is drawn")
        XCTAssertGreaterThan(alpha(CGPoint(x: 140, y: 90)), 128, "the second leg is drawn")
        XCTAssertEqual(alpha(CGPoint(x: 100, y: 65)), 0, "the area inside the path is filled")
    }

    func testALoopStaysOpenInside() {
        let loop = (0...36).map { i -> CGPoint in
            let a = CGFloat(i) / 36 * 2 * .pi
            return CGPoint(x: 100 + 60 * cos(a), y: 100 + 60 * sin(a))
        }
        let alpha = render(loop)
        XCTAssertGreaterThan(alpha(CGPoint(x: 160, y: 100)), 128)
        XCTAssertEqual(alpha(CGPoint(x: 100, y: 100)), 0, "the loop is filled")
    }

    /// #170 (the owner's beta): a second touch within the fade starts its own trail; no line joins the two.
    func testTwoTouchesAreNotJoined() {
        let points = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 100, y: 100), CGPoint(x: 110, y: 100)]
        let path = LaserLook.paths(points: points, touches: [1, 1, 2, 2], trail: true, dot: false, width: 4).trail
        var moves = 0, lines: [CGPoint] = []
        path.applyWithBlock { element in
            switch element.pointee.type {
            case .moveToPoint: moves += 1
            case .addLineToPoint: lines.append(element.pointee.points[0])
            default: break
            }
        }
        XCTAssertEqual(moves, 2, "one line per touch")
        XCTAssertEqual(lines, [CGPoint(x: 10, y: 0), CGPoint(x: 110, y: 100)], "no line from the first touch to the second")
        // One touch is still one line.
        var single = 0
        LaserLook.paths(points: points, touches: [1, 1, 1, 1], trail: true, dot: false, width: 4).trail.applyWithBlock {
            if $0.pointee.type == .moveToPoint { single += 1 }
        }
        XCTAssertEqual(single, 1)
    }

    func testOnlyTheDotIsFilled() {
        let alpha = render([CGPoint(x: 20, y: 20), CGPoint(x: 100, y: 100)], trail: false)
        XCTAssertGreaterThan(alpha(CGPoint(x: 100, y: 100)), 128, "no dot at the tip")
        XCTAssertEqual(alpha(CGPoint(x: 60, y: 60)), 0, "the trail is drawn although it is off")
        XCTAssertNil(LaserLook.paths(points: [CGPoint(x: 1, y: 1)], trail: true, dot: false, width: 4).dot)
    }

    /// T5: the dot follows the hovering pen; no trail, and nothing once the pen leaves.
    func testAHoverMovesTheDot() throws {
        let first = try XCTUnwrap(LaserLook.hoverDot(at: CGPoint(x: 40, y: 60), width: 4))
        XCTAssertEqual(first.boundingBox.midX, 40, accuracy: 0.01)
        XCTAssertEqual(first.boundingBox.midY, 60, accuracy: 0.01)
        let next = try XCTUnwrap(LaserLook.hoverDot(at: CGPoint(x: 120, y: 90), width: 4))
        XCTAssertEqual(next.boundingBox.midX, 120, accuracy: 0.01)
        XCTAssertEqual(next.boundingBox.midY, 90, accuracy: 0.01)
        XCTAssertNil(LaserLook.hoverDot(at: nil, width: 4))
    }

    /// T7: on a dark page the laser is a lighter tint of its color; on a light page the color itself.
    func testADarkPageUsesALighterTint() throws {
        let red = CGColor(srgbRed: 0.84, green: 0.16, blue: 0.16, alpha: 1)
        XCTAssertEqual(LaserLook.tint(red, darkPage: false), red)
        let light = try XCTUnwrap(LaserLook.tint(red, darkPage: true).components)
        XCTAssertEqual(light[0], 0.92, accuracy: 0.01)
        XCTAssertEqual(light[1], 0.58, accuracy: 0.01)
        XCTAssertEqual(light[2], 0.58, accuracy: 0.01)
        XCTAssertEqual(light[3], 1, accuracy: 0.01)
    }
}
