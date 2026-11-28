// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  HandwritingHeading, InkNotebook, InkPoint, NotebookSummary, PagePaper, PageSummary, StrokeStyle, StrokeView
} from 'libinkstead_ohos.so';
import { OutlineItem } from '../main/ets/canvas/CanvasApi';
import { StubLibrary } from '../main/ets/core/StubCore';
import { PagePaint } from '../main/ets/editor/DarkPages';
import { chosenInOrder, groupPages } from '../main/ets/editor/EditorFlow2';
import { LONGEST_PAUSE, ReplayItem, StrokeReplayTimeline, writtenMs } from '../main/ets/editor/StrokeReplay';
import { EditorController } from '../main/ets/editor/EditorController';
import {
  arkColor,
  DARK_LINE,
  isDarkPaper,
  normalizedPaperColor,
  paintOnPaper,
  paperColorName,
  paperSize,
  withHandwriting
} from '../main/ets/editor/Paper';

const PEN: StrokeStyle = { tool: 'ballpoint', color: '#1A1A1AFF', width: 2 };

function line(y: number): InkPoint[] {
  const pts: InkPoint[] = [];
  for (let i = 0; i < 10; i++) {
    pts.push({ x: 100 + i * 10, y: y, pressure: 0.5, altitude: Math.PI / 2, azimuth: 0, tMs: i * 8 });
  }
  return pts;
}

function paper(template: string, size: string, orientation: string, color: string): PagePaper {
  const p: PagePaper = { template: template, size: size, orientation: orientation, color: color };
  return p;
}

function heading(pageId: string, y: number, title: string, level: number): HandwritingHeading {
  const h: HandwritingHeading = { pageId: pageId, pageIndex: 0, y: y, title: title, level: level };
  return h;
}

function notebook(): InkNotebook {
  const library = new StubLibrary();
  return library.openNotebook(library.createNotebook('Physics lab').id);
}

/** Paper options, notebook settings and headings found in the handwriting (flow 2). */
export default function paperTest() {
  describe('PaperColors', () => {
    it('followTheCoresTable', 0, () => {
      expect(normalizedPaperColor('white')).assertEqual('');
      expect(normalizedPaperColor('Cream')).assertEqual('#FBF6EAFF');
      expect(normalizedPaperColor('#eef1f1')).assertEqual('#EEF1F1FF');
      expect(normalizedPaperColor('#12345')).assertEqual('');
      expect(paperColorName('#1E2526FF')).assertEqual('dark');
      expect(paperColorName('')).assertEqual('white');
      expect(isDarkPaper('dark')).assertTrue();
      expect(isDarkPaper('cream')).assertFalse();
      expect(arkColor('#FBF6EAFF')).assertEqual('#FFFBF6EA');
      expect(paperSize(paper('lined', 'Letter', 'landscape', ''))[0]).assertEqual(792);
      expect(paperSize(paper('lined', 'endless-v', 'landscape', ''))[0]).assertEqual(595.28);
    });

    it('paintThePage', 0, () => {
      const light = new PagePaint('#FFFFFF', '#DCE6E8', '#00000014', false);
      expect(paintOnPaper(light, '').page).assertEqual('#FFFFFF');
      expect(paintOnPaper(light, 'cream').page).assertEqual('#FFFBF6EA');
      expect(paintOnPaper(light, 'cream').templateLine).assertEqual('#DCE6E8');
      const dark = paintOnPaper(light, 'dark');
      expect(dark.page).assertEqual('#FF1E2526');
      expect(dark.templateLine).assertEqual(DARK_LINE);
      // A tinted page in the dark theme keeps its color for light paper.
      const tinted = new PagePaint('#25292A', '#434A4E', '#FFFFFF14', true);
      expect(paintOnPaper(tinted, 'cream').page).assertEqual('#25292A');
    });
  });

  describe('StubPaper', () => {
    it('addsAPageWithColorSizeAndOrientation', 0, () => {
      const book = notebook();
      const added = book.addPageWith(1, paper('dotted', 'Letter', 'landscape', 'cream'));
      expect(added.width).assertEqual(792);
      expect(added.height).assertEqual(612);
      const p = book.pagePaper(added.id);
      expect(p.color).assertEqual('#FBF6EAFF');
      expect(p.template).assertEqual('dotted');
      expect(book.pagePapers().length).assertEqual(2);
      let threw = false;
      try {
        book.addPageWith(0, paper('lined', 'B5', 'portrait', ''));
      } catch (e) {
        threw = true;
      }
      expect(threw).assertTrue();
    });

    it('newPagesTakeThePageBeforeUnlessTheNotebookHasAPaper', 0, () => {
      const book = notebook();
      const first = book.pages()[0].id;
      book.setPagePaper(first, 'grid', 'gray');
      expect(book.newPagePaper(1).template).assertEqual('grid');
      expect(book.newPagePaper(1).color).assertEqual('#EEF1F1FF');
      book.setPageDefaults(paper('blank', 'A5', 'landscape', 'dark'));
      const d = book.pageDefaults();
      expect(d !== null && d.color === '#1E2526FF' && d.size === 'A5').assertTrue();
      expect(book.newPagePaper(1).template).assertEqual('blank');
      book.setPageDefaults(null);
      expect(book.pageDefaults() === null).assertTrue();
    });

    it('keepsTheDirection', 0, () => {
      const book = notebook();
      expect(book.direction()).assertEqual('ltr');
      book.setDirection('rtl');
      expect(book.direction()).assertEqual('rtl');
    });

    it('growsAnEndlessPageAndTrimsIt', 0, () => {
      const book = notebook();
      const added = book.addPageWith(1, paper('lined', 'endless-v', 'portrait', ''));
      expect(book.fitEndlessPage(added.id, false) === null).assertTrue();
      const page = book.openPage(added.id);
      page.addStroke(PEN, line(800));
      const grown = book.fitEndlessPage(added.id, false);
      expect(grown !== null && Math.abs(grown.height - (841.89 + 841.89 / 2)) < 0.01).assertTrue();
      page.undo();
      const trimmed = book.fitEndlessPage(added.id, true);
      expect(trimmed !== null && Math.abs(trimmed.height - 841.89) < 0.01).assertTrue();
      expect(book.fitEndlessPage(book.pages()[0].id, true) === null).assertTrue();
    });
  });

  describe('HandwritingHeadings', () => {
    it('groupThePagesWithoutAnOutline', 0, () => {
      const pages: PageSummary[] = [];
      for (let i = 0; i < 3; i++) {
        pages.push({ id: `p${i}`, index: i, template: 'lined', width: 595.28, height: 841.89, bookmarked: false, modifiedMs: i, kind: 'paper', locked: false });
      }
      const found = [heading('p0', 60, 'Lab 3: springs', 0), heading('p0', 200, 'Results', 1),
        heading('p2', 60, 'Lab 4: the pendulum', 0)];
      const groups = groupPages(pages, withHandwriting([], found));
      expect(groups.length).assertEqual(2);
      expect(groups[0].title).assertEqual('Lab 3: springs');
      expect(groups[0].indices.length).assertEqual(2);
      expect(groups[1].title).assertEqual('Lab 4: the pendulum');
      const own: OutlineItem[] = [{ id: 'u-1', title: 'Chapter', pageId: 'p1', y: 0, parent: '', order: 'a0', pageDeleted: false }];
      expect(withHandwriting(own, found)[0].id).assertEqual('u-1');
    });

    it('backSavesAVersionOnlyAfterAChange', 0, () => {
      // Ali's iPad beta notes (2026-11-27): Back waits only when there's something to save.
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      const id = library.createNotebook('Lab').id;
      expect(controller.open(id)).assertTrue();
      expect(controller.changedSinceOpen).assertFalse();
      controller.openPageAt(0);
      expect(controller.changedSinceOpen).assertFalse();
      controller.close();
      expect(controller.open(id)).assertTrue();
      expect(controller.addStroke(PEN, line(100)) === undefined).assertFalse();
      expect(controller.changedSinceOpen).assertTrue();
      controller.close();
      expect(controller.changedSinceOpen).assertFalse();
      expect(controller.open(id)).assertTrue();
      controller.addPageWith(1, paper('grid', 'A4', 'portrait', 'cream'), true);
      expect(controller.changedSinceOpen).assertTrue();
    });

    it('comeFromTheNotebook', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      controller.addPageWith(1, paper('grid', 'A4', 'portrait', 'cream'), true);
      expect(controller.pages.length).assertEqual(2);
      expect(controller.paperOf(controller.pages[1].id).color).assertEqual('#FBF6EAFF');
      const d = controller.pageDefaults();
      expect(d !== null && d.template === 'grid').assertTrue();
      controller.setRightToLeft(true);
      expect(controller.direction).assertEqual('rtl');
      controller.refreshHeadings();
      expect(controller.headings.length).assertEqual(0);
    });

    // #274, PAG-08: a deleted page waits in Deleted pages and comes back in its old place.
    it('deletedPagesComeBackInTheirPlace', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      controller.addPageWith(1, paper('grid', 'A4', 'portrait', 'cream'), true);
      controller.addPageWith(2, paper('dotted', 'A4', 'portrait', 'cream'), true);
      const middle = controller.pages[1].id;
      controller.deletePage(middle);
      expect(controller.pages.length).assertEqual(2);
      expect(controller.deletedPages.length).assertEqual(1);
      expect(controller.deletedPages[0].page.id).assertEqual(middle);
      expect(controller.deletedPages[0].page.index).assertEqual(1);
      expect(controller.deletedPages[0].daysLeft).assertEqual(30);
      controller.restorePage(middle);
      expect(controller.pages.length).assertEqual(3);
      expect(controller.pages[1].id).assertEqual(middle);
      expect(controller.pages[controller.pageIndex].id).assertEqual(middle);
      expect(controller.deletedPages.length).assertEqual(0);
    });

    // #278, PAG-08: the overview's Duplicate, Bookmark and Delete act on the chosen pages.
    it('overviewActsOnTheChosenPages', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      controller.addPageWith(1, paper('grid', 'A4', 'portrait', 'cream'), true);
      controller.addPageWith(2, paper('dotted', 'A4', 'portrait', 'cream'), true);
      const ids = controller.pages.map((p: PageSummary) => p.id);
      expect(chosenInOrder(controller.pages, [ids[2], ids[0]]).join()).assertEqual([ids[0], ids[2]].join());
      controller.duplicatePages([ids[0], ids[1]]);
      expect(controller.pages.length).assertEqual(5);
      controller.setBookmarks([ids[0], ids[2]], true);
      expect(controller.pages.filter((p: PageSummary) => p.bookmarked).length).assertEqual(2);
      const copies = [controller.pages[1].id, controller.pages[3].id];
      controller.deletePages(copies);
      expect(controller.pages.map((p: PageSummary) => p.id).join()).assertEqual(ids.join());
      expect(controller.deletedPages.length).assertEqual(2);
    });

    // #278, `e2-replay`: written order from the ULID time, short pauses, the dot along the stroke.
    it('replayStrokesInWrittenOrder', 0, () => {
      expect(writtenMs('s-01ARZ3NDEKTSV4RRFFQ69G5FAV')).assertEqual(1469922850259);
      expect(writtenMs('s-1')).assertEqual(-1);
      const style: StrokeStyle = { tool: 'ballpoint', color: '#000000FF', width: 2 };
      const make = (id: string, x: number): StrokeView => ({
        id: id, style: style, bbox: { x: x, y: 0, width: 100, height: 2 },
        outline: [x, 0, x + 100, 0, x + 100, 2, x, 2], opacity: 1, layer: '', z: '', fillOutline: []
      });
      const first = make('s-01ARZ3NDEKTSV4RRFFQ69G5FAV', 0);
      const later = make('s-01ARZ3NQ73TSV4RRFFQ69G5FAV', 200);
      const t = new StrokeReplayTimeline([later, first]);
      expect(t.items.map((i: ReplayItem) => i.id).join()).assertEqual([first.id, later.id].join());
      expect(t.items[1].start - t.items[0].end).assertClose(LONGEST_PAUSE, 1e-9);
      expect(t.hidden(0).join()).assertEqual(later.id);
      expect(t.hidden(t.total()).length).assertEqual(0);
      expect(t.dot(t.items[0].end)[0]).assertEqual(100);
    });

    // #287, PAG-08: Move to sends pages to the end of another notebook; Undo brings them back.
    it('moveToAnotherNotebook', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      const other = library.createNotebook('Lab reports');
      expect(controller.open(library.createNotebook('Lab').id)).assertTrue();
      controller.addPageWith(1, paper('grid', 'A4', 'portrait', 'cream'), true);
      const moving = controller.pages[1].id;
      expect(controller.otherNotebooks().map((n: NotebookSummary) => n.id).indexOf(other.id) >= 0).assertTrue();
      expect(controller.movePages([moving], other.id)).assertTrue();
      expect(controller.pages.length).assertEqual(1);
      expect(controller.deletedPages.length).assertEqual(1);
      expect(library.openNotebook(other.id).pages().length).assertEqual(2);
      const copies = library.openNotebook(other.id).pages().slice(1).map((p: PageSummary) => p.id);
      library.undoMovePages(controller.notebookId, [moving], other.id, copies);
      expect(library.openNotebook(other.id).pages().length).assertEqual(1);
      expect(library.openNotebook(controller.notebookId).pages().length).assertEqual(2);
    });

    it('restoringTheLastPageDropsItsEmptyStandIn', 0, () => {
      const library = new StubLibrary();
      const controller = new EditorController(library, '/data/storage/el2/base/cache');
      expect(controller.open(library.createNotebook('One').id)).assertTrue();
      const only = controller.pages[0].id;
      controller.deletePage(only);
      expect(controller.pages.length).assertEqual(1);
      expect(controller.pages[0].id === only).assertFalse();
      controller.restorePage(only);
      expect(controller.pages.length).assertEqual(1);
      expect(controller.pages[0].id).assertEqual(only);
    });
  });
}
