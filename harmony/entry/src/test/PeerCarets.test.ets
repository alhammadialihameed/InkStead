// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { CursorRange, Peer } from 'libinkstead_ohos.so';
import { argbCss, peopleChanged } from '../main/ets/collab/CollabModel';
import {
  Box, caretBox, caretRectInVp, caretsOf, labelAt, LayoutOrigin, marksKey, marksOf, originFrom, originWithoutScroll,
  PEER_LABEL_HEIGHT, PeerCaret, PeerMark, selectionBoxes
} from '../main/ets/markdown/PeerCarets';

const CHAR_W = 10;
const LINE_H = 20;

function peer(id: string, name: string, item: string | null, cursor: CursorRange | null): Peer {
  return {
    personId: id,
    name: name,
    color: 0xFF3366CC,
    item: item,
    page: null,
    cursor: cursor,
    pointer: null,
    tool: '',
    stroke: null,
    viewport: null,
    top: null,
    following: null,
    lastSeenMs: 0
  };
}

/**
 * A fixed-width layout of `text` like the editor's: every character (a line break too) a box
 * CHAR_W wide on its line, lines LINE_H tall, no wrapping.
 */
function layoutOf(text: string): (start: number, end: number) => Box[] {
  return (start: number, end: number): Box[] => {
    const out: Box[] = [];
    let line = 0;
    let col = 0;
    for (let i = 0; i < Math.min(end, text.length); i++) {
      if (i >= start) {
        const top = line * LINE_H;
        const last = out.length > 0 ? out[out.length - 1] : undefined;
        if (last !== undefined && last.top === top && last.right === col * CHAR_W) {
          last.right += CHAR_W;
        } else {
          out.push(new Box(col * CHAR_W, top, (col + 1) * CHAR_W, top + LINE_H));
        }
      }
      if (text.charCodeAt(i) === 10) {
        line++;
        col = 0;
      } else {
        col++;
      }
    }
    return out;
  };
}

function caretIn(text: string, head: number): Box | null {
  return caretBox(head, text.length, (i: number): boolean => text.charCodeAt(i) === 10, layoutOf(text));
}

export default function peerCaretsTest() {
  describe('PeerCarets', () => {
    it('placesTheCaretBetweenCharacters', 0, () => {
      const text = 'Hello\nworld';
      // Before "w": the left edge of "w", on the second line.
      const w = caretIn(text, 6);
      expect(w?.left).assertEqual(0);
      expect(w?.top).assertEqual(LINE_H);
      expect(w?.height).assertEqual(LINE_H);
      // Inside a word.
      expect(caretIn(text, 2)?.left).assertEqual(2 * CHAR_W);
      // At the end of a line: the right edge of its last character, not the next line.
      const end = caretIn(text, 5);
      expect(end?.left).assertEqual(5 * CHAR_W);
      expect(end?.top).assertEqual(0);
      // At the end of the text.
      expect(caretIn(text, 11)?.left).assertEqual(5 * CHAR_W);
      expect(caretIn(text, 11)?.top).assertEqual(LINE_H);
      // Past the end is clamped.
      expect(caretIn(text, 99)?.left).assertEqual(5 * CHAR_W);
    });

    it('placesTheCaretOnEmptyLines', 0, () => {
      const text = 'a\n\nb\n';
      // The empty second line: at the start of its line break.
      const empty = caretIn(text, 2);
      expect(empty?.left).assertEqual(0);
      expect(empty?.top).assertEqual(LINE_H);
      // After the final line break: the empty last line below it.
      const last = caretIn(text, 5);
      expect(last?.left).assertEqual(0);
      expect(last?.top).assertEqual(3 * LINE_H);
      expect(last?.height).assertEqual(LINE_H);
      // An empty note has no place yet.
      expect(caretIn('', 0)).assertNull();
    });

    it('keepsSurrogatePairsWhole', 0, () => {
      const text = 'a😀b';
      const asked: string[] = [];
      const rects = (s: number, e: number): Box[] => {
        asked.push(`${s}-${e}`);
        return layoutOf(text)(s, e);
      };
      const isSurrogate = (i: number): boolean => {
        const c = text.charCodeAt(i);
        return c >= 0xD800 && c <= 0xDBFF;
      };
      caretBox(1, text.length, () => false, rects, isSurrogate);
      expect(asked[0]).assertEqual('1-3');
    });

    it('mapsCursorsToTheEditor', 0, () => {
      const peers = [
        peer('s', 'Sara', 'Notes/a.md', { anchor: 8, head: 2 }),
        peer('r', 'Rami', 'Notes/a.md', null),
        peer('o', 'Omar', 'Notes/b.md', { anchor: 1, head: 1 }),
        peer('l', 'Lina', 'Notes/a.md', { anchor: -4, head: 400 })
      ];
      // The editor shows a block of the note as one picture: offsets after 5 move back by 3.
      const toDisplay = (o: number): number => o > 5 ? o - 3 : o;
      const carets = caretsOf(peers, 'Notes/a.md', 20, toDisplay);
      expect(carets.length).assertEqual(2);
      expect(carets[0].name).assertEqual('Sara');
      expect(carets[0].start).assertEqual(2);
      expect(carets[0].end).assertEqual(5);
      expect(carets[0].head).assertEqual(2);
      // Offsets outside the text are clamped to it.
      expect(carets[1].start).assertEqual(0);
      expect(carets[1].head).assertEqual(17);
      expect(caretsOf(peers, '', 20, toDisplay).length).assertEqual(0);
    });

    it('highlightsSelectionsPerLine', 0, () => {
      const rects = layoutOf('Hello\nworld');
      const sel = selectionBoxes(3, 8, rects);
      expect(sel.length).assertEqual(2);
      expect(sel[0].left).assertEqual(3 * CHAR_W);
      expect(sel[1].top).assertEqual(LINE_H);
      expect(sel[1].right).assertEqual(2 * CHAR_W);
      expect(selectionBoxes(4, 4, rects).length).assertEqual(0);
    });

    it('followsTheScrollFromTheOwnCaret', 0, () => {
      // The editor draws its caret at (40, 12) px; the layout has it at (16, 300): scrolled by 288.
      const origin = originFrom(new Box(40, 12, 40, 52), new Box(16, 300, 16, 340));
      expect(origin.dx).assertEqual(24);
      expect(origin.dy).assertEqual(-288);
      // A caret rectangle in vp is told apart from one in px by its height.
      expect(caretRectInVp(20, 40, 2)).assertTrue();
      expect(caretRectInVp(40, 40, 2)).assertFalse();
      expect(caretRectInVp(20, 20, 1)).assertFalse();
      // Without it: at the padding when the text fits, unknown when it can scroll.
      const fits = originWithoutScroll(48, 32, 600, 800);
      expect(fits?.dx).assertEqual(48);
      expect(fits?.dy).assertEqual(32);
      expect(originWithoutScroll(48, 32, 900, 800)).assertNull();
    });

    it('turnsLayoutPixelsIntoMarks', 0, () => {
      const text = 'one\ntwo\nthree\nfour';
      const rects = layoutOf(text);
      const caretAt = (head: number): Box | null => caretIn(text, head);
      const carets = [
        new PeerCaret('s', 'Sara', 0xFFCC3366, 4, 7, 7),
        new PeerCaret('r', 'Rami', 0xFF33CC66, 0, 0, 0)
      ];
      // Density 2, scrolled down by one line (20 px), at a padding of 8 px.
      const marks = marksOf(carets, caretAt, rects, new LayoutOrigin(8, -12), 2, 400);
      expect(marks.length).assertEqual(2);
      expect(marks[0].caret.left).assertEqual((3 * CHAR_W + 8) / 2);
      expect(marks[0].caret.top).assertEqual((LINE_H - 12) / 2);
      expect(marks[0].caret.height).assertEqual(LINE_H / 2);
      expect(marks[0].selection.length).assertEqual(1);
      // Rami's caret is on the line scrolled out of view... only partly: it still shows.
      expect(marks[1].caret.top).assertEqual(-6);
      // Scrolled further, Rami's line is gone and Rami gets no mark.
      const later = marksOf(carets, caretAt, rects, new LayoutOrigin(8, -30), 2, 400);
      expect(later.length).assertEqual(1);
      expect(later[0].name).assertEqual('Sara');
    });

    it('keepsTheNameInsideTheView', 0, () => {
      const at = labelAt(new Box(395, 50, 395, 70), 40, 400);
      expect(at[0]).assertEqual(360);
      expect(at[1]).assertEqual(50 - PEER_LABEL_HEIGHT);
      const top = labelAt(new Box(-3, 4, -3, 24), 40, 400);
      expect(top[0]).assertEqual(0);
      expect(top[1]).assertEqual(0);
    });

    it('drawsInThePersonsColor', 0, () => {
      expect(argbCss(0xFFCC3366)).assertEqual('rgba(204,51,102,1)');
      expect(argbCss(0xFFCC3366, 0.22)).assertEqual('rgba(204,51,102,0.22)');
    });

    it('clearsMarksWhenSomeoneLeaves', 0, () => {
      const text = 'Hello';
      const caretAt = (head: number): Box | null => caretIn(text, head);
      const sara = new PeerCaret('s', 'Sara', 0xFFCC3366, 1, 1, 1);
      const both = marksOf([sara, new PeerCaret('r', 'Rami', 0xFF33CC66, 2, 2, 2)], caretAt, layoutOf(text),
        new LayoutOrigin(0, 0), 1, 400);
      const one = marksOf([sara], caretAt, layoutOf(text), new LayoutOrigin(0, 0), 1, 400);
      const none: PeerMark[] = [];
      // A change in who is here changes what the overlay draws, down to an empty overlay.
      expect(marksKey(both) === marksKey(one)).assertFalse();
      expect(marksKey(none)).assertEqual('');
      expect(marksKey(one) === marksKey(marksOf([sara], caretAt, layoutOf(text), new LayoutOrigin(0, 0), 1,
        400))).assertTrue();
      // And someone timing out is noticed by reading the people again.
      const a = peer('s', 'Sara', 'n.md', null);
      const b = peer('r', 'Rami', 'n.md', null);
      expect(peopleChanged([a, b], [a])).assertTrue();
      expect(peopleChanged([a], [b])).assertTrue();
      expect(peopleChanged([a, b], [b, a])).assertFalse();
    });
  });
}
