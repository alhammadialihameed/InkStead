// SPDX-License-Identifier: GPL-3.0-or-later

#if DEBUG
import UIKit

extension DemoContent {
    /// A real notebook for the reader comparisons. The graph and callouts are editable ink.
    static func seedLecture(_ library: LibraryBackend, arabic: Bool) throws {
        let entry = try library.createNotebook(in: "", title: arabic ? "المحاضرة ١٤" : "Lecture 14")
        guard let id = entry.notebookID else { return }
        let book = try library.openNotebook(id: id)
        guard let first = try book.pages().first else { return }
        let page = try book.openPage(id: first.id)
        guard let board = page as? CanvasPageBackend else { return }
        let blue = "#2457C5FF", red = "#C8372DFF", ink = "#1B2547FF"
        func line(_ value: String, _ y: CGFloat, _ size: Int, _ color: String) throws {
            let style: [String: Any] = ["font": arabic ? "naskh" : "caveat", "size": size, "color": color,
                                         "align": "start", "dir": arabic ? "rtl" : "auto"]
            let rect = CGRect(x: 40, y: y, width: 515, height: 0)
            _ = try board.addObject(json: InkObject.json(type: "text", rect: rect,
                                                          extra: ["h": NSNull(), "md": value, "style": style]))
        }
        func stroke(_ color: String, width: Float = 2, _ points: [CGPoint]) throws {
            let samples = points.enumerated().map { index, point in
                InkSample(x: Float(point.x), y: Float(point.y), pressure: 0.6,
                          altitude: 1.2, azimuth: 0, tMs: UInt32(8 * index))
            }
            _ = try page.addStroke(style: InkStyle(tool: .ballpoint, color: color, width: width), points: samples)
        }
        func curve(_ color: String, _ path: (CGFloat) -> CGPoint) throws {
            try stroke(color, (0...96).map { path(CGFloat($0) / 96) })
        }

        try line(arabic ? "المحاضرة ١٤ — الديناميكا الحرارية" : "Lecture 14 — Thermodynamics", 24, 32, ink)
        try curve(blue) { t in CGPoint(x: 40 + t * 485, y: 76 - 3 * sin(.pi * t)) }
        try line(arabic ? "القانون الأول: حفظ الطاقة" : "First law of thermodynamics", 94, 26, blue)
        try line("dU = δQ − δW", 151, 34, ink)
        let centre: CGFloat = arabic ? 442 : 148
        try curve(red) { t in
            let angle = 2 * CGFloat.pi * t
            return CGPoint(x: centre + 125 * cos(angle), y: 176 + 37 * sin(angle))
        }
        try line(arabic ? "الحرارة المضافة إلى الغاز موجبة." : "Heat flows into the gas when Q > 0.", 229, 24, ink)
        try line(arabic ? "يبذل الغاز شغلاً عندما يتمدد." : "Expansion does work on the surroundings.", 274, 24, ink)
        try line(arabic ? "مخطط الضغط والحجم" : "Pressure and volume", 337, 28, blue)
        try stroke(ink, [CGPoint(x: 78, y: 420), CGPoint(x: 78, y: 642), CGPoint(x: 498, y: 642)])
        try curve(blue) { t in CGPoint(x: 110 + 350 * t, y: 630 - 201 / (1 + 4 * t)) }
        try curve(red) { t in CGPoint(x: 110 + 350 * t, y: 630 - 201 / pow(1 + 4 * t, 1.4)) }
        try line(arabic ? "ثابت الحرارة  PV = C" : "Isothermal     PV = constant", 665, 24, blue)
        try line(arabic ? "كظوم  PVᵞ = C" : "Adiabatic       PVᵞ = constant", 710, 24, red)
        try page.save()
        for index in 1...3 { _ = try book.addPage(at: index, template: "lined") }
    }
}
#endif
