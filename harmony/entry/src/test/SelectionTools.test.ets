// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import {
  cleanSelection, hasWords, lassoTools, MAX_SEARCH, offerFor, quoted, searchAddress, searchQuery, SelectionTool,
  textMenuPlan
} from '../main/ets/selection/SelectionText';

/** UI-28: Look up, Translate and Search the web from a selection (as the Apple app's SelectionToolsTests). */
export default function selectionToolsTest() {
  describe('SelectionTools', () => {
    it('theTextIsOneLineAndCutAtAWord', 0, () => {
      expect(cleanSelection('  the\nnucleus\t holds  DNA ', 300)).assertEqual('the nucleus holds DNA');
      expect(cleanSelection('alpha beta gamma delta', 13)).assertEqual('alpha beta');
      // No space past half way: cut at the limit.
      expect(cleanSelection('abcdefghijklmnop', 5)).assertEqual('abcde');
      expect(cleanSelection('الخلية والنواة', 300)).assertEqual('الخلية والنواة');
      // As the core: "one two three four" at 12 is "one two".
      expect(cleanSelection('one two three four', 12)).assertEqual('one two');
    });

    it('theSearchIsOneLineOfAtMost300Characters', 0, () => {
      let long = '';
      for (let i = 0; i < 100; i++) {
        long += 'word\n';
      }
      const q = searchQuery(long);
      expect(q.indexOf('\n')).assertEqual(-1);
      expect(q.length <= MAX_SEARCH).assertTrue();
      expect(q.endsWith(' ')).assertFalse();
      // Counted in characters, not UTF-16 units: 300 emoji stay 300.
      let faces = '';
      for (let i = 0; i < 400; i++) {
        faces += '😀';
      }
      expect(searchQuery(faces)).assertEqual(faces.substring(0, 600));
    });

    it('theSearchAddressCarriesOnlyTheEncodedText', 0, () => {
      // The core's text_is_cleaned_and_encoded.
      expect(searchAddress('cell & nucleus?', 'https://duckduckgo.com/?q=%s'))
        .assertEqual('https://duckduckgo.com/?q=cell+%26+nucleus%3F');
      expect(searchAddress('الخلية', 'https://e.example/?q=%s'))
        .assertEqual('https://e.example/?q=%D8%A7%D9%84%D8%AE%D9%84%D9%8A%D8%A9');
      expect(searchAddress("C++ (it's) *new*!", 'https://e.example/?q=%s'))
        .assertEqual('https://e.example/?q=C%2B%2B+%28it%27s%29+%2Anew%2A%21');
      expect(searchAddress(' two\nlines ')).assertEqual('https://www.bing.com/search?q=two+lines');
    });

    it('typedTextOffersTranslateWithReplace', 0, () => {
      const md = offerFor('  mitochondria\n', 'markdown');
      expect(md.lookUp && md.translate && md.replace && md.searchWeb).assertTrue();
      expect(md.text).assertEqual('mitochondria');
      expect(offerFor('x', 'text-box').replace).assertTrue();
      expect(offerFor('x', 'sticky-note').replace).assertTrue();
    });

    it('handwritingTranslatesWithoutReplace', 0, () => {
      const ink = offerFor('the pendulum', 'handwriting');
      expect(ink.lookUp && ink.translate && ink.searchWeb).assertTrue();
      expect(ink.replace).assertFalse();
      expect(offerFor('page', 'pdf').replace).assertFalse();
      expect(offerFor('page', 'epub').replace).assertFalse();
    });

    it('lookUpIsForAWordOrAShortPhrase', 0, () => {
      expect(offerFor('period of a swing', 'markdown').lookUp).assertTrue();
      expect(offerFor('The period of a small swing', 'markdown').lookUp).assertFalse();
      expect(offerFor('The period of a small swing', 'markdown').translate).assertTrue();
    });

    it('nothingIsOfferedWithoutWords', 0, () => {
      const none = offerFor(' -- ', 'markdown');
      expect(none.lookUp || none.translate || none.searchWeb || none.replace).assertFalse();
      expect(hasWords('  — ')).assertFalse();
      expect(hasWords('٣')).assertTrue();
    });

    it('theWebSearchAlwaysAsksFirst', 0, () => {
      expect(offerFor('mitochondria', 'markdown').askFirst).assertTrue();
      expect(offerFor('mitochondria', 'handwriting').askFirst).assertTrue();
    });

    it('theLassoOffersAllThreeForHandwriting', 0, () => {
      const tools: SelectionTool[] = lassoTools(3);
      expect(tools.join(',')).assertEqual('lookUp,translate,searchWeb');
      expect(lassoTools(0).length).assertEqual(0);
    });

    it('theTextMenuAddsOursAndDropsTheSystemSearch', 0, () => {
      // The system has its own Translate (API 15 on): ours stays out; Look up and Search the web are ours.
      const withSystem = textMenuPlan('nucleus', 'markdown', true);
      expect(withSystem.lookUp && withSystem.searchWeb && withSystem.dropSystemSearch).assertTrue();
      expect(withSystem.translate).assertFalse();
      // No system Translate: ours.
      expect(textMenuPlan('nucleus', 'text-box', false).translate).assertTrue();
      // A long sentence: no Look up; nothing for punctuation.
      expect(textMenuPlan('The period of a small swing', 'markdown', true).lookUp).assertFalse();
      const dash = textMenuPlan(' — ', 'markdown', false);
      expect(dash.lookUp || dash.translate || dash.searchWeb).assertFalse();
    });

    it('theQuestionQuotesAShortLine', 0, () => {
      expect(quoted('pendulum')).assertEqual('pendulum');
      const q = quoted('The period of a small swing depends only on the length of the string.');
      expect(q.endsWith('…')).assertTrue();
      expect(q.length <= 40).assertTrue();
      expect(q.indexOf('  ')).assertEqual(-1);
    });
  });
}
