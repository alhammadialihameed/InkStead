// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
#if canImport(InksteadCore)
import func InksteadCore.newDeviceId
#endif
@testable import Inkstead

/// The Lumen chrome of the Markdown editor: behind its own flag (off by default, so the editor stays as it was), its
/// reading type only with the flag, the struck words of a checked task, the strike's time, and its own strings.
@MainActor
final class LumenMarkdownTests: XCTestCase {
    func testPanelHeaderReservesASeparateCloseRowAtAccessibilitySizes() {
        XCTAssertFalse(NoteInfoPanel.stacksPanelHeader(lumen: false, size: .accessibility5))
        XCTAssertFalse(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .xxxLarge))
        XCTAssertTrue(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .accessibility1))
        XCTAssertTrue(NoteInfoPanel.stacksPanelHeader(lumen: true, size: .accessibility5))
    }

    private let suiteName = "LumenMarkdownTests"

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testNewPropertyNamesCannotOverwriteAnExistingRowOrInjectYaml() {
        let properties = [PropertyEntry(key: "course", value: "Physics")]
        for key in ["", "course", "one: two", "one\ntwo", "#comment"] {
            XCTAssertFalse(LumenPropertyEditor.validName(key, existing: properties))
        }
        for key in ["due-date", "jaar_2", "المادة"] {
            XCTAssertTrue(LumenPropertyEditor.validName(key, existing: properties))
        }
    }

    func testTheFlagIsOffByDefault() throws {
        let suite = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.markdown, "the Markdown editor keeps its look until the flag is on")
        flags.set(.markdown, true)
        XCTAssertTrue(flags.markdown)
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [LumenArea.shell.key: true], allOn: false).markdown,
                       "another area's flag leaves the editor alone")
    }

    func testLiveUsesScaledSansTypeWithoutAFontChoice() {
        var theme = MarkdownTheme(colors: Tokens.light, scale: 1.5)
        theme.lumen = true
        XCTAssertEqual(theme.bodyFont(.live), UIFont.systemFont(ofSize: 25.5))
        XCTAssertEqual(theme.headingFont(level: 1, mode: .live), UIFont.systemFont(ofSize: 51, weight: .bold))
        XCTAssertEqual(theme.headingFont(level: 2, mode: .live).pointSize, 33.15, accuracy: 0.01)
        XCTAssertGreaterThanOrEqual(theme.headingLineHeight(level: 1, mode: .live), theme.headingFont(level: 1, mode: .live).lineHeight)
    }

    func testLivePreservesExplicitFontsIncludingArabic() {
        for name in ["serif", "monospace", "naskh", "sans-arabic"] {
            var classic = MarkdownTheme(colors: Tokens.light)
            classic.bodyFamily = name
            var lumen = classic
            lumen.lumen = true
            XCTAssertEqual(lumen.bodyFont(.live), classic.bodyFont(.live))
            XCTAssertEqual(lumen.headingFont(level: 1, mode: .live), classic.headingFont(level: 1, mode: .live))
            XCTAssertEqual(lumen.headingLineHeight(level: 1, mode: .live), classic.headingLineHeight(level: 1, mode: .live))
        }
    }

    func testClassicLiveAndNonLiveModesKeepTheirFonts() {
        let classic = MarkdownTheme(colors: Tokens.light)
        XCTAssertEqual(classic.bodyFont(.live), ReadingFont.uiFont(size: Tokens.TypeSize.mdBody, weight: .regular))
        XCTAssertEqual(classic.headingFont(level: 1, mode: .live), ReadingFont.uiFont(size: Tokens.TypeSize.mdH1, weight: .semibold))
        var lumen = classic
        lumen.lumen = true
        for mode in [MarkdownMode.source, .reading] {
            XCTAssertEqual(lumen.bodyFont(mode), classic.bodyFont(mode))
            XCTAssertEqual(lumen.headingFont(level: 1, mode: mode), classic.headingFont(level: 1, mode: mode))
        }
    }

    func testTheReadingTypeChangesOnlyWithTheFlag() {
        let classic = ReadingPage.document(body: "<p>x</p>", colors: Tokens.light, rightToLeft: false)
        let lumen = ReadingPage.document(body: "<p>x</p>", colors: Tokens.light, rightToLeft: false, lumen: true)
        XCTAssertFalse(classic.contains("line-through"), "without the flag the page is as before")
        XCTAssertTrue(lumen.contains("line-through"), "checked tasks are struck through")
        XCTAssertTrue(lumen.contains("line-height: 1.7"), "the board's looser reading lines")
        XCTAssertTrue(lumen.contains("\(Int(Tokens.TypeSize.mdBody) + 2)px"), "the reading face two points larger")
        XCTAssertTrue(lumen.hasPrefix(classic.prefix(200)), "the Lumen sheet only adds to the base one")
    }

    func testTheStruckWordsAreTheTaskWithoutItsBox() {
        let text = "- [x] Buy milk\n- [ ] Bake\n" as NSString
        // The core's task span starts at the box and runs to the end of the line.
        let span = NSRange(location: 2, length: 13)
        let words = MarkdownStyler.doneTaskWords(span, in: text)
        XCTAssertEqual(text.substring(with: words), "Buy milk")
        XCTAssertEqual(MarkdownStyler.doneTaskWords(NSRange(location: 2, length: 3), in: text).length, 0, "a bare box has no words")
        let arabic = "- [x] اشترِ الحليب" as NSString
        XCTAssertEqual(arabic.substring(with: MarkdownStyler.doneTaskWords(NSRange(location: 2, length: arabic.length - 2), in: arabic)),
                       "اشترِ الحليب")
    }

    func testTheStrikeTakesTheBoardsTime() {
        XCTAssertGreaterThanOrEqual(LumenMarkdown.strikeDuration, 0.25)
        XCTAssertLessThanOrEqual(LumenMarkdown.strikeDuration, 0.32)
    }

    func testTheStylerStrikesCheckedTasksOnlyWithTheFlag() {
        let text = "- [x] Buy milk"
        let span = MarkdownSpan(start: 2, end: (text as NSString).length, kind: .taskDone, level: 0)
        for strikes in [false, true] {
            let storage = NSTextStorage(string: text)
            var theme = MarkdownTheme(colors: Tokens.light)
            theme.lumen = strikes
            MarkdownStyler.style(storage, spans: [span], mode: .live, cursorLine: nil, theme: theme)
            let strike = storage.attribute(.strikethroughStyle, at: 8, effectiveRange: nil) as? Int
            XCTAssertEqual(strike != nil, strikes, "strikes: \(strikes)")
            XCTAssertNil(storage.attribute(.strikethroughStyle, at: 3, effectiveRange: nil), "the box is not struck")
        }
    }

    func testLiveConcealsOnlyCoreHeadingAndWikiSyntaxOutsideFocus() throws {
        let source = "# Heading\n## See [[Target|alias]]\n#tag and `[[literal]]`" as NSString
        let first = source.range(of: "# Heading")
        let second = source.range(of: "## See [[Target|alias]]")
        let wiki = source.range(of: "[[Target|alias]]")
        let spans = [
            MarkdownSpan(start: 0, end: NSMaxRange(first), kind: .heading, level: 1),
            MarkdownSpan(start: 0, end: 2, kind: .syntax, level: 0),
            MarkdownSpan(start: second.location, end: NSMaxRange(second), kind: .heading, level: 2),
            MarkdownSpan(start: second.location, end: second.location + 3, kind: .syntax, level: 0),
            MarkdownSpan(start: wiki.location, end: NSMaxRange(wiki), kind: .wikilink, level: 0),
            MarkdownSpan(start: wiki.location, end: wiki.location + 9, kind: .syntax, level: 0),
            MarkdownSpan(start: NSMaxRange(wiki) - 2, end: NSMaxRange(wiki), kind: .syntax, level: 0),
        ]
        let storage = NSTextStorage(string: source as String)
        var theme = MarkdownTheme(colors: Tokens.light)
        theme.lumen = true
        func clear(_ index: Int) -> Bool {
            (storage.attribute(.foregroundColor, at: index, effectiveRange: nil) as? UIColor)?.cgColor.alpha == 0
        }
        MarkdownStyler.style(storage, spans: spans, mode: .live, cursorLine: first, theme: theme)
        XCTAssertFalse(clear(0))
        XCTAssertTrue(clear(second.location))
        XCTAssertTrue(clear(wiki.location))
        XCTAssertTrue(clear(NSMaxRange(wiki) - 1))
        XCTAssertFalse(clear(source.range(of: "alias").location))
        XCTAssertFalse(clear(source.range(of: "#tag").location))
        XCTAssertFalse(clear(source.range(of: "[[literal]]").location))
        let decoration = try XCTUnwrap(storage.attribute(.lumenLiveParagraph, at: 0, effectiveRange: nil) as? LumenLiveParagraph)
        XCTAssertNotNil(decoration.fill)
        XCTAssertNil(storage.attribute(.lumenLiveParagraph, at: second.location, effectiveRange: nil))
        MarkdownStyler.style(storage, spans: spans, mode: .live, cursorLine: second, theme: theme)
        XCTAssertTrue(clear(0))
        XCTAssertFalse(clear(second.location))
        XCTAssertFalse(clear(wiki.location))
        XCTAssertFalse(clear(NSMaxRange(wiki) - 1))
        XCTAssertEqual(storage.attributedSubstring(from: wiki).string, "[[Target|alias]]")
        XCTAssertEqual(storage.string, source as String)
        XCTAssertEqual(storage.length, source.length)
    }

    func testLiveTaskBoxesRetainUTF16SourceDirectionAndStrike() throws {
        for (marker, words, rtl) in [("[ ]", "Keep 𐐷", false), ("[x]", "راجع النص", true), ("[X]", "Done", false)] {
            let source = "- " + marker + " " + words
            let storage = NSTextStorage(string: source)
            let done = marker != "[ ]"
            let spans = [MarkdownSpan(start: 0, end: 1, kind: .listMarker, level: 1),
                         MarkdownSpan(start: 2, end: source.utf16.count, kind: done ? .taskDone : .taskOpen, level: 1)]
            var theme = MarkdownTheme(colors: Tokens.dark, dark: true)
            theme.lumen = true
            MarkdownStyler.style(storage, spans: spans, mode: .live, cursorLine: nil, theme: theme)
            let paragraph = try XCTUnwrap(storage.attribute(.lumenLiveParagraph, at: 0, effectiveRange: nil) as? LumenLiveParagraph)
            let box = try XCTUnwrap(paragraph.box)
            XCTAssertEqual(box.localOffset, 2)
            XCTAssertEqual(box.checked, done)
            XCTAssertEqual(box.rtl, rtl)
            XCTAssertEqual(box.side, 24)
            XCTAssertEqual((storage.attribute(.foregroundColor, at: 2, effectiveRange: nil) as? UIColor)?.cgColor.alpha, 0)
            XCTAssertEqual(storage.attribute(.strikethroughStyle, at: 6, effectiveRange: nil) != nil, done)
            XCTAssertEqual(storage.attributedSubstring(from: NSRange(location: 2, length: 3)).string, marker)
            XCTAssertEqual(storage.string, source)
        }
    }

    func testSourceAndFlagOffNeverDrawLiveDecorations() {
        let source = "## Heading"
        let spans = [MarkdownSpan(start: 0, end: 10, kind: .heading, level: 2),
                     MarkdownSpan(start: 0, end: 3, kind: .syntax, level: 0)]
        for (lumen, mode) in [(true, MarkdownMode.source), (false, .live), (true, .reading)] {
            let storage = NSTextStorage(string: source)
            var theme = MarkdownTheme(colors: Tokens.light)
            theme.lumen = lumen
            MarkdownStyler.style(storage, spans: spans, mode: mode, cursorLine: nil, theme: theme)
            XCTAssertNil(storage.attribute(.lumenLiveParagraph, at: 0, effectiveRange: nil))
            XCTAssertGreaterThan((storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor)?.cgColor.alpha ?? 0, 0)
        }
    }

    func testTypingShiftsUnchangedSpansWithoutRestylingThem() throws {
        let storage = NSTextStorage(string: "One\nTwo\n## Three")
        let old = [MarkdownSpan(start: 8, end: 16, kind: .heading, level: 2)]
        let current = [MarkdownSpan(start: 10, end: 18, kind: .heading, level: 2)]
        let untouched = NSAttributedString.Key("test.untouched")
        storage.addAttribute(untouched, value: true, range: NSRange(location: 0, length: storage.length))
        let edit = LumenLiveEdit(replaced: NSRange(location: 5, length: 0), inserted: 2)
        storage.replaceCharacters(in: edit.replaced, with: "𐐷")
        let dirty = edit.affected(in: storage.string as NSString, previous: old, current: current, oldBlocks: [], blocks: [])
        XCTAssertEqual(dirty, NSRange(location: 4, length: 6))
        var theme = MarkdownTheme(colors: Tokens.light)
        theme.lumen = true
        _ = MarkdownStyler.style(storage, spans: current, mode: .live, cursorLine: nil, theme: theme,
                                 blocks: nil, inlineMath: nil, scope: dirty)
        XCTAssertNotNil(storage.attribute(untouched, at: 0, effectiveRange: nil))
        XCTAssertNil(storage.attribute(untouched, at: 4, effectiveRange: nil))
        XCTAssertNotNil(storage.attribute(untouched, at: 10, effectiveRange: nil))
        XCTAssertEqual(storage.string, "One\nT𐐷wo\n## Three")
    }

    func testIncrementalStyleIncludesLostSpansAndWholeRenderedBlocks() {
        let text = "one\ntwo\nend\nmore" as NSString
        let edit = LumenLiveEdit(replaced: NSRange(location: 6, length: 1), inserted: 1)
        let before = [MarkdownSpan(start: 0, end: 7, kind: .italic, level: 0)]
        XCTAssertEqual(edit.affected(in: text, previous: before, current: [], oldBlocks: [], blocks: []),
                       NSRange(location: 0, length: 8))
        let block = NSRange(location: 4, length: 7)
        XCTAssertEqual(edit.affected(in: text, previous: [], current: [], oldBlocks: [block], blocks: [block]),
                       NSRange(location: 4, length: 8))
    }

    func testLiveSelectionAndUndoKeepTheOriginalSource() throws {
        let library = StubLibraryBackend()
        let entry = try library.createNote(in: "", title: "Live")
        let note = try library.openNote(entry.path)
        let original = "# عنوان\nSee [[Plan]] 𐐷\n- [ ] Keep"
        try note.setText(original)
        try note.save()
        let model = try MarkdownEditorModel(library: library, path: entry.path)
        let coordinator = MarkdownTextView.Coordinator(model: model)
        let view = MarkdownUITextView(usingTextLayoutManager: true)
        view.text = original
        view.textLayoutManager?.delegate = coordinator.layoutDelegate
        coordinator.textView = view
        var theme = MarkdownTheme(colors: Tokens.light)
        theme.lumen = true
        coordinator.configure(mode: .live, theme: theme, onOpenLink: { _ in })
        let link = (original as NSString).range(of: "[[Plan]]")
        view.selectedRange = link
        coordinator.restyle()
        XCTAssertEqual(view.selectedRange, link)
        XCTAssertEqual(view.text(in: try XCTUnwrap(view.selectedTextRange)), "[[Plan]]")
        XCTAssertEqual(view.textStorage.string, original)
        XCTAssertEqual(try library.openNote(entry.path).text(), original)

        let at = NSMaxRange(link) - 2
        let insertion = NSRange(location: at, length: 0)
        XCTAssertTrue(coordinator.textView(view, shouldChangeTextIn: insertion, replacementText: "s"))
        view.textStorage.replaceCharacters(in: insertion, with: "s")
        view.selectedRange = NSRange(location: at + 1, length: 0)
        coordinator.textViewDidChange(view)
        XCTAssertEqual(model.selection, view.selectedRange)
        XCTAssertEqual(model.text, original.replacingOccurrences(of: "Plan", with: "Plans"))
        coordinator.runCommand(.undo)
        XCTAssertEqual(view.textStorage.string, original)
        XCTAssertEqual(view.selectedRange, insertion)
        coordinator.runCommand(.redo)
        XCTAssertEqual(view.selectedRange, NSRange(location: at + 1, length: 0))
        model.saveNow()
        XCTAssertEqual(try library.openNote(entry.path).text(), view.textStorage.string)
    }

    func testLiveNewlineAndCRLFDeletionRestyleBothSidesOfTheBreak() {
        let split = LumenLiveEdit(replaced: NSRange(location: 3, length: 0), inserted: 1)
        XCTAssertEqual(split.affected(in: "one\ntwo\nthree", previous: [], current: [], oldBlocks: [], blocks: []),
                       NSRange(location: 0, length: 8))
        let join = LumenLiveEdit(replaced: NSRange(location: 3, length: 2), inserted: 0)
        XCTAssertEqual(join.affected(in: "onetwo\r\nthree", previous: [], current: [], oldBlocks: [], blocks: []),
                       NSRange(location: 0, length: 8))
        XCTAssertEqual(join.shifted(NSRange(location: 5, length: 3)), NSRange(location: 3, length: 3))
    }

    func testLiveTableCellCodecDecodesCoreEscapesWithoutTouchingMarkdown() {
        XCTAssertEqual(LumenTableCellCodec.decode(#"a\|b&#10;c"#), "a|b\nc")
        XCTAssertEqual(LumenTableCellCodec.decode(#"a\\b"#), #"a\b"#)
        XCTAssertEqual(LumenTableCellCodec.decode("&#92;"), "\\")
        XCTAssertEqual(LumenTableCellCodec.decode("**bold** `x` نص 🌿"), "**bold** `x` نص 🌿")
        XCTAssertTrue(LumenTableCellCodec.looksNumeric("42.5 %"))
        XCTAssertTrue(LumenTableCellCodec.looksNumeric("500"))
        XCTAssertFalse(LumenTableCellCodec.looksNumeric("Carnot"))
    }

    #if canImport(InksteadCore)
    func testLiveTablesRenderOnlyWithLumenFlagAndPatchCellsThroughCore() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: folder.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: folder.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let entry = try library.createNote(in: "", title: "Tables")
        let note = try library.openNote(entry.path)
        let original = "Intro 🌱\n\n| Name | Value |\n| :-- | --: |\n| Carnot | 0.40 |\n\n> | A | B |\n> |---|---|\n> | 1 | 2 |\n\nAfter"
        try note.setText(original)
        try note.save()

        let tables = KnowledgeCore.markdownTables(original)
        XCTAssertEqual(tables.count, 2)
        XCTAssertTrue(tables[0].safeToDraw)
        XCTAssertFalse(tables[1].safeToDraw, "nested table stays in source mode")
        XCTAssertEqual(tables[0].alignments, [.left, .right])

        let model = try MarkdownEditorModel(library: library, path: entry.path)
        let tableBlocks = model.blocks.filter { $0.kind == .table }
        XCTAssertEqual(tableBlocks.count, 1, "only safe tables merge as overlay blocks")

        let block = try XCTUnwrap(tableBlocks.first)
        XCTAssertFalse(RichBlockStyler.usesOverlay(block, settings: RichBlockSettings(renderTables: false)),
                       "flag off leaves tables as classic text")
        XCTAssertTrue(RichBlockStyler.usesOverlay(block, settings: RichBlockSettings(renderTables: true)))

        let cell = try XCTUnwrap(block.table?.rows[1].cells[1])
        let edit = try XCTUnwrap(KnowledgeCore.markdownCellPatch(model.text, start: cell.start, end: cell.end, value: "0.22|max\nline"))
        model.applyCoreEdit(edit)
        XCTAssertTrue(model.text.contains(#"| Carnot | 0.22\|max&#10;line |"#))
        XCTAssertTrue(model.text.hasPrefix("Intro 🌱\n\n| Name | Value |"))
        XCTAssertTrue(model.text.hasSuffix("\n\nAfter"))

        model.undo()
        XCTAssertEqual(model.text, original)
        model.redo()
        XCTAssertTrue(model.text.contains(#"0.22\|max&#10;line"#))
    }
    #endif

    func testItsStringsAreInEnglishDutchAndArabic() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Inkstead/Lumen/Markdown/LumenMarkdown.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertFalse(strings.isEmpty)
        for (key, entry) in strings {
            let localizations = try XCTUnwrap(entry["localizations"] as? [String: Any], key)
            XCTAssertEqual(Set(localizations.keys), ["en", "nl", "ar"], key)
        }
    }
}
