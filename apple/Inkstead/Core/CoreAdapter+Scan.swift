// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the core's OCR of PDFs and pictures (DOC-13: ocr_page, ocr_plan,
// ocr_progress, ocr_text in recognize.rs) to ScanTextBackend in
// ScanOCR.swift. Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension CoreLibraryBackend: ScanTextBackend {
    func ocrPage(path: String, page: Int, size: CGSize, image: ScanGrayImage, languages: [String]) throws -> Int {
        let settings = RecognizeSettings(langs: languages, ignoreMarks: true, coreOnly: false, context: nil)
        let text = try library.ocrPage(
            path: path, page: UInt32(max(0, page)), unit: "pt", width: Double(size.width), height: Double(size.height),
            imageWidth: UInt32(image.width), imageHeight: UInt32(image.height), pixels: image.pixels,
            platform: VisionTextReader(), settings: settings
        )
        return text.words.count
    }

    func ocrImage(path: String, size: CGSize, image: ScanGrayImage, languages: [String]) throws -> Int {
        let settings = RecognizeSettings(langs: languages, ignoreMarks: true, coreOnly: false, context: nil)
        let text = try library.ocrPage(
            path: path, page: 0, unit: "px", width: Double(size.width), height: Double(size.height),
            imageWidth: UInt32(image.width), imageHeight: UInt32(image.height), pixels: image.pixels,
            platform: VisionTextReader(), settings: settings
        )
        return text.words.count
    }

    func ocrPlan(path: String, pageCount: Int, openPage: Int, textLayer: [Int]) throws -> [Int] {
        try library.ocrPlan(
            path: path, pageCount: UInt32(max(0, pageCount)), openPage: UInt32(max(0, openPage)),
            textLayer: textLayer.map { UInt32(max(0, $0)) }
        ).map { Int($0) }
    }

    func ocrProgress(path: String, pageCount: Int, textLayer: [Int]) throws -> (done: Int, total: Int) {
        let progress = try library.ocrProgress(
            path: path, pageCount: UInt32(max(0, pageCount)), textLayer: textLayer.map { UInt32(max(0, $0)) }
        )
        return (Int(progress.done), Int(progress.total))
    }

    func ocrWords(path: String, page: Int) -> [ScanWord] {
        guard let text = try? library.ocrText(path: path, page: UInt32(max(0, page))) else { return [] }
        return text.words.map {
            ScanWord(text: $0.text, rect: CGRect(x: CGFloat($0.rect.x), y: CGFloat($0.rect.y),
                                                width: CGFloat($0.rect.width), height: CGFloat($0.rect.height)))
        }
    }
}
#endif
