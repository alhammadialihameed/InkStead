// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
#if canImport(InksteadCore)
import InksteadCore
#endif
@testable import Inkstead

/// Text boxes on the iPad and iPhone (docs/spec/tools/text.md): a pen tap opens a box, also with
/// a pen tool on, but not in read mode (T2); the editor is a plain editable text view, so Scribble
/// writes into it (T4); `# ` at the start of a line makes a heading (T5).
final class TextBoxToolTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-text-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let notebookID = try library.createNotebook(title: "Text").id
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
        canvas.endTextEditing()
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    /// A text box at (100, 500), 200 pt wide, not open; returns a point on its first line.
    private func addBox(_ text: String = "Hello there") throws -> CGPoint {
        try XCTSkipUnless(model.hasCanvas, "text boxes need the canvas")
        model.addTextBox(at: CGPoint(x: 100, y: 500), width: 200, text: text, edit: false)
        model.reloadCurrentPageContent()
        canvas.layoutIfNeeded()
        return CGPoint(x: 130, y: 508)
    }

    private func editor() -> TextBoxEditorView? {
        func find(_ view: UIView) -> TextBoxEditorView? {
            (view as? TextBoxEditorView) ?? view.subviews.lazy.compactMap(find).first
        }
        return find(canvas)
    }

    // MARK: T2 a pen tap opens it

    func testAPenTapOnATextBoxOpensIt() throws {
        let point = try addBox()
        model.selectTool(.pen(.ballpoint))
        XCTAssertNil(canvas.editingObjectID)
        XCTAssertTrue(canvas.pageView.tapObjectWithPen(at: point), "a pen tap on the text box did nothing")
        let id = try XCTUnwrap(canvas.editingObjectID, "the pen tap did not open the box")
        XCTAssertEqual(canvas.pageView.object(id)?.kind, .text)
        XCTAssertEqual(editor()?.text, "Hello there")
    }

    func testAPenTapOnPaperOpensNothing() throws {
        _ = try addBox()
        XCTAssertFalse(canvas.pageView.tapObjectWithPen(at: CGPoint(x: 600, y: 900)))
        XCTAssertNil(canvas.editingObjectID)
    }

    func testInReadModeAPenTapDoesNotOpenIt() throws {
        let point = try addBox()
        model.setReadMode(true)
        XCTAssertFalse(canvas.pageView.tapObjectWithPen(at: point))
        XCTAssertNil(canvas.editingObjectID)
    }

    // MARK: T4 handwriting

    /// Scribble writes into any editable text view that is not a password field, unless an
    /// interaction turns it off; nothing in the canvas does.
    func testTheEditorTakesScribble() throws {
        let point = try addBox()
        canvas.pageView.tapObjectWithPen(at: point)
        let view = try XCTUnwrap(editor(), "no editor")
        XCTAssertTrue(view.isEditable)
        XCTAssertFalse(view.isSecureTextEntry)
        XCTAssertTrue(view.isUserInteractionEnabled)
        var chain: UIView? = view
        while let current = chain {
            for interaction in current.interactions {
                XCTAssertFalse(interaction is UIScribbleInteraction, "a Scribble interaction on \(type(of: current))")
                XCTAssertFalse(String(describing: type(of: interaction)).contains("IndirectScribble"),
                               "an indirect Scribble interaction on \(type(of: current))")
            }
            chain = current.superview
        }
        // No placeholder to hide while people write (HIG Apple Pencil and Scribble).
        XCTAssertFalse(view.subviews.contains { ($0 as? UILabel)?.isHidden == false })
    }

    // MARK: T5 Markdown shortcuts

    /// `# ` at the start of a line makes that line a heading; the marker is not drawn.
    func testAHashAndASpaceMakeAHeading() throws {
        func check(_ spans: ((String) -> [MarkdownSpan])?) throws {
            let object = try XCTUnwrap(InkObject(fields: [
                "id": "o-1", "type": "text", "layer": "", "z": "a0", "x": 0, "y": 0, "w": 240, "h": 0, "rot": 0,
                "md": "# Shopping\nmilk", "locked": false,
                "style": ["align": "start", "dir": "auto", "font": "system", "size": 14],
            ]))
            let text = TextBoxLayout.attributed(object, spans: spans)
            XCTAssertTrue(text.string.hasPrefix("Shopping"), "the marker is drawn: \(text.string)")
            let heading = try XCTUnwrap(text.attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
            let body = try XCTUnwrap(text.attribute(.font, at: text.length - 1, effectiveRange: nil) as? UIFont)
            XCTAssertGreaterThan(heading.pointSize, body.pointSize * 1.3)
            XCTAssertTrue(heading.fontDescriptor.symbolicTraits.contains(.traitBold))
            // Without the space it stays text.
            let plain = try XCTUnwrap(InkObject(fields: object.fields.merging(["md": "#Shopping"]) { $1 }))
            let font = try XCTUnwrap(TextBoxLayout.attributed(plain, spans: spans).attribute(.font, at: 0, effectiveRange: nil) as? UIFont)
            XCTAssertEqual(font.pointSize, body.pointSize, accuracy: 0.5)
        }
        try check(nil)
        #if canImport(InksteadCore)
        try check { text in
            InksteadCore.markdownSpans(text: text).map {
                MarkdownSpan(start: Int($0.start), end: Int($0.end), kind: MarkdownSpanKind($0.kind), level: Int($0.level))
            }
        }
        #endif
    }
}
