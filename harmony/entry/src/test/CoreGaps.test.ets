// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { Arrival, arrivalFor, decodeArrival, encodeArrival } from '../main/ets/tasks/ArrivedRules';
import { taskWordsOf, TaskWord, wordChanges } from '../main/ets/tasks/TaskCorrect';
import { isSampleJson } from '../main/ets/core/SampleNotebook';
import { StubEpubDocument, StubPdfDocument } from '../main/ets/core/StubDocument';
import {
  DEFAULT_HIGHLIGHT_HEX, insertedAfter, insertedLabel, isLineMark, MARK_STRIKETHROUGH, MARK_UNDERLINE, markColorFor,
  markKindOf, markLine, ReaderPageEntry, readerPageEntries, STRIKETHROUGH_HEX, UNDERLINE_HEX
} from '../main/ets/document/MarkKinds';
import {
  DeviceInfo, DocRect, Highlight, InkPage, MadeCard, OwnOutlineEntry, ReadingPage, Rect, StudyCard, SyncStatus, TaskItem
} from 'libinkstead_ohos.so';
import { lastChangeFrom, SyncView } from '../main/ets/core/SyncModel';
import { StubLibrary } from '../main/ets/core/StubCore';
import { Study } from '../main/ets/study/StudyCore';
import { addMadeHere, deckNameOf, MadeHereCard } from '../main/ets/study/NotebookCards';
import { onlyMade } from '../main/ets/study/ReviewModel';
import {
  marginPullAdds, marginPullFraction, marginPullOutcome, marginPullPercent
} from '../main/ets/document/ReaderFlow4b';

// The parts the core added in PR #137: the last change on the sync card, the flashcard star,
// a handwritten task's date and Correct, the Welcome notebook again, your own outline, inserted
// pages, underline and strikethrough.

function device(id: string, name: string, thisDevice: boolean): DeviceInfo {
  return { id: id, name: name, platform: 'android', lastSeenMs: 1, thisDevice: thisDevice };
}

function status(lastChangeDevice: string | null, lastChangeMs: number, state: string = 'online'): SyncView {
  const s: SyncStatus = {
    state: state as 'online', pending: 0, lastSyncedMs: 1000, deviceCount: 2,
    lastChangeDevice: lastChangeDevice, lastChangeMs: lastChangeMs
  };
  return SyncView.from(s);
}

function word(text: string, x: number, y: number = 100, strokes: string[] = []): TaskWord {
  const w = new TaskWord();
  w.text = text;
  w.rect = { x: x, y: y, width: 50, height: 20 };
  w.strokes = strokes.length > 0 ? strokes : [`s-${text}`];
  return w;
}

export default function coreGapsTest() {
  describe('CoreGaps', () => {
    it('namesTheOtherDeviceWhoseChangeArrivedLast', 0, () => {
      const devices = [device('me', 'MatePad', true), device('tab', 'Galaxy Tab', false), device('blank', ' ', false)];
      const found = lastChangeFrom(status('tab', 4000), devices);
      expect(found !== undefined && found.name === 'Galaxy Tab').assertTrue();
      expect(lastChangeFrom(status(null, 0), devices) === undefined).assertTrue();
      expect(lastChangeFrom(status('tab', 0), devices) === undefined).assertTrue();
      expect(lastChangeFrom(status('me', 4000), devices) === undefined).assertTrue();
      expect(lastChangeFrom(status('gone', 4000), devices) === undefined).assertTrue();
      expect(lastChangeFrom(status('blank', 4000), devices) === undefined).assertTrue();
      expect(lastChangeFrom(status('tab', 4000, 'off'), devices) === undefined).assertTrue();
    });

    it('theStarGoesOnAndOffWithoutTouchingTheSchedule', 0, () => {
      const study = new Study(new StubLibrary());
      const now = 1000000;
      const before = study.cardState('c_1', now);
      expect(before.starred === true).assertFalse();
      study.star('c_1', true, now);
      const starred = study.cardState('c_1', now);
      expect(starred.starred === true).assertTrue();
      expect(starred.dueMs).assertEqual(before.dueMs);
      expect(starred.phase).assertEqual(before.phase);
      study.star('c_1', false, now);
      expect(study.cardState('c_1', now).starred === true).assertFalse();
    });

    it('aHandwrittenTasksReminderOpensItsPage', 0, () => {
      const t: TaskItem = {
        id: 'n1', path: 'Physics lab.ink', source: 'notebook', line: 0, pageId: 'p2', objectId: 'o1',
        text: 'Buy milk', done: false, priority: 0, tags: [], projects: [], contexts: []
      };
      const a = arrivalFor([t], 'n1') as Arrival;
      expect(a.pageId).assertEqual('p2');
      a.page = 3;
      const back = decodeArrival(encodeArrival(a)) as Arrival;
      expect(back.pageId).assertEqual('p2');
      expect(back.page).assertEqual(3);
      // An arrival kept by an older build has no page.
      const old = decodeArrival('t1|Hand%20in|Lab.md|4') as Arrival;
      expect(old.pageId).assertEqual('');
      expect(old.line).assertEqual(4);
    });

    it('theWordsOfAHandwrittenTaskAreBesideItsBox', 0, () => {
      const box: Rect = { x: 40, y: 100, width: 20, height: 20 };
      const words = [word('Buy', 70), word('milk', 130), word('later', 330), word('other', 70, 200)];
      expect(taskWordsOf(box, [], [], words).map((w: TaskWord) => w.text).join(' ')).assertEqual('Buy milk');
      const next: Rect = { x: 120, y: 100, width: 20, height: 20 };
      expect(taskWordsOf(box, [], [next], words).map((w: TaskWord) => w.text).join(' ')).assertEqual('Buy');
      const named = [word('one', 70, 100, ['a']), word('two', 400, 100, ['b'])];
      expect(taskWordsOf(box, ['b'], [], named).map((w: TaskWord) => w.text).join(' ')).assertEqual('two');
      const arabic = [word('حليب', -60), word('اشتر', -120)];
      expect(taskWordsOf(box, [], [], arabic).map((w: TaskWord) => w.text).join(' ')).assertEqual('حليب اشتر');
    });

    it('onlyChangedWordsAreCorrected', 0, () => {
      const words = [word('Buy', 70), word('mlik', 130), word('now', 190)];
      const changes = wordChanges(words, ['Buy ', 'milk', '']);
      expect(changes.length).assertEqual(2);
      expect(changes[0].strokes[0]).assertEqual('s-mlik');
      expect(changes[0].text).assertEqual('milk');
      expect(changes[1].text).assertEqual('');
      expect(wordChanges(words, ['Buy', 'mlik', 'now']).length).assertEqual(0);
    });

    it('theWelcomeNotebookAgainTakesTheBundle', 0, () => {
      expect(isSampleJson('{"format":"inkstead-sample","folder":"Welcome.ink","files":{}}')).assertTrue();
      expect(isSampleJson('{"format":"other"}')).assertFalse();
      expect(isSampleJson('not json')).assertFalse();
    });

    it('aMarkHasItsKindAndSwitchesWithItsColor', 0, () => {
      const h: Highlight = { id: 'a2', rects: [], quote: 'q', color: '#000000FF', note: '', createdMs: 0 };
      expect(markKindOf(h)).assertEqual('highlight');
      const line: Highlight = { id: 'a2', rects: [], quote: 'q', color: '#000000FF', note: '', createdMs: 0, kind: 'strikethrough' };
      expect(isLineMark(markKindOf(line))).assertTrue();
      expect(markColorFor(MARK_UNDERLINE, '#9BE67AFF')).assertEqual(UNDERLINE_HEX);
      expect(markColorFor(MARK_STRIKETHROUGH, UNDERLINE_HEX)).assertEqual(STRIKETHROUGH_HEX);
      expect(markColorFor('highlight', STRIKETHROUGH_HEX)).assertEqual(DEFAULT_HIGHLIGHT_HEX);
      expect(markColorFor('highlight', '#9BE67AFF')).assertEqual('#9BE67AFF');
      const r: DocRect = { x: 10, y: 100, width: 50, height: 20 };
      const under = markLine(r, MARK_UNDERLINE);
      expect(under.y > 110 && under.y + under.height <= 120).assertTrue();
      expect(Math.abs(markLine(r, MARK_STRIKETHROUGH).y + markLine(r, MARK_STRIKETHROUGH).height / 2 - 110) < 0.01).assertTrue();
    });

    it('insertedPagesFollowTheirPdfPage', 0, () => {
      const order: ReadingPage[] = [{ pdfPage: 0, inkPage: 'i0' }, { pdfPage: 1, inkPage: null },
        { pdfPage: null, inkPage: 'x1' }, { pdfPage: null, inkPage: 'x2' }, { pdfPage: 2, inkPage: null }];
      expect(readerPageEntries(order, 3).map((e: ReaderPageEntry) => e.label()).join(',')).assertEqual('1,2,2 +1,2 +2,3');
      expect(insertedAfter(order, 'x2')).assertEqual(1);
      expect(insertedAfter(order, 'gone')).assertEqual(-1);
      expect(insertedLabel(order, 'x1')).assertEqual('2 +1');
      expect(readerPageEntries([], 2).map((e: ReaderPageEntry) => e.label()).join(',')).assertEqual('1,2');
    });

    it('theStubKeepsYourOutlineAndInsertedPages', 0, () => {
      const book = new StubEpubDocument('Book.epub');
      const id = book.setOwnOutlineEntry(null, ' Formulas ', 1, null, 'ch2.xhtml');
      expect(book.ownOutline().map((e: OwnOutlineEntry) => e.title).join(',')).assertEqual('Formulas');
      book.setOwnOutlineEntry(id, 'Formulas for Lab 2', 2, null, 'ch2.xhtml');
      expect(book.ownOutline()[0].level).assertEqual(2);
      book.removeOwnOutlineEntry(id);
      expect(book.ownOutline().length).assertEqual(0);
      const pdf = new StubPdfDocument('Book.pdf', (): InkPage => {
        throw new Error('no ink page');
      }, (notePath: string, markdown: string) => {
      });
      const page = pdf.insertPageAfter(1, 'lined');
      // Its ink opens like a PDF page's.
      let opened = true;
      try {
        pdf.openInsertedPage(page);
      } catch (e) {
        opened = false;
      }
      // The test's factory has no ink page, so opening reaches it and fails there.
      expect(opened).assertFalse();
      const labels = readerPageEntries(pdf.readingOrder(), pdf.pageCount()).map((e: ReaderPageEntry) => e.label());
      expect(labels[2]).assertEqual('2 +1');
      pdf.deleteInsertedPage(page);
      expect(pdf.readingOrder().some((r: ReadingPage) => r.pdfPage === null)).assertFalse();
      const mark = pdf.addAnnotation(MARK_UNDERLINE, 0, [], null, 'q', '#3B7DD8FF', '');
      expect(mark.kind).assertEqual(MARK_UNDERLINE);
      pdf.setHighlightKind(mark.id, MARK_STRIKETHROUGH);
      expect(pdf.highlights()[0].kind).assertEqual(MARK_STRIKETHROUGH);
    });

    it('quickModeKeepsTheNewestCardsMadeHere', 0, () => {
      let list: MadeHereCard[] = [];
      for (let i = 0; i < 32; i++) {
        list = addMadeHere(list, new MadeHereCard(`q${i}`, `a${i}`));
      }
      expect(list.length).assertEqual(30);
      expect(list[0].question).assertEqual('q31');
      expect(deckNameOf('Flashcards/The heart.md')).assertEqual('The heart');
      expect(deckNameOf('')).assertEqual('');
    });

    it('studyThemNowTakesOnlyTheCardsTheTapeMade', 0, () => {
      const study = new Study(new StubLibrary());
      const cards: StudyCard[] = study.queue('', 0, 1000).cards;
      expect(cards.length > 1).assertTrue();
      const made: MadeCard = { deckFile: '', block: cards[0].block, line: 0 };
      const only = onlyMade(cards, made);
      expect(only.length > 0).assertTrue();
      expect(only.every((c: StudyCard) => c.block === cards[0].block)).assertTrue();
      const other: MadeCard = { deckFile: 'Elsewhere.md', block: cards[0].block, line: 0 };
      expect(onlyMade(cards, other).every((c: StudyCard) => c.path.length === 0 || c.path === 'Elsewhere.md')).assertTrue();
    });

    it('pullingThePageEdgeAddsOrRemovesTheMargin', 0, () => {
      expect(marginPullFraction(0, 120, 400)).assertEqual(0.3);
      expect(marginPullFraction(0.2, -400, 400)).assertEqual(0);
      expect(marginPullFraction(0.5, 2000, 400)).assertEqual(1);
      expect(marginPullPercent(0.33)).assertEqual(35);
      expect(marginPullAdds(0.12)).assertTrue();
      expect(marginPullAdds(0.04)).assertFalse();
      expect(marginPullOutcome(0.42, false)).assertEqual(0.4);
      expect(marginPullOutcome(0.02, true)).assertEqual(0);
      expect(marginPullOutcome(0.02, false)).assertEqual(-1);
    });
  });
}
