// SPDX-License-Identifier: GPL-3.0-or-later

// Page flow on HarmonyOS (#203): the stub lays pages out as the core's tests expect
// (core/crates/inkstead-core/src/pageflow.rs).

import { describe, expect, it } from '@ohos/hypium';
import { PageFlowRest, PageFlowSlot } from 'libinkstead_ohos.so';
import { newFlowLayout, PAGE_GAP_PT, pageSize, StubPageFlow } from '../main/ets/canvas/PageFlow';

function a4s(n: number): PageFlowSlot[] {
  const list: PageFlowSlot[] = [];
  for (let k = 0; k < n; k++) {
    list.push(pageSize(595, 842));
  }
  return list;
}

function rest(r: PageFlowRest): string {
  return `${r.page}@${r.start}`;
}

export default function pageFlowTest() {
  describe('PageFlow', () => {
    it('pagesSitBelowEachOtherCentredWithAGap', 0, () => {
      const flow = new StubPageFlow([pageSize(595, 842), pageSize(842, 595), pageSize(595, 842)], PAGE_GAP_PT, false,
        false);
      expect(flow.width()).assertEqual(842);
      expect(flow.slots().map((s: PageFlowSlot) => `${s.x},${s.y}`).join(' ')).assertEqual('123.5,0 0,850 123.5,1453');
      expect(flow.height()).assertEqual(2295);
    });

    it('theViewIsOnThePageThatHoldsItsMiddle', 0, () => {
      const flow = new StubPageFlow(a4s(20), PAGE_GAP_PT, false, false);
      expect(flow.pageAt(0, 1000)).assertEqual(0);
      expect(flow.pageAt(500, 1000)).assertEqual(1);
      expect(flow.pageAt(346, 1000)).assertEqual(1);
      expect(flow.pageAt(-5000, 1000)).assertEqual(0);
      expect(flow.pageAt(1e9, 1000)).assertEqual(19);
      const near = flow.near(6 * 850 + 400, 1000, 1000);
      expect(`${near.start}..${near.end}`).assertEqual('5..9');
      const top = flow.near(-200, 1000, 1000);
      expect(`${top.start}..${top.end}`).assertEqual('0..3');
    });

    it('horizontalPagesSitSideBySideInReadingOrder', 0, () => {
      const sizes = [pageSize(595, 842), pageSize(842, 595), pageSize(595, 842)];
      const ltr = new StubPageFlow(sizes, PAGE_GAP_PT, true, false);
      expect(ltr.slots().map((s: PageFlowSlot) => `${s.x},${s.y}`).join(' ')).assertEqual('0,0 603,123.5 1453,0');
      expect(ltr.width()).assertEqual(2048);
      const rtl = new StubPageFlow(sizes, PAGE_GAP_PT, true, true);
      expect(rtl.slots().map((s: PageFlowSlot) => `${s.x}`).join(' ')).assertEqual('1453 603 0');
      expect(new StubPageFlow(a4s(5), PAGE_GAP_PT, true, true).pageAt(1809, 595)).assertEqual(1);
    });

    it('aSwipeTurnsThePageWhenItPassesHalfwayOrFlicks', 0, () => {
      const flow = new StubPageFlow(a4s(5), PAGE_GAP_PT, true, false);
      expect(rest(flow.settle(1, 950.5, 950.5, 700, 0))).assertEqual('2@1153.5');
      expect(rest(flow.settle(1, 650.5, 655, 700, 0.05))).assertEqual('1@550.5');
      expect(rest(flow.settle(1, 610.5, 900, 700, 0.8))).assertEqual('2@1153.5');
      expect(rest(flow.settle(1, 950.5, 700, 700, -0.8))).assertEqual('1@550.5');
      expect(rest(flow.settle(1, 490.5, 200, 700, -0.8))).assertEqual('0@-52.5');
      expect(rest(flow.settle(4, 2419.5, 2600, 700, 0.8))).assertEqual('4@2359.5');
      expect(rest(flow.settle(0, -112.5, -300, 700, -0.8))).assertEqual('0@-52.5');
    });

    it('zoomedInASwipeScrollsThePageUntilItPassesTheEdge', 0, () => {
      const flow = new StubPageFlow(a4s(5), PAGE_GAP_PT, true, false);
      expect(rest(flow.settle(1, 700, 1000, 300, 0.8))).assertEqual('1@898');
      expect(rest(flow.settle(1, 700, 720, 300, 0.1))).assertEqual('1@720');
      expect(rest(flow.settle(1, 938, 1300, 300, 0.8))).assertEqual('2@1206');
      expect(rest(flow.settle(1, 938, 940, 300, 0.05))).assertEqual('1@898');
      expect(flow.rest(3, -Infinity, 300)).assertEqual(1809);
      expect(flow.rest(3, 0, 700)).assertEqual(1756.5);
    });

    it('inARightToLeftNotebookTheNextPageIsOnTheLeft', 0, () => {
      const flow = new StubPageFlow(a4s(5), PAGE_GAP_PT, true, true);
      expect(rest(flow.settle(1, 1696.5, 1400, 700, -0.8))).assertEqual('2@1153.5');
      expect(rest(flow.settle(1, 1816.5, 2100, 700, 0.8))).assertEqual('0@2359.5');
      expect(rest(flow.settle(0, 2419.5, 2600, 700, 0.8))).assertEqual('0@2359.5');
    });

    it('withoutTheNativeCoreTheEditorUsesTheStub', 0, () => {
      const flow = newFlowLayout(a4s(2), false, false);
      expect(flow.slots()[1].y).assertEqual(850);
    });
  });
}
