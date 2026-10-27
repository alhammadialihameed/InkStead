// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
#if canImport(InksteadCore)
import InksteadCore
#endif
@testable import Inkstead

/// A text box that grows (the core reports its height as 0 or -1) is drawn
/// where it is, in a canvas-like context (y down), not into a zero-height box.
final class TextBoxRenderTests: XCTestCase {
    func testTextBoxDrawsInPlace() throws {
        try check(CanvasRenderContext())
    }

    #if canImport(InksteadCore)
    func testTextBoxDrawsInPlaceWithCoreSpans() throws {
        var context = CanvasRenderContext()
        context.markdownSpans = { text in
            InksteadCore.markdownSpans(text: text).map {
                MarkdownSpan(start: Int($0.start), end: Int($0.end), kind: MarkdownSpanKind($0.kind), level: Int($0.level))
            }
        }
        try check(context)
    }
    #endif

    /// `dir` `auto` follows each paragraph's first strong letter, whatever
    /// the app's language, as on Android (FIRSTSTRONG_LTR).
    func testAutoDirectionFollowsTheText() throws {
        let object = try XCTUnwrap(InkObject(fields: [
            "id": "o-2", "type": "text", "layer": "", "z": "a0", "x": 0, "y": 0, "w": 240, "h": 0, "rot": 0,
            "md": "Call the plumber\nاتصل بأحمد", "locked": false,
            "style": ["align": "start", "dir": "auto", "font": "system", "size": 14],
        ]))
        let text = TextBoxLayout.attributed(object, spans: nil)
        let string = text.string as NSString
        let english = try XCTUnwrap(text.attribute(.paragraphStyle, at: 0, effectiveRange: nil) as? NSParagraphStyle)
        XCTAssertEqual(english.baseWritingDirection, .leftToRight)
        XCTAssertEqual(english.alignment, .left)
        let arabic = try XCTUnwrap(text.attribute(.paragraphStyle, at: string.length - 1, effectiveRange: nil) as? NSParagraphStyle)
        XCTAssertEqual(arabic.baseWritingDirection, .rightToLeft)
        XCTAssertEqual(arabic.alignment, .right)
    }

    private func check(_ context: CanvasRenderContext) throws {
        let object = try XCTUnwrap(InkObject(fields: [
            "id": "o-1", "type": "text", "layer": "", "z": "a0", "x": 160, "y": 90, "w": 240, "h": 0, "rot": 0,
            "md": "Hallo tekstvak M4", "locked": false,
            "style": ["align": "start", "color": "#1A1A1AFF", "dir": "auto", "font": "system", "size": 14],
        ]))
        let size = CGSize(width: 600, height: 800)
        let scale: CGFloat = 2
        let ctx = try XCTUnwrap(CGContext(
            data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.translateBy(x: 0, y: size.height * scale)
        ctx.scaleBy(x: scale, y: -scale)
        ctx.setFillColor(UIColor.white.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        CanvasRenderer.drawObject(object, in: ctx, context: context)
        let image = try XCTUnwrap(ctx.makeImage())
        let data = try XCTUnwrap(image.dataProvider?.data as Data?)
        let bpr = image.bytesPerRow
        func dark(in rect: CGRect) -> Int {
            var n = 0
            for y in Int(rect.minY * scale)..<Int(rect.maxY * scale) {
                for x in Int(rect.minX * scale)..<Int(rect.maxX * scale) where data[y * bpr + x * 4] < 128 { n += 1 }
            }
            return n
        }
        let inside = dark(in: CGRect(x: 160, y: 90, width: 240, height: 30))
        let total = dark(in: CGRect(origin: .zero, size: size))
        XCTAssertGreaterThan(inside, 50)
        XCTAssertGreaterThan(Double(inside), Double(total) * 0.9)
    }
}
