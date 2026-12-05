// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { DocBookmark, DocHit, DocRect, DocSize, FormField, Highlight, LibraryItem, OutlineEntry, SortOrder, TextRun } from 'libinkstead_ohos.so';
import { StubLibrary } from '../main/ets/core/StubCore';
import {
  clampZoom,
  closeDocument,
  currentOutlineIndex,
  decodeScriptResult,
  docKindOfPath,
  excerptNoteTitle,
  excerptScale,
  exportName,
  freshHighlight,
  commentChanged,
  commentConflict,
  fromCorePage,
  hasChildren,
  highlightFill,
  isDocPath,
  normalizeWebUrl,
  paletteIndex,
  parsePageInput,
  pdfStartPage,
  readingPageOf,
  recordReadingPage,
  PendingComments,
  resolveHighlightEdit,
  saveHighlightEdit,
  withNote,
  toCorePage,
  visibleOutline,
  webImportFailureOf,
  webPdfFileName,
  webSavedStamp,
  withoutDocSiblings
} from '../main/ets/document/DocModel';
import { charAt, cleanQuote, findInRuns, foldForSearch, select, TextPos, wordAt } from '../main/ets/document/PdfText';
import {
  BIDI_CSS,
  bookProgression,
  cfiFor,
  cfiInner,
  cfiSpineIndex,
  chapterForProgression,
  injectReader,
  locatorJson,
  makeLocator,
  parseLocator,
  parseOpf,
  minutesLeft,
  parseReaderSettings,
  positionNumber,
  positionStarts,
  ReadiumLocator,
  readiumStyle,
  readerThemeColors,
  ReaderSettings,
  resolveHref,
  resolveReaderTheme,
  settingsJson,
  rootfilePath,
  spineIndexOf
} from '../main/ets/document/EpubBook';
import { PdfLayout } from '../main/ets/document/PdfLayout';
import { contrastOf } from '../main/ets/editor/DarkPages';

const BY_NAME: SortOrder = { field: 'name', ascending: true, foldersFirst: true };

function names(items: LibraryItem[]): string {
  return items.map((i: LibraryItem) => i.name).join(',');
}

/** The stub hands bytes over as a Uint8Array, like napi-ohos. */
function utf8(view: Uint8Array): string {
  let out = '';
  for (let i = 0; i < view.length; i++) {
    out += String.fromCharCode(view[i]);
  }
  return out;
}

function line(text: string, x: number, y: number): TextRun {
  const rects: DocRect[] = [];
  for (let i = 0; i < text.length; i++) {
    rects.push({ x: x + i * 6, y: y, width: 6, height: 12 });
  }
  return { text: text, rects: rects };
}

export default function documentTest() {
  describe('DocModel', () => {
    it('namesPrintedWebPages', 0, () => {
      expect(webPdfFileName('On clocks: a history', 'https://example.com/a')).assertEqual('On clocks- a history.pdf');
      expect(webPdfFileName('  ', 'https://example.com/a/b?c')).assertEqual('example.com.pdf');
      expect(webPdfFileName('Report.pdf', 'https://x.org')).assertEqual('Report.pdf');
      expect(webPdfFileName('', '')).assertEqual('Web page.pdf');
      expect(webPdfFileName('ساعات', 'https://x.org')).assertEqual('ساعات.pdf');
      expect(webSavedStamp(Date.UTC(2026, 9, 27, 10, 0, 0, 250))).assertEqual('2026-10-27T10:00:00Z');
    });

    it('readsWebImportResults', 0, () => {
      expect(decodeScriptResult('"<html></html>"')).assertEqual('<html></html>');
      expect(decodeScriptResult('42')).assertEqual('42');
      expect(decodeScriptResult('null')).assertEqual('');
      expect(decodeScriptResult(undefined)).assertEqual('');
      expect(decodeScriptResult('<html>')).assertEqual('<html>');
      expect(webImportFailureOf('invalid argument: the page has no readable text')).assertEqual('empty');
      expect(webImportFailureOf('disk full')).assertEqual('save');
    });

    it('recognizesDocuments', 0, () => {
      expect(docKindOfPath('Papers/Cell.PDF')).assertEqual('pdf');
      expect(docKindOfPath('Book.epub')).assertEqual('epub');
      expect(isDocPath('Note.md')).assertFalse();
      expect(toCorePage(fromCorePage(4))).assertEqual(4);
    });

    it('namesExportsAndExcerpts', 0, () => {
      expect(exportName('Papers/Chapter3.pdf', true)).assertEqual('Chapter3 (annotated).pdf');
      expect(exportName('Chapter3.pdf', false)).assertEqual('Chapter3 (annotations).pdf');
      expect(excerptNoteTitle('Papers/Chapter3.pdf')).assertEqual('Excerpts - Chapter3');
    });

    it('excerptsAt300DpiCapped', 0, () => {
      const small: DocRect = { x: 0, y: 0, width: 72, height: 72 };
      expect(Math.abs(excerptScale(small) - 300 / 72) < 0.001).assertTrue();
      const big: DocRect = { x: 0, y: 0, width: 1200, height: 100 };
      expect(Math.round(excerptScale(big) * 1200)).assertEqual(2400);
    });

    it('parsesPagesAndZoom', 0, () => {
      expect(parsePageInput(' 3 ', 10)).assertEqual(2);
      expect(parsePageInput('0', 10)).assertEqual(-1);
      expect(parsePageInput('11', 10)).assertEqual(-1);
      expect(clampZoom(100)).assertEqual(8);
      expect(clampZoom(0.01)).assertEqual(0.25);
    });

    it('walksTheOutline', 0, () => {
      const entries: OutlineEntry[] = [
        { title: 'A', level: 0, page: 0, href: null },
        { title: 'A.1', level: 1, page: 2, href: null },
        { title: 'B', level: 0, page: 5, href: null }
      ];
      expect(hasChildren(entries, 0)).assertTrue();
      expect(hasChildren(entries, 1)).assertFalse();
      expect(visibleOutline(entries, new Set<number>()).join(',')).assertEqual('0,1,2');
      expect(visibleOutline(entries, new Set<number>([0])).join(',')).assertEqual('0,2');
      expect(currentOutlineIndex(entries, 3)).assertEqual(1);
      expect(currentOutlineIndex(entries, 9)).assertEqual(2);
    });

    it('mapsHighlightColors', 0, () => {
      expect(paletteIndex('#9be67aff')).assertEqual(1);
      expect(highlightFill('#FFE14DFF', 0.5).length).assertLarger(0);
    });

    it('normalizesWebAddresses', 0, () => {
      expect(normalizeWebUrl('example.com/a')).assertEqual('https://example.com/a');
      expect(normalizeWebUrl('http://example.com')).assertEqual('http://example.com');
      expect(normalizeWebUrl('localhost:8080/x')).assertEqual('');
      expect(normalizeWebUrl('intranet.local:8080/x')).assertEqual('https://intranet.local:8080/x');
      expect(normalizeWebUrl('javascript:alert(1)')).assertEqual('');
      expect(normalizeWebUrl('two words')).assertEqual('');
    });
  });

  describe('PdfText', () => {
    it('selectsWordsAndLines', 0, () => {
      const runs: TextRun[] = [line('Hello brave', 72, 100), line('new world.', 72, 120)];
      const pos = charAt(runs, 72 + 7 * 6 + 1, 105, 4);
      expect(pos === undefined).assertFalse();
      const word = wordAt(runs, pos as TextPos);
      expect(word === undefined ? '' : word.quote).assertEqual('brave');
      const sel = select(runs, new TextPos(1, 3), new TextPos(0, 6));
      expect(sel.quote).assertEqual('brave new');
      expect(sel.rects.length).assertEqual(2);
      expect(sel.rects[0].x).assertEqual(72 + 36);
    });

    it('findsWithoutCaseOrAccents', 0, () => {
      const runs: TextRun[] = [line('Café au lait', 0, 0), line('CAFE noir', 0, 20)];
      expect(findInRuns(runs, 'cafe', 10).length).assertEqual(2);
      expect(foldForSearch('Ünïcode').length).assertEqual(7);
      expect(cleanQuote('ﬁne  print')).assertEqual('fine print');
    });
  });

  describe('EpubBook', () => {
    it('readsContainerAndOpf', 0, () => {
      const container = '<container><rootfiles><rootfile full-path="OPS/book.opf" ' +
        'media-type="application/oebps-package+xml"/></rootfiles></container>';
      expect(rootfilePath(container)).assertEqual('OPS/book.opf');
      const opf = '<package><metadata><dc:title>Kitab</dc:title><dc:language>ar</dc:language>' +
        '<meta name="cover" content="img"/></metadata><manifest>' +
        '<item id="img" href="images/cover.jpg" media-type="image/jpeg"/>' +
        '<item id="c1" href="text/one.xhtml" media-type="application/xhtml+xml"/>' +
        '<item id="c2" href="text/two%20b.xhtml" media-type="application/xhtml+xml"/>' +
        '</manifest><spine><itemref idref="c1"/><itemref idref="c2" linear="no"/></spine></package>';
      const pkg = parseOpf(opf, 'OPS/book.opf');
      expect(pkg.title).assertEqual('Kitab');
      expect(pkg.rtl).assertTrue();
      expect(pkg.coverHref).assertEqual('OPS/images/cover.jpg');
      expect(pkg.spine.length).assertEqual(2);
      expect(pkg.spine[0].href).assertEqual('OPS/text/one.xhtml');
      expect(pkg.spine[1].linear).assertFalse();
      expect(spineIndexOf(pkg.spine, 'OPS/text/one.xhtml#note-3')).assertEqual(0);
      expect(resolveHref('OPS/text/', '../images/a.png')).assertEqual('OPS/images/a.png');
    });

    it('countsPositions', 0, () => {
      const starts = positionStarts([100, 3000, 0]);
      expect(starts.join(',')).assertEqual('0,1,4,5');
      expect(positionNumber(1, 0.5, starts)).assertEqual(3);
      expect(bookProgression(2, 0, starts)).assertEqual(0.8);
      const back = chapterForProgression(0.5, starts);
      expect(back[0]).assertEqual(1);
    });

    it('buildsAndSplitsCfis', 0, () => {
      const cfi = cfiFor(1, '/4/2/1:10');
      expect(cfi).assertEqual('epubcfi(/6/4!/4/2/1:10)');
      expect(cfiSpineIndex(cfi)).assertEqual(1);
      expect(cfiInner(cfi)).assertEqual('/4/2/1:10');
      expect(cfiSpineIndex('nonsense')).assertEqual(-1);
    });

    it('writesReadiumLocators', 0, () => {
      const json = locatorJson(makeLocator('OEBPS/ch1.xhtml', 0.25, 0.1, 12, 'the quote', 'before ', ' after'));
      expect(json).assertEqual('{"href":"OEBPS/ch1.xhtml","type":"application/xhtml+xml",' +
        '"locations":{"progression":0.25,"totalProgression":0.1,"position":12},' +
        '"text":{"highlight":"the quote","before":"before ","after":" after"}}');
      const noText = locatorJson(makeLocator('a.xhtml', 2, -1, 0, '', '', ''));
      expect(noText).assertEqual('{"href":"a.xhtml","type":"application/xhtml+xml","locations":{"progression":1}}');
    });

    it('readsReadiumLocatorsFromOtherApps', 0, () => {
      const l = parseLocator('{"href":"/OEBPS/text/ch2.xhtml","type":"application/xhtml+xml","title":"Two",' +
        '"locations":{"progression":0.4,"totalProgression":0.8,"position":31,"fragments":[]},' +
        '"text":{"highlight":"weaker near the equator","before":"slightly "}}');
      expect(l === undefined).assertFalse();
      const v = l as ReadiumLocator;
      expect(v.href).assertEqual('OEBPS/text/ch2.xhtml');
      expect(v.locations.progression).assertEqual(0.4);
      expect(v.locations.position).assertEqual(31);
      expect(v.text.after).assertEqual('');
      expect(v.text.before).assertEqual('slightly ');
      expect(parseLocator('epubcfi(/6/4!/4/2)') === undefined).assertTrue();
      expect(parseLocator('{"locations":{}}') === undefined).assertTrue();
    });

    it('injectsTheReaderAndDropsScripts', 0, () => {
      const html = '<?xml version="1.0"?><html><head><title>x</title><script>alert(1)</script></head>' +
        '<body><p>Hi</p></body></html>';
      const out = injectReader(html, ['/__inkstead/a.css'], '/__inkstead/reader.js');
      expect(out.indexOf('<?xml')).assertEqual(-1);
      expect(out.indexOf('alert(1)')).assertEqual(-1);
      expect(out.indexOf('href="/__inkstead/a.css"') > 0).assertTrue();
      expect(out.indexOf('reader.js"></script></head>') > 0).assertTrue();
    });

    it('turnsSettingsIntoReadiumVariables', 0, () => {
      const s = new ReaderSettings();
      s.fontScale = 1.4;
      s.theme = 'sepia';
      s.justify = true;
      const style = readiumStyle(s, true);
      expect(style.indexOf('--USER__fontSize: 140%') >= 0).assertTrue();
      expect(style.indexOf('--USER__colCount: 2') >= 0).assertTrue();
      expect(style.indexOf('--USER__textAlign: justify') >= 0).assertTrue();
      expect(style.indexOf('--USER__backgroundColor') >= 0).assertTrue();
      expect(style.indexOf('--USER__bodyHyphens: auto') >= 0).assertTrue();
      s.justify = false;
      s.hyphens = false;
      const plain = readiumStyle(s, true);
      expect(plain.indexOf('--USER__textAlign: start') >= 0).assertTrue();
      expect(plain.indexOf('--USER__bodyHyphens: none') >= 0).assertTrue();
    });

    it('keepsTheDisplayChoicesAndCountsTimeLeft', 0, () => {
      // Flow 4: justified and hyphenated unless the reader turned them off.
      expect(parseReaderSettings('{"version":2}').justify).assertTrue();
      expect(parseReaderSettings('{"justify":false,"hyphens":false}').hyphens).assertFalse();
      expect(parseReaderSettings('{"justify":false}').justify).assertFalse();
      // 175 positions left at three quarters of a minute each.
      expect(minutesLeft(166, 340)).assertEqual(131);
      expect(minutesLeft(400, 340)).assertEqual(0);
    });

    it('letsEachParagraphTakeItsOwnDirection', 0, () => {
      expect(BIDI_CSS.indexOf('p:not([dir])') >= 0).assertTrue();
      expect(BIDI_CSS.indexOf('li:not([dir])') >= 0).assertTrue();
      expect(BIDI_CSS.endsWith('{unicode-bidi:plaintext}')).assertTrue();
      // The root keeps the book's direction, so the RTL page progression stays.
      expect(BIDI_CSS.indexOf('html') < 0 && BIDI_CSS.indexOf('body') < 0).assertTrue();
      expect(BIDI_CSS.indexOf('direction') < 0).assertTrue();
      const out = injectReader('<html dir="rtl"><head></head><body><p>Hi.</p></body></html>',
        ['/__inkstead/readium-css/rtl/ReadiumCSS-after.css'], '/__inkstead/reader.js');
      const sheet = out.indexOf('ReadiumCSS-after.css');
      const bidi = out.indexOf(`<style>${BIDI_CSS}</style>`);
      expect(sheet > 0 && bidi > sheet).assertTrue();
      expect(out.indexOf('<html dir="rtl">') >= 0).assertTrue();
    });

    it('followsTheAppThemeUnlessPicked', 0, () => {
      expect(new ReaderSettings().theme).assertEqual('auto');
      // Light app: light pages.
      expect(resolveReaderTheme('auto', false, false)).assertEqual('light');
      expect(resolveReaderTheme('auto', false, true)).assertEqual('light');
      // Dark app: Paper (default) keeps white pages, Tinted turns them dark gray.
      expect(resolveReaderTheme('auto', true, false)).assertEqual('light');
      expect(resolveReaderTheme('auto', true, true)).assertEqual('tinted');
      // A theme the reader picked always wins.
      expect(resolveReaderTheme('sepia', true, true)).assertEqual('sepia');
      expect(resolveReaderTheme('light', true, true)).assertEqual('light');
      expect(resolveReaderTheme('black', false, false)).assertEqual('black');
      expect(resolveReaderTheme('bogus', true, true)).assertEqual('tinted');
    });

    it('paintsTintedPagesFromTheTokens', 0, () => {
      const c = readerThemeColors('tinted');
      expect(c.background).assertEqual('#25292a');
      expect(contrastOf(c.text, c.background) >= 7).assertTrue();
      const s = new ReaderSettings();
      const tinted = readiumStyle(s, false, 'tinted');
      expect(tinted.indexOf('--USER__backgroundColor: #25292a') >= 0).assertTrue();
      expect(tinted.indexOf(`--USER__textColor: ${c.text}`) >= 0).assertTrue();
      // Paper, and 'auto' that was not resolved: white pages, no color variables.
      expect(readiumStyle(s, false, 'light').indexOf('--USER__backgroundColor') < 0).assertTrue();
      expect(readiumStyle(s, false).indexOf('--USER__backgroundColor') < 0).assertTrue();
      const json = JSON.parse(settingsJson(s, false, 'tinted')) as Record<string, Object>;
      expect(json['background'] as string).assertEqual('#25292a');
    });

    it('readsStoredReaderThemes', 0, () => {
      expect(parseReaderSettings(undefined).theme).assertEqual('auto');
      expect(parseReaderSettings('').theme).assertEqual('auto');
      // Before version 2 every save wrote 'light' as the default: not a choice.
      expect(parseReaderSettings('{"theme":"light","fontScale":1.2}').theme).assertEqual('auto');
      expect(parseReaderSettings('{"theme":"light","fontScale":1.2}').fontScale).assertEqual(1.2);
      expect(parseReaderSettings('{"theme":"sepia"}').theme).assertEqual('sepia');
      expect(parseReaderSettings('{"theme":"light","version":2}').theme).assertEqual('light');
      expect(parseReaderSettings('{"theme":"auto","version":2}').theme).assertEqual('auto');
      expect(parseReaderSettings('{"theme":"neon","version":2}').theme).assertEqual('auto');
      const saved = new ReaderSettings();
      saved.theme = 'light';
      expect(parseReaderSettings(JSON.stringify(saved)).theme).assertEqual('light');
      expect(parseReaderSettings('not json').theme).assertEqual('auto');
    });
  });

  describe('PdfLayout', () => {
    it('stacksPagesWithMargins', 0, () => {
      const layout = new PdfLayout();
      const sizes: DocSize[] = [{ width: 600, height: 800 }, { width: 600, height: 800 }, { width: 400, height: 300 }];
      layout.setPages(sizes, [0, 240, 0]);
      expect(layout.width).assertEqual(840);
      layout.setView(864, 1500);
      expect(layout.fitScale()).assertEqual(1);
      expect(layout.boxes[1].y).assertEqual(824);
      expect(layout.boxes[1].x).assertEqual(0);
      expect(layout.visiblePages().join(',')).assertEqual('0,1');
      layout.scrollToPage(2, 0);
      expect(layout.visiblePages().indexOf(2) >= 0).assertTrue();
      expect(layout.currentPage()).assertLarger(0);
    });

    it('zoomsAroundAPoint', 0, () => {
      const layout = new PdfLayout();
      const sizes: DocSize[] = [{ width: 600, height: 800 }, { width: 600, height: 800 }];
      layout.setPages(sizes, [0, 0]);
      layout.setView(624, 800);
      const before = layout.toLayoutX(300);
      const beforeY = layout.toLayoutY(400);
      layout.zoomAround(2, 300, 400);
      expect(Math.abs(layout.toLayoutX(300) - before) < 0.001).assertTrue();
      expect(Math.abs(layout.toLayoutY(400) - beforeY) < 0.001).assertTrue();
      const hit = layout.hit(300, 400, 0);
      expect(hit === undefined ? -1 : hit.page).assertEqual(0);
    });
  });

  describe('StubDocuments', () => {
    it('hidesDocumentSiblingsInTheList', 0, () => {
      const lib = StubLibrary.withSamples();
      lib.createNote('', 'Cell biology.pdf');
      lib.createFolder('', 'Cell biology.pdf.ink');
      lib.createNote('', 'Loose.pdf');
      const shown = names(withoutDocSiblings(lib.listFolder('', BY_NAME)));
      expect(shown.indexOf('Cell biology.pdf.ink') < 0).assertTrue();
      expect(shown.indexOf('Cell biology.pdf') >= 0).assertTrue();
      // A Markdown note whose PDF is not there stays visible.
      expect(shown.indexOf('Loose.pdf') >= 0).assertTrue();
    });

    it('opensTheSamplePdf', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      expect(`${doc.kind()}`).assertEqual('pdf');
      expect(doc.pageCount()).assertEqual(3);
      expect(doc.outline().length).assertEqual(4);
      expect(doc.pageText(0).length).assertLarger(0);
      const hits: DocHit[] = doc.search('cell', 10);
      expect(hits.length).assertLarger(1);
      expect(hits[0].snippet.indexOf('\u0002') >= 0).assertTrue();
      let threw = false;
      try {
        doc.renderPage(0, 1);
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
    });

    it('pdfHighlightSnapshotsKeepTheirOwnNoteAndGeometry', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('Cell biology.pdf');
      const rects: DocRect[] = [{ x: 72, y: 96, width: 100, height: 14 }];
      const added = doc.addHighlight(0, rects, null, 'The cell', '#FFE14DFF', 'First');
      const listed = doc.highlights()[0];
      doc.updateHighlight(added.id, '#7FD6A0FF', 'Newer');
      expect(added.note).assertEqual('First');
      expect(listed.note).assertEqual('First');
      expect(doc.highlights()[0].note).assertEqual('Newer');

      rects[0].x = 0;
      added.rects[0].x = 1;
      listed.rects[0].x = 2;
      expect(doc.highlights()[0].rects[0].x).assertEqual(72);
    });

    it('epubHighlightSnapshotsKeepTheirOwnNoteAndColor', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('A Short History of Timekeeping.epub');
      const added = doc.addHighlight(null, [], 'epubcfi(/6/2)', 'Time', '#FFE14DFF', 'First');
      const listed = doc.highlights()[0];
      expect(doc.updateHighlightIf(added.id, '', 'Newer', listed.note)).assertTrue();
      doc.updateHighlightColor(added.id, '#7FD6A0FF');
      expect(added.note).assertEqual('First');
      expect(listed.color).assertEqual('#FFE14DFF');
      expect(doc.highlights()[0].note).assertEqual('Newer');
      expect(doc.highlights()[0].color).assertEqual('#7FD6A0FF');
    });

    it('highlightEditKeepsANoteChangedOnAnotherDevice', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      const rects: DocRect[] = [{ x: 72, y: 96, width: 100, height: 14 }];
      const shown: Highlight = doc.addHighlight(0, rects, null, 'The cell', '#FFE14DFF', 'old note');
      // Another device changes the note while the popup is open; here only the color changes.
      doc.updateHighlight(shown.id, shown.color, 'note from the iPad');
      saveHighlightEdit(doc, shown, '#7FD6A0FF', shown.note);
      let now: Highlight = doc.highlights()[0];
      expect(now.note).assertEqual('note from the iPad');
      expect(now.color).assertEqual('#7FD6A0FF');
      // A note typed in the popup wins.
      saveHighlightEdit(doc, now, now.color, 'my note');
      now = doc.highlights()[0];
      expect(now.note).assertEqual('my note');
      // The popup opens with the note as it is now.
      doc.updateHighlight(shown.id, now.color, 'newer');
      expect(freshHighlight(doc, shown).note).assertEqual('newer');
    });

    it('aCommentTypedFromAnOlderNoteNeverReplacesANewerOne', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      const rects: DocRect[] = [{ x: 72, y: 96, width: 100, height: 14 }];
      const shown: Highlight = doc.addHighlight(0, rects, null, 'The cell', '#FFE14DFF', 'First');
      // Another device changes the note while the editor still shows "First".
      doc.updateHighlight(shown.id, shown.color, 'CANARY-TEXT newer');
      expect(saveHighlightEdit(doc, shown, shown.color, 'Typed here')).assertFalse();
      expect(doc.highlights()[0].note).assertEqual('CANARY-TEXT newer');
      // A color alone never sends the editor's older note.
      expect(saveHighlightEdit(doc, shown, '#7FD6A0FF', shown.note)).assertTrue();
      expect(doc.highlights()[0].note).assertEqual('CANARY-TEXT newer');
      expect(doc.highlights()[0].color).assertEqual('#7FD6A0FF');
    });

    it('typedCommentTextIsKeptUntilItsCommentOpensAgain', 0, () => {
      const shown: Highlight = { id: 'h', page: 0, rects: [], cfi: null, quote: 'q', color: '#A', note: 'n',
        createdMs: 0 };
      expect(commentChanged(shown, '#A', 'n')).assertFalse();
      expect(commentChanged(shown, '#A', 'typed')).assertTrue();
      expect(commentChanged(shown, '#B', 'n')).assertTrue();
      expect(commentChanged(undefined, '#A', 'typed')).assertFalse();
      PendingComments.keep('Books/A.pdf', 'h', 'typed', 'n');
      expect(PendingComments.take('Books/B.pdf', 'h')).assertUndefined();
      const kept = PendingComments.take('Books/A.pdf', 'h');
      expect(kept?.text).assertEqual('typed');
      expect(kept?.basedOn).assertEqual('n');
      expect(PendingComments.take('Books/A.pdf', 'h')).assertUndefined();
    });

    it('keptTextFromAnOlderNoteOnlyReplacesTheNewerOneWhenThePersonChooses', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      const rects: DocRect[] = [{ x: 72, y: 96, width: 100, height: 14 }];
      const h: Highlight = doc.addHighlight(0, rects, null, 'The cell', '#FFE14DFF', 'First');
      // Typed from "First", couldn't be saved, and kept.
      PendingComments.keep('Cell biology.pdf', h.id, 'Typed here', 'First');
      // Meanwhile another device changed the note.
      doc.updateHighlight(h.id, h.color, 'CANARY-TEXT newer');
      const fresh: Highlight = doc.highlights()[0];
      // Opening it again: the text comes back on its own base, and the editor knows the newer note.
      const kept = PendingComments.take('Cell biology.pdf', h.id);
      expect(kept === undefined).assertFalse();
      const newer = commentConflict(kept?.basedOn ?? '', fresh.note);
      expect(newer).assertEqual('CANARY-TEXT newer');
      const editing = withNote(fresh, kept?.basedOn ?? '');
      // Done writes nothing over the newer note.
      expect(saveHighlightEdit(doc, editing, editing.color, kept?.text ?? '')).assertFalse();
      expect(doc.highlights()[0].note).assertEqual('CANARY-TEXT newer');
      // "Replace it with mine" writes over exactly the note that was shown.
      expect(saveHighlightEdit(doc, withNote(editing, newer ?? ''), editing.color, kept?.text ?? '')).assertTrue();
      expect(doc.highlights()[0].note).assertEqual('Typed here');
      // Without a change in between, there's nothing to ask.
      expect(commentConflict('Typed here', 'Typed here')).assertUndefined();
    });

    it('resolvesHighlightEditsPerField', 0, () => {
      const shown: Highlight = { id: 'h', page: 0, rects: [], cfi: null, quote: 'q', color: '#A', note: 'n',
        createdMs: 0 };
      const current: Highlight = { id: 'h', page: 0, rects: [], cfi: null, quote: 'q', color: '#B', note: 'remote',
        createdMs: 0 };
      expect(resolveHighlightEdit(shown, current, '#C', 'n').join('|')).assertEqual('#C|remote');
      expect(resolveHighlightEdit(shown, current, '#A', 'mine').join('|')).assertEqual('#B|mine');
      expect(resolveHighlightEdit(shown, undefined, '#A', 'n').join('|')).assertEqual('#A|n');
    });

    it('keepsHighlightsAndMargins', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      const rects: DocRect[] = [{ x: 72, y: 96, width: 100, height: 14 }];
      const h: Highlight = doc.addHighlight(0, rects, null, 'The cell', '#FFE14DFF', '');
      doc.updateHighlight(h.id, '#9BE67AFF', 'Key idea');
      expect(doc.highlights()[0].note).assertEqual('Key idea');
      doc.deleteHighlight(h.id);
      expect(doc.highlights().length).assertEqual(0);
      doc.setMargin(1, 240);
      expect(doc.margin(1)).assertEqual(240);
      // The same document comes back while the library lives.
      expect(lib.openDocument('Cell biology.pdf').margin(1)).assertEqual(240);
    });

    it('fillsFormFields', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('Cell biology.pdf');
      const fields: FormField[] = doc.formFields(1);
      expect(fields.length).assertLarger(2);
      const name = fields.find((f: FormField) => `${f.kind}` === 'text');
      expect(name === undefined).assertFalse();
      doc.setFormValue((name as FormField).id, 'Ada');
      const again = doc.formFields(1).find((f: FormField) => f.id === (name as FormField).id);
      expect(again === undefined ? '' : again.value).assertEqual('Ada');
      const radios = doc.formFields(1).filter((f: FormField) => `${f.kind}` === 'radio');
      doc.setFormValue(radios[0].id, 'M');
      // Radios that share a name share the value.
      expect(doc.formFields(1).filter((f: FormField) => `${f.kind}` === 'radio' && f.value === 'M').length)
        .assertEqual(radios.length);
    });

    it('servesTheSampleBook', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('A Short History of Timekeeping.epub');
      expect(`${doc.kind()}`).assertEqual('epub');
      const container = utf8(doc.epubResource('META-INF/container.xml'));
      const opfPath = rootfilePath(container);
      const pkg = parseOpf(utf8((doc.epubResource(opfPath))), opfPath);
      expect(pkg.spine.length).assertEqual(2);
      expect(utf8((doc.epubResource(pkg.spine[0].href))).indexOf('pendulum') > 0).assertTrue();
      expect(doc.search('Huygens', 5).length).assertEqual(1);
      const json = locatorJson(makeLocator(pkg.spine[1].href, 0.5, 0.7, 3, 'Gravity', '', ''));
      doc.setEpubPosition({ href: pkg.spine[1].href, cfi: json, progression: 0.7 });
      const loc = doc.epubPosition();
      const back = parseLocator(loc === undefined || loc === null ? '' : loc.cfi);
      expect(back === undefined ? '' : back.href).assertEqual('OEBPS/text/ch2.xhtml');
    });

    it('importsAWebPageAsPdf', 0, () => {
      const lib = new StubLibrary();
      const item = lib.importWebPage('https://example.com/a', '<html><head><title>On clocks</title></head></html>', '');
      expect(item.name).assertEqual('On clocks.pdf');
      expect(isDocPath(item.path)).assertTrue();
      // The core route records where the page came from.
      const meta = lib.documentMeta(item.path);
      expect(meta?.get('source-url')).assertEqual('https://example.com/a');
      expect(/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$/.test(meta?.get('saved') ?? '')).assertTrue();
      // The result opens in the reader.
      expect(`${lib.openDocument(item.path).kind()}`).assertEqual('pdf');
    });

    it('writesDocumentMeta', 0, () => {
      const lib = StubLibrary.withSamples();
      lib.setDocumentMeta('Cell biology.pdf', ['source-url', 'saved', 'colour'],
        ['https://example.com/cells', '2026-10-27T10:00:00Z', 'red']);
      const meta = lib.documentMeta('Cell biology.pdf');
      expect(meta?.get('source-url')).assertEqual('https://example.com/cells');
      expect(meta?.has('colour')).assertFalse();
      // A later call replaces only the values it names.
      lib.setDocumentMeta('Cell biology.pdf', ['saved'], ['2026-10-28T09:00:00Z']);
      expect(lib.documentMeta('Cell biology.pdf')?.get('saved')).assertEqual('2026-10-28T09:00:00Z');
      expect(lib.documentMeta('Cell biology.pdf')?.get('source-url')).assertEqual('https://example.com/cells');
      let uneven = false;
      try {
        lib.setDocumentMeta('Cell biology.pdf', ['saved'], []);
      } catch (e) {
        uneven = true;
      }
      expect(uneven).assertTrue();
      let notDoc = false;
      try {
        lib.setDocumentMeta('Welcome.md', ['saved'], ['x']);
      } catch (e) {
        notDoc = true;
      }
      expect(notDoc).assertTrue();
    });

    it('keepsBookmarksAndTheReadingPage', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('Cell biology.pdf');
      expect(doc.path()).assertEqual('Cell biology.pdf');
      expect(doc.isRtl()).assertFalse();
      expect(doc.pageLabel(0)).assertEqual('1');
      const id = doc.addBookmark(1, null, 'A short form');
      expect(doc.bookmarks().map((b: DocBookmark) => b.title).join(',')).assertEqual('A short form');
      doc.removeBookmark(id);
      expect(doc.bookmarks().length).assertEqual(0);
      doc.setReadingPage(2);
      expect(doc.readingPage()).assertEqual(2);
      doc.addAnnotation('underline', 0, [], null, 'The cell is the smallest unit of life.', '#FFE14DFF', 'key');
      doc.setLanguage('nl');
      const md = doc.annotationsMarkdown();
      expect(md.indexOf('Aantekeningen') >= 0).assertTrue();
      expect(md.indexOf('smallest unit') >= 0).assertTrue();
      doc.close();
    });

    it('picksTheStartPage', 0, () => {
      // A #page link or jump wins, then another device's position, then the last page read.
      expect(pdfStartPage(1, 2, 0, 3)).assertEqual(1);
      expect(pdfStartPage(-1, 2, 1, 3)).assertEqual(2);
      expect(pdfStartPage(-1, -1, 1, 3)).assertEqual(1);
      expect(pdfStartPage(7, 9, 5, 3)).assertEqual(0);
      expect(pdfStartPage(-1, -1, -1, 0)).assertEqual(0);
    });

    it('keepsTheReadingPageAcrossClose', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('Cell biology.pdf');
      expect(readingPageOf(doc)).assertEqual(-1);
      recordReadingPage(doc, 2);
      closeDocument(doc);
      // Reopened, the PDF starts where it was left.
      const again = lib.openDocument('Cell biology.pdf');
      expect(readingPageOf(again)).assertEqual(2);
      expect(pdfStartPage(-1, -1, readingPageOf(again), again.pageCount())).assertEqual(2);
      recordReadingPage(again, -1);
      expect(readingPageOf(again)).assertEqual(2);
    });

    it('closesAnEpubWithItsPosition', 0, () => {
      const lib = StubLibrary.withSamples();
      const doc = lib.openDocument('A Short History of Timekeeping.epub');
      doc.setEpubPosition({ href: 'OEBPS/text/ch2.xhtml', cfi: '{}', progression: 0.6 });
      closeDocument(doc);
      const loc = lib.openDocument('A Short History of Timekeeping.epub').epubPosition();
      expect(loc === undefined || loc === null ? '' : loc.href).assertEqual('OEBPS/text/ch2.xhtml');
    });

    it('makesWebPageMarkdown', 0, () => {
      const md = new StubLibrary().webPageMarkdown('https://example.com/c',
        '<html><head><title>Clocks</title><style>p{}</style></head><body><p>Tick</p><p>Tock</p></body></html>');
      expect(md.startsWith('# Clocks')).assertTrue();
      expect(md.indexOf('Tick') > 0 && md.indexOf('Tock') > md.indexOf('Tick')).assertTrue();
      expect(md.indexOf('p{}')).assertEqual(-1);
    });

    it('keepsEpubHighlightsAsLocators', 0, () => {
      const doc = StubLibrary.withSamples().openDocument('A Short History of Timekeeping.epub');
      const json = locatorJson(makeLocator('OEBPS/text/ch1.xhtml', 0.3, 0.15, 0, 'Christiaan Huygens', 'when ', ' finished'));
      const h: Highlight = doc.addHighlight(null, [], json, 'Christiaan Huygens', '#FFE14DFF', '');
      const stored = parseLocator(doc.highlights()[0].cfi);
      expect(stored === undefined ? '' : stored.text.highlight).assertEqual('Christiaan Huygens');
      expect(h.quote).assertEqual('Christiaan Huygens');
    });

    it('appendsExcerptsToTheNote', 0, () => {
      const lib = StubLibrary.withSamples();
      const note = lib.createNote('', 'Excerpts - Cell biology');
      const doc = lib.openDocument('Cell biology.pdf');
      const rect: DocRect = { x: 0, y: 0, width: 10, height: 10 };
      expect(doc.excerpt(2, rect, new Uint8Array(0), note.path)).assertEqual(note.path);
      expect(lib.openNote(note.path).text().indexOf('Cell biology.pdf#page=3') >= 0).assertTrue();
    });
  });
}
