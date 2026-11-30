// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if DEBUG
extension DemoContent {
    /// For EpubReaderUITests (`-demo.epubReader`): a small book of two chapters with a table of contents.
    /// With `-demo.epubOpenedBefore`, it is as a build without "Text size for new books" leaves a book that was opened
    /// but never changed: a reading position, no size of its own, and 150 % picked last in another book.
    static func seedEpubReader(_ backend: LibraryBackend) {
        let name = "Timekeeping.epub"
        guard (try? backend.item(name)) == nil else { return }
        // The sizes outlive `-library.reset`; without this, a second run on a simulator finds the book's old size.
        let defaults = UserDefaults.standard
        for key in [EpubReaderModel.settingsKey(name) + ".font", "epub.font", DocumentSettings.newBookTextSizeKey] {
            defaults.removeObject(forKey: key)
        }
        defer {
            if ProcessInfo.processInfo.arguments.contains("-demo.epubOpenedBefore") {
                defaults.set(1.5, forKey: "epub.font")
                if let book = try? backend.documents?.openDocument(name) {
                    try? book.setEpubPosition(EpubPosition(href: "OEBPS/ch1.xhtml", cfi: "", progression: 0))
                    try? book.close()
                }
            }
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? DemoEpub.book().write(to: url)
        _ = try? backend.importFile(at: url.path(percentEncoded: false), into: "")
        try? FileManager.default.removeItem(at: url)
    }
}

/// A valid EPUB 3, written by hand: the files stored (not compressed) in a zip, `mimetype` first.
enum DemoEpub {
    static let title = "A Short History of Timekeeping"

    static let chapters: [(title: String, paragraphs: [String])] = [
        ("Shadows and water", [
            "For most of the Middle Ages a good town clock was expected to drift by a quarter of an hour a day. Nobody minded much. The bells rang for prayers and markets, and the sun settled any argument about noon.",
            "Water clocks kept the hours at night, when there was no shadow to read.",
        ]),
        ("The pendulum clock", [
            "That changed on Christmas Day in 1656, when Christiaan Huygens finished the first clock governed by a pendulum. Its error was closer to fifteen seconds a day.",
            "The idea itself was not new. Galileo had noticed that a swinging weight keeps time, and late in his life he sketched an escapement for it with his son Vincenzio. The clock was never finished.",
            "By 1670 the anchor escapement made small arcs possible, and the long-case clock became the furniture of every prosperous hall.",
        ]),
    ]

    /// The book as the bytes of an `.epub` file.
    static func book() -> Data {
        var files: [(name: String, data: Data)] = [
            ("mimetype", Data("application/epub+zip".utf8)),
            ("META-INF/container.xml", Data("""
            <?xml version="1.0" encoding="UTF-8"?>
            <container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
              <rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles>
            </container>
            """.utf8)),
            ("OEBPS/content.opf", Data(opf.utf8)),
            ("OEBPS/nav.xhtml", Data(nav.utf8)),
        ]
        for (index, chapter) in chapters.enumerated() {
            files.append(("OEBPS/ch\(index + 1).xhtml", Data(page(number: index + 1, chapter).utf8)))
        }
        return StoredZip.archive(files)
    }

    private static var opf: String {
        let items = chapters.indices.map { "<item id=\"ch\($0 + 1)\" href=\"ch\($0 + 1).xhtml\" media-type=\"application/xhtml+xml\"/>" }
        let spine = chapters.indices.map { "<itemref idref=\"ch\($0 + 1)\"/>" }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="en">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="id">urn:inkstead:demo:timekeeping</dc:identifier>
            <dc:title>\(title)</dc:title>
            <dc:creator>Mara Ellery</dc:creator>
            <dc:language>en</dc:language>
            <meta property="dcterms:modified">2026-11-27T00:00:00Z</meta>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            \(items.joined(separator: "\n    "))
          </manifest>
          <spine>
            \(spine.joined(separator: "\n    "))
          </spine>
        </package>
        """
    }

    private static var nav: String {
        let entries = chapters.enumerated().map { "<li><a href=\"ch\($0.offset + 1).xhtml\">\($0.offset + 1) · \($0.element.title)</a></li>" }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="en">
          <head><title>\(title)</title></head>
          <body><nav epub:type="toc"><ol>\(entries.joined())</ol></nav></body>
        </html>
        """
    }

    private static func page(number: Int, _ chapter: (title: String, paragraphs: [String])) -> String {
        let body = chapter.paragraphs.map { "<p>\($0)</p>" }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xml:lang="en">
          <head><title>\(chapter.title)</title></head>
          <body><h1>\(number) · \(chapter.title)</h1>
        \(body)
          </body>
        </html>
        """
    }
}

/// A zip of stored files (no compression), enough for an EPUB: local headers, the central directory and its end.
enum StoredZip {
    static func archive(_ files: [(name: String, data: Data)]) -> Data {
        var out = Data()
        var central = Data()
        for file in files {
            let name = Data(file.name.utf8)
            let crc = crc32(file.data)
            let offset = UInt32(out.count)
            out.append(le32(0x0403_4B50))
            out.append(le16(20)); out.append(le16(0)); out.append(le16(0)) // version, flags, stored
            out.append(le16(0)); out.append(le16(0x5B21)) // time, date (2025-09-01)
            out.append(le32(crc)); out.append(le32(UInt32(file.data.count))); out.append(le32(UInt32(file.data.count)))
            out.append(le16(UInt16(name.count))); out.append(le16(0))
            out.append(name)
            out.append(file.data)

            central.append(le32(0x0201_4B50))
            central.append(le16(20)); central.append(le16(20)); central.append(le16(0)); central.append(le16(0))
            central.append(le16(0)); central.append(le16(0x5B21))
            central.append(le32(crc)); central.append(le32(UInt32(file.data.count))); central.append(le32(UInt32(file.data.count)))
            central.append(le16(UInt16(name.count))); central.append(le16(0)); central.append(le16(0))
            central.append(le16(0)); central.append(le16(0)); central.append(le32(0))
            central.append(le32(offset))
            central.append(name)
        }
        let centralOffset = UInt32(out.count)
        out.append(central)
        out.append(le32(0x0605_4B50))
        out.append(le16(0)); out.append(le16(0))
        out.append(le16(UInt16(files.count))); out.append(le16(UInt16(files.count)))
        out.append(le32(UInt32(central.count))); out.append(le32(centralOffset))
        out.append(le16(0))
        return out
    }

    /// CRC-32 (IEEE), as zip uses it.
    static func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                crc = crc & 1 == 1 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
            }
        }
        return ~crc
    }

    private static func le16(_ value: UInt16) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }

    private static func le32(_ value: UInt32) -> Data {
        withUnsafeBytes(of: value.littleEndian) { Data($0) }
    }
}
#endif
