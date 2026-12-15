// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

#if DEBUG
extension DemoContent {
    /// For CoreGapsUITests (`-demo.coreGaps`): a notebook with a handwritten
    /// task ("Pendulum" beside a checkbox, read for Tasks) and a PDF with
    /// text on two pages.
    static func seedCoreGaps(_ backend: LibraryBackend) {
        if (try? backend.item("Lab book.ink")) == nil,
           let entry = try? backend.createNotebook(in: "", title: "Lab book"),
           let id = entry.notebookID,
           let notebook = try? backend.openNotebook(id: id),
           let info = try? notebook.pages().first,
           let page = try? notebook.openPage(id: info.id),
           let board = page as? CanvasPageBackend {
            _ = try? board.addObject(json: InkObject.json(type: "checkbox", rect: CGRect(x: 40, y: 146, width: 18, height: 18),
                                                          extra: ["checked": false, "label": [String]()]))
            let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2.2)
            for line in inkRows("Pendulum", at: CGPoint(x: 72, y: 120)) {
                _ = try? page.addStroke(style: style, points: line)
            }
            try? page.save()
            _ = try? page.recognizePage()
        }
        if (try? backend.item("Mechanics.pdf")) == nil {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Mechanics.pdf")
            try? textPDF(illustrated: TestSwitches.has("-demo.readerParity")).write(to: url)
            if let entry = try? backend.importFile(at: url.path(percentEncoded: false), into: ""),
               TestSwitches.has("-demo.annotatedPage"), let library = backend as? DocumentLibrary,
               let pdf = try? library.openDocument(entry.path) {
                _ = try? pdf.addHighlight(page: 0, rects: [CGRect(x: 72, y: 72, width: 205, height: 24)],
                                          cfi: nil, quote: "The simple pendulum", color: "#FFE66D", note: "")
            }
            try? FileManager.default.removeItem(at: url)
        }
        // PDFReaderUITests: a PDF locked with the password "inkstead" and one that is damaged.
        if ProcessInfo.processInfo.arguments.contains("-demo.readerStates") {
            seedReaderStates(backend)
        }
        // PDFPanelsUITests: an empty excerpt collection for Mechanics.
        if ProcessInfo.processInfo.arguments.contains("-demo.emptyCollection"), (try? backend.item("Excerpts - Mechanics.md")) == nil {
            _ = try? backend.createNote(in: "", title: "Excerpts - Mechanics")
        }
    }

    static func seedReaderStates(_ backend: LibraryBackend) {
        let files: [(String, Data)] = [
            ("Exam 2025.pdf", lockedPDF(password: "inkstead")),
            // A header and nothing else: no list of pages to read.
            ("Lecture 4.pdf", Data("%PDF-1.7\n%\u{E2}\u{E3}\u{CF}\u{D3}\n1 0 obj\n<<>>\n%%EOF\n".utf8)),
        ]
        for (name, data) in files where (try? backend.item(name)) == nil {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try? data.write(to: url)
            _ = try? backend.importFile(at: url.path(percentEncoded: false), into: "")
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// One page of text, opened only with `password`.
    static func lockedPDF(password: String) -> Data {
        let bounds = CGRect(origin: .zero, size: Units.a4)
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextUserPassword as String: password,
            kCGPDFContextOwnerPassword as String: password,
        ]
        return UIGraphicsPDFRenderer(bounds: bounds, format: format).pdfData { context in
            context.beginPage()
            ("Exam 2025" as NSString).draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 20)])
        }
    }

    /// Two A4 pages of plain text.
    static func textPDF(illustrated: Bool = false) -> Data {
        let bounds = CGRect(origin: .zero, size: Units.a4)
        let font = UIFont(name: "Georgia", size: 15) ?? .systemFont(ofSize: 15)
        let pages = [
            ("The simple pendulum", "A simple pendulum is a point mass hung from a light string. Pulled aside and released, it swings back and forth about its lowest point. For small angles the motion is very nearly simple harmonic, and that is what makes the pendulum such a good clock."),
            ("Damped oscillations", "Every real pendulum loses energy to the air and to its pivot. The swing dies out slowly, and the time it takes tells how strong the damping is."),
        ]
        // English text set left to right: the natural alignment followed the app's language and made the same PDF
        // right-aligned when the app ran in Arabic (review 2, PDF must-fix 6). A PDF looks the same in every language.
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .left
        paragraph.baseWritingDirection = .leftToRight
        return UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
            for (index, page) in pages.enumerated() {
                let (title, text) = page
                context.beginPage()
                (title as NSString).draw(at: CGPoint(x: 72, y: 72),
                                         withAttributes: [.font: UIFont.boldSystemFont(ofSize: 20), .paragraphStyle: paragraph])
                (text as NSString).draw(in: CGRect(x: 72, y: 120, width: bounds.width - 144, height: 400),
                                        withAttributes: [.font: font, .paragraphStyle: paragraph])
                if illustrated {
                    let blue = UIColor(Tokens.Theme.light.colors.accent)
                    func block(_ text: String, _ y: CGFloat, heading: Bool = false) {
                        (text as NSString).draw(in: CGRect(x: 72, y: y, width: bounds.width - 144, height: 118),
                                                withAttributes: [.font: heading ? UIFont.boldSystemFont(ofSize: 16) : font,
                                                                 .foregroundColor: heading ? blue : UIColor(Tokens.Theme.light.colors.onSurface),
                                                                 .paragraphStyle: paragraph])
                    }
                    block("MECHANICS     /     OSCILLATIONS                                      0" + String(index + 1), 32, heading: true)
                    block(index == 0 ? "Measuring the period" : "Tracking the amplitude", 234, heading: true)
                    block(index == 0
                          ? "Start the timer as the bob crosses the centre line. Count ten complete swings and divide the elapsed time by ten. Repeat the measurement with a longer string, keeping the angle of release small."
                          : "Mark each turning point on the scale behind the bob. Record the distance from the centre line after every full swing. The spacing of the marks shows how quickly the oscillation loses energy.", 264)
                    let pivot = CGPoint(x: bounds.midX, y: 358)
                    let drawing = context.cgContext
                    drawing.saveGState()
                    drawing.setStrokeColor(blue.cgColor)
                    drawing.setFillColor(blue.cgColor)
                    drawing.setLineWidth(2)
                    drawing.strokeLineSegments(between: [CGPoint(x: pivot.x - 52, y: pivot.y), CGPoint(x: pivot.x + 52, y: pivot.y)])
                    for angle: CGFloat in [-0.46, 0, 0.46] {
                        let bob = CGPoint(x: pivot.x + 134 * sin(angle), y: pivot.y + 134 * cos(angle))
                        drawing.setAlpha(angle == 0 ? 1 : 0.45)
                        drawing.strokeLineSegments(between: [pivot, bob])
                        drawing.fillEllipse(in: CGRect(x: bob.x - 11, y: bob.y - 11, width: 22, height: 22))
                    }
                    drawing.restoreGState()
                    block("Figure 1. The bob at the centre and at the two turning points.", 526)
                    block(index == 0 ? "Length and time" : "Comparing two runs", 576, heading: true)
                    block(index == 0
                          ? "The period grows with the square root of the length. A pendulum four times as long takes twice as long to return to its starting point. Changing the mass alone has little effect on the time of a swing."
                          : "A broad bob pushes more air out of its way than a narrow one. Compare the number of cycles it takes each pendulum to reach half its initial amplitude. Keep the string length and mass fixed.", 608)
                    block("In the laboratory, measure the length from the pivot to the centre of the bob. Note the uncertainty in each reading before comparing the observed motion with the prediction.", 712)
                }
            }
        }
    }
}
#endif
