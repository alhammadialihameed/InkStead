// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

#if DEBUG
extension DemoContent {
    /// For the ePub reader's right-to-left checks (`-demo.epubArabic`): a short Arabic book whose pages go from right
    /// to left (`page-progression-direction="rtl"`), with one English line inside it. Original placeholder text.
    static func seedEpubArabic(_ backend: LibraryBackend) {
        let name = "Letters from the sea.epub"
        guard (try? backend.item(name)) == nil else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? DemoEpubArabic.book().write(to: url)
        _ = try? backend.importFile(at: url.path(percentEncoded: false), into: "")
        try? FileManager.default.removeItem(at: url)
    }
}

/// A valid EPUB 3 in Arabic, read right to left, written by hand like DemoEpub.
enum DemoEpubArabic {
    static let title = "رسائل من البحر"

    static let chapters: [(title: String, paragraphs: [String])] = [
        ("المنارة", [
            "كانت المنارة أول ما يراه القادمون من البحر. بيضاء وضيقة، تقف على صخرة سوداء عند طرف الميناء، وتدور فيها النار كل ليلة كأنها تعدّ السفن واحدة واحدة.",
            "كان جدي حارسها ثلاثين عامًا. يصعد الدرج كل مساء ومعه دفتر صغير، ويكتب فيه اسم كل سفينة تمر، واتجاه الريح، ولون الماء عند الغروب.",
            "حين مات وجدنا الدفاتر في صندوق خشبي تحت سريره، مرتبة حسب السنوات. في الصفحة الأخيرة سطر واحد بالإنجليزية، بخطه المائل: <span dir=\"ltr\" lang=\"en\">Keep the light, the ships will come.</span>",
            "قرأته أمي بصوت عالٍ ثم أغلقت الدفتر ولم تقل شيئًا. في الصباح صعدت الدرج بنفسها.",
            "ومنذ ذلك اليوم لم تنطفئ المنارة ليلة واحدة.",
        ]),
        ("الدفاتر", [
            "في الدفتر الأول أسماء سفن لم يعد أحد يذكرها، وفي الهوامش رسوم صغيرة لأشرعة وطيور.",
            "كتب جدي عن الشتاء الطويل الذي تجمّد فيه الميناء، وعن الصيف الذي جاءت فيه الحيتان قريبًا من الشاطئ.",
            "وفي كل صفحة، مهما كان الطقس، سطر واحد لا يتغير: أُشعلت النار عند الغروب.",
            "قرأت أمي الدفاتر كلها في شتاء واحد، ثم بدأت دفترًا جديدًا بخطها.",
        ]),
        ("الضوء", [
            "اليوم تعمل المنارة بالكهرباء، ولا تحتاج أحدًا يصعد الدرج كل مساء.",
            "لكن أمي ما زالت تصعد، وتكتب في دفترها اسم كل سفينة تمر، واتجاه الريح، ولون الماء عند الغروب.",
            "وحين أسألها لماذا، تبتسم وتقول إن الضوء لا يكفي وحده، وإن أحدًا يجب أن يرى السفن.",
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
            files.append(("OEBPS/ch\(index + 1).xhtml", Data(page(chapter).utf8)))
        }
        return StoredZip.archive(files)
    }

    private static var opf: String {
        let items = chapters.indices.map { "<item id=\"ch\($0 + 1)\" href=\"ch\($0 + 1).xhtml\" media-type=\"application/xhtml+xml\"/>" }
        let spine = chapters.indices.map { "<itemref idref=\"ch\($0 + 1)\"/>" }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="id" xml:lang="ar" dir="rtl">
          <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
            <dc:identifier id="id">urn:inkstead:demo:letters-from-the-sea</dc:identifier>
            <dc:title>\(title)</dc:title>
            <dc:creator>ليلى حداد</dc:creator>
            <dc:language>ar</dc:language>
            <meta property="dcterms:modified">2026-12-01T00:00:00Z</meta>
          </metadata>
          <manifest>
            <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>
            \(items.joined(separator: "\n    "))
          </manifest>
          <spine page-progression-direction="rtl">
            \(spine.joined(separator: "\n    "))
          </spine>
        </package>
        """
    }

    private static var nav: String {
        let entries = chapters.enumerated().map { "<li><a href=\"ch\($0.offset + 1).xhtml\">\($0.element.title)</a></li>" }
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops" xml:lang="ar" lang="ar" dir="rtl">
          <head><title>\(title)</title></head>
          <body><nav epub:type="toc"><ol>\(entries.joined())</ol></nav></body>
        </html>
        """
    }

    private static func page(_ chapter: (title: String, paragraphs: [String])) -> String {
        let body = chapter.paragraphs.map { "<p>\($0)</p>" }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <html xmlns="http://www.w3.org/1999/xhtml" xml:lang="ar" lang="ar" dir="rtl">
          <head><title>\(chapter.title)</title></head>
          <body><h1>\(chapter.title)</h1>
        \(body)
          </body>
        </html>
        """
    }
}
#endif
