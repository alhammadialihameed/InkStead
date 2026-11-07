// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  addLoopPoint,
  cleanCardSide,
  ExcerptEntry,
  excerptIsFrom,
  excerptSources,
  flashcardAddition,
  flashcardDeckPath,
  flashcardSource,
  flashcardTag,
  LoopPoint,
  loopArea,
  parseExcerptCollection
} from '../main/ets/document/ReaderFlow4b';

const NOTE: string = [
  '# Excerpts - Mechanics',
  '',
  '![[_excerpts/Mechanics-p112-k01abc.png]]',
  '> T = 2π √(L/g)',
  '> Source: [[Mechanics.pdf#page=112|Mechanics, p. 112]] ^k01abc',
  '',
  'My own line in between.',
  '',
  '![[_excerpts/Mechanics-p113-k02def.png]]',
  '> Source: [[Mechanics.pdf#page=113|Mechanics, p. 113]] ^k02def',
  '',
  '> The period does not depend',
  '> on the mass of the bob.',
  '> Source: [[Waves.pdf#page=4]] ^k03ghi',
  ''
].join('\n');

function pt(x: number, y: number): LoopPoint {
  return { x: x, y: y };
}

export default function flow4bTest() {
  describe('Flow4bReaders', () => {
    it('theLoopCatchesTheBoxAroundIt', 0, () => {
      let loop: LoopPoint[] = [pt(100, 200)];
      const more: LoopPoint[] = [pt(180, 190), pt(260, 210), pt(250, 260), pt(120, 255)];
      for (const p of more) {
        loop = addLoopPoint(loop, p);
      }
      const a = loopArea(loop);
      expect(a?.x).assertEqual(100);
      expect(a?.y).assertEqual(190);
      expect(a?.width).assertEqual(160);
      expect(a?.height).assertEqual(70);
    });

    it('pointsTooCloseAreNotKeptAndTinyLoopsCatchNothing', 0, () => {
      expect(addLoopPoint([pt(10, 10)], pt(10.5, 10.5)).length).assertEqual(1);
      expect(loopArea([pt(0, 0), pt(2, 1)]) === undefined).assertTrue();
      expect(loopArea([pt(0, 0), pt(30, 1), pt(31, 2)]) === undefined).assertTrue();
    });

    it('theCollectionReadsEachExcerpt', 0, () => {
      const list: ExcerptEntry[] = parseExcerptCollection(NOTE, 'Physics/Excerpts - Mechanics.md');
      expect(list.length).assertEqual(3);
      expect(list[0].image).assertEqual('Physics/_excerpts/Mechanics-p112-k01abc.png');
      expect(list[0].quote).assertEqual('T = 2π √(L/g)');
      expect(list[0].page).assertEqual(112);
      expect(list[0].label).assertEqual('Mechanics, p. 112');
      expect(list[1].quote).assertEqual('');
      expect(list[2].image).assertEqual('');
      expect(list[2].quote).assertEqual('The period does not depend on the mass of the bob.');
      expect(list[2].label).assertEqual('Waves, p. 4');
      expect(excerptSources(list)).assertEqual(2);
      expect(excerptIsFrom(list[0], 'Physics/Mechanics.pdf')).assertTrue();
      expect(excerptIsFrom(list[2], 'Physics/Mechanics.pdf')).assertFalse();
      expect(parseExcerptCollection(NOTE, 'Excerpts - Mechanics.md')[0].image).assertEqual('_excerpts/Mechanics-p112-k01abc.png');
    });

    it('aFlashcardGoesToTheDocumentsDeckWithALinkToThePage', 0, () => {
      expect(flashcardDeckPath('Physics/Mechanics 3rd edition.pdf')).assertEqual('Flashcards/Mechanics 3rd edition.md');
      expect(flashcardTag('Mechanics 3rd edition')).assertEqual('#flashcards/Mechanics-3rd-edition');
      expect(flashcardTag('!!')).assertEqual('#flashcards');
      expect(flashcardSource('Physics/Mechanics.pdf', 111)).assertEqual('[[Mechanics.pdf#page=112]]');
      expect(flashcardAddition('', 'Mechanics', 'What is T?', 'T = 2π √(L/g)', '[[Mechanics.pdf#page=112]]'))
        .assertEqual('#flashcards/Mechanics\n\nWhat is T?::T = 2π √(L/g)\n[[Mechanics.pdf#page=112]]\n\n');
      expect(flashcardAddition('#flashcards/Mechanics\n\nA::B', 'Mechanics', 'Front\nline', 'x::y', '[[Mechanics.pdf#page=2]]'))
        .assertEqual('\nFront line::x:y\n[[Mechanics.pdf#page=2]]\n\n');
      expect(cleanCardSide(' a\r\nb ')).assertEqual('a  b');
    });
  });
}
