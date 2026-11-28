// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { SelectionTools } from 'libinkstead_ohos.so';
import {
  lassoTools, oursAt, quoted, SelectionTool, textMenuPlan, toolOffered
} from '../main/ets/selection/SelectionText';

/** What the core's selectionTools might say; its rules have their own tests in the core (selection.rs). */
function tools(lookUp: boolean, translate: boolean, replace: boolean, searchWeb: boolean): SelectionTools {
  const t: SelectionTools = {
    lookUp: lookUp,
    translate: translate,
    replace: replace,
    searchWeb: searchWeb,
    confirmWeb: false,
    text: 'nucleus'
  };
  return t;
}

/** UI-28 on HarmonyOS: the platform side of Look up, Translate and Search the web from a selection. */
export default function selectionToolsTest() {
  describe('SelectionTools', () => {
    it('theLassoOffersAllThreeForHandwriting', 0, () => {
      const list: SelectionTool[] = lassoTools(3);
      expect(list.join(',')).assertEqual('lookUp,translate,searchWeb');
      expect(lassoTools(0).length).assertEqual(0);
      // A copy: changing it leaves the next menu whole.
      list.pop();
      expect(lassoTools(1).length).assertEqual(3);
    });

    it('aToolRunsOnlyWhenTheCoreOffersIt', 0, () => {
      const phrase = tools(false, true, false, true);
      expect(toolOffered(phrase, 'lookUp')).assertFalse();
      expect(toolOffered(phrase, 'translate')).assertTrue();
      expect(toolOffered(phrase, 'searchWeb')).assertTrue();
      expect(toolOffered(tools(true, false, false, false), 'lookUp')).assertTrue();
    });

    it('theTextMenuKeepsTheSystemTranslateAndDropsItsSearch', 0, () => {
      const plan = textMenuPlan(tools(true, true, true, true), true);
      expect(plan.lookUp && plan.searchWeb && plan.dropSystemSearch).assertTrue();
      expect(plan.translate).assertFalse();
    });

    it('ourTranslateOnlyWhereTheSystemHasNone', 0, () => {
      expect(textMenuPlan(tools(true, true, true, true), false).translate).assertTrue();
      expect(textMenuPlan(tools(false, false, false, false), false).translate).assertFalse();
    });

    it('theTextMenuFollowsTheCore', 0, () => {
      const sentence = textMenuPlan(tools(false, true, true, true), true);
      expect(sentence.lookUp).assertFalse();
      expect(sentence.searchWeb).assertTrue();
      const none = textMenuPlan(tools(false, false, false, false), false);
      expect(none.lookUp || none.translate || none.searchWeb).assertFalse();
      // No selection tools in this core: the system's items only, still without its Search.
      const noCore = textMenuPlan(undefined, false);
      expect(noCore.lookUp || noCore.translate || noCore.searchWeb).assertFalse();
      expect(noCore.dropSystemSearch).assertTrue();
    });

    it('ourItemsGoBeforeTheSystemTranslate', 0, () => {
      expect(oursAt(2, 5)).assertEqual(2);
      expect(oursAt(-1, 5)).assertEqual(5);
    });

    it('theQuestionQuotesAShortLine', 0, () => {
      expect(quoted('pendulum')).assertEqual('pendulum');
      const q = quoted('The period of a small swing depends only on the length of the string.');
      expect(q).assertEqual('The period of a small swing depends…');
      expect(q.length <= 40).assertTrue();
      // No space past half way: cut at the limit.
      expect(quoted('abcdefghijklmnopqrstuvwxyz', 10)).assertEqual('abcdefghi…');
      // Characters, not UTF-16 units.
      expect(quoted('😀😀😀😀😀', 4)).assertEqual('😀😀😀…');
    });
  });
}
