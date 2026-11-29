// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import UIKit

// Paper options (flow 2, Templates A1), the notebook settings (paper for
// new pages, reading direction) and headings found in the handwriting
// (flow 2, Pages A4). The rules live in the core (`paper.rs`,
// `outline/handwriting.rs`); the stub follows the same table.

/// The paper of a page, or the paper a new page gets.
struct PagePaperInfo: Hashable {
    /// `blank`, `lined`, `dotted` or `grid`.
    var template: String = "lined"
    /// `A4`, `Letter`, `A5` or `endless-v`.
    var size: String = "A4"
    /// `portrait` or `landscape`.
    var orientation: String = "portrait"
    /// `#RRGGBBAA`, empty for white.
    var color: String = ""

    static let endless = "endless-v"
    /// The sizes of the Add page sheet, in its order.
    static let sizes = ["A4", "Letter", "A5", endless]

    var isEndless: Bool { size == Self.endless }

    /// The size of a new page of this paper, in points (an endless page
    /// starts as A4).
    var pointSize: CGSize {
        if isEndless { return CGSize(width: 595.28, height: 841.89) }
        let base: CGSize = switch size {
        case "Letter": CGSize(width: 612, height: 792)
        case "A5": CGSize(width: 419.53, height: 595.28)
        default: CGSize(width: 595.28, height: 841.89)
        }
        return isLandscape ? CGSize(width: base.height, height: base.width) : base
    }
    var isLandscape: Bool { orientation == "landscape" }

    /// "Lined, cream, A4 portrait" (the Add page sheet's foot line).
    var summary: String {
        let name = PaperOptionsL10n.sizeTitle(self.size)
        let size = isEndless ? name : (isLandscape ? L10n.tr("\(name) landscape") : L10n.tr("\(name) portrait"))
        return [PaperTemplate.title(template), PaperColors.title(color), size].joined(separator: ", ")
    }
}

/// A heading found in the recognized handwriting of a page.
struct HandwritingHeadingInfo: Hashable, Identifiable {
    var pageID: String
    var pageIndex: Int
    /// Top of the line, page points.
    var y: CGFloat
    var title: String
    /// 0 for the largest headings, 1 for the others.
    var level: Int

    var id: String { "\(pageID)@\(Int(y))" }
}

/// What the editor asks of a notebook for paper options, the notebook
/// settings and the handwriting headings.
protocol NotebookPaperBackend: AnyObject {
    /// Page id to its paper.
    func pagePapers() -> [String: PagePaperInfo]
    /// The notebook's paper for new pages ("Use for new pages"), if set.
    func pageDefaults() -> PagePaperInfo?
    func setPageDefaults(_ paper: PagePaperInfo?) throws
    /// The paper a page added at `index` gets with one tap.
    func newPagePaper(at index: Int) -> PagePaperInfo
    func addPage(at index: Int, paper: PagePaperInfo) throws -> InkPageInfo
    /// "Change paper": the template and the color of a page.
    func setPagePaper(pageID: String, template: String, color: String) throws
    /// `ltr` or `rtl`.
    var direction: String { get }
    func setDirection(_ direction: String) throws
    /// Fits an endless page to its ink; the new page when its height changed.
    func fitEndlessPage(id: String, trim: Bool) throws -> InkPageInfo?
    func handwritingHeadings() -> [HandwritingHeadingInfo]
}

/// The paper colors of the Add page sheet (the core's `PAPER_COLORS`).
enum PaperColors {
    static let presets: [(name: String, hex: String)] = [
        ("white", "#FFFFFFFF"), ("cream", "#FBF6EAFF"), ("gray", "#EEF1F1FF"), ("dark", "#1E2526FF"),
    ]
    /// Template lines on dark paper (the core's `DARK_LINE_COLOR`).
    static let darkLine = "#46575A"

    /// The stored form: `#RRGGBBAA`, empty for white.
    static func normalized(_ color: String) -> String {
        let c = color.trimmingCharacters(in: .whitespaces)
        if let preset = presets.first(where: { $0.name.caseInsensitiveCompare(c) == .orderedSame }) {
            return preset.hex == presets[0].hex ? "" : preset.hex
        }
        var hex = c.uppercased()
        if !hex.hasPrefix("#") { hex = "#" + hex }
        if hex.count == 7 { hex += "FF" }
        return hex == presets[0].hex || hex.count != 9 ? "" : hex
    }

    static func name(_ color: String) -> String? {
        let hex = normalized(color)
        return presets.first { $0.hex == (hex.isEmpty ? presets[0].hex : hex) }?.name
    }

    static func title(_ color: String) -> String {
        switch name(color) {
        case "cream": L10n.tr("cream")
        case "gray": L10n.tr("gray")
        case "dark": L10n.tr("dark")
        case "white", .none: L10n.tr("white")
        default: L10n.tr("white")
        }
    }

    /// The swatch's accessibility label ("Cream paper").
    static func label(_ name: String) -> String {
        switch name {
        case "cream": L10n.tr("Cream paper")
        case "gray": L10n.tr("Gray paper")
        case "dark": L10n.tr("Dark paper")
        default: L10n.tr("White paper")
        }
    }

    /// Relative luminance under 0.25, as the core decides.
    static func isDark(_ color: String) -> Bool {
        let hex = normalized(color)
        guard hex.count == 9 else { return false }
        func channel(_ i: Int) -> Double {
            let start = hex.index(hex.startIndex, offsetBy: i)
            let v = Double(UInt8(hex[start ..< hex.index(start, offsetBy: 2)], radix: 16) ?? 255) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(1) + 0.7152 * channel(3) + 0.0722 * channel(5) < 0.25
    }

    static func uiColor(_ color: String) -> UIColor {
        let hex = normalized(color)
        guard hex.count == 9, let v = UInt32(hex.dropFirst(), radix: 16) else { return .white }
        return UIColor(red: CGFloat((v >> 24) & 0xff) / 255, green: CGFloat((v >> 16) & 0xff) / 255, // ink-content: the paper color stored in the notebook
                       blue: CGFloat((v >> 8) & 0xff) / 255, alpha: CGFloat(v & 0xff) / 255)
    }
}

/// Strings of the paper options.
enum PaperOptionsL10n {
    static func sizeTitle(_ size: String) -> String {
        switch size {
        case PagePaperInfo.endless: L10n.tr("Endless")
        default: size
        }
    }
}
