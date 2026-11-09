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

    func testOnlyTheDotIsFilled() {
        let alpha = render([CGPoint(x: 20, y: 20), CGPoint(x: 100, y: 100)], trail: false)
        XCTAssertGreaterThan(alpha(CGPoint(x: 100, y: 100)), 128, "no dot at the tip")
        XCTAssertEqual(alpha(CGPoint(x: 60, y: 60)), 0, "the trail is drawn although it is off")
        XCTAssertNil(LaserLook.paths(points: [CGPoint(x: 1, y: 1)], trail: true, dot: false, width: 4).dot)
    }
}
