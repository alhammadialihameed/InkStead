// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StartupQueue } from '../main/ets/perf/StartupQueue';

/** #258: work that can wait starts after the first frame, not at launch. */
export default function startupQueueTest() {
  describe('StartupQueue', () => {
    it('workWaitsUntilTheGateOpens', 0, () => {
      const sections: string[] = [];
      const queue = new StartupQueue((name: string, work: () => void) => {
        sections.push(name);
        work();
      });
      const ran: string[] = [];
      queue.later('launch: ai models', () => {
        ran.push('models');
      });
      expect(ran.length).assertEqual(0);
      expect(queue.isOpen).assertFalse();
      expect(queue.waitingNames.join(',')).assertEqual('launch: ai models');

      queue.open();
      expect(ran.join(',')).assertEqual('models');
      expect(sections.join(',')).assertEqual('launch: deferred work,launch: ai models');
      expect(queue.waitingNames.length).assertEqual(0);

      // After launch, work runs at once; opening again runs nothing twice.
      queue.later('later', () => {
        ran.push('later');
      });
      queue.open();
      expect(ran.join(',')).assertEqual('models,later');
    });

    it('nothingRunsWhileADocumentOpens', 0, () => {
      const queue = new StartupQueue();
      const ran: string[] = [];
      queue.later('launch: ai models', () => {
        ran.push('models');
      });
      queue.hold('open notebook');
      queue.open();
      expect(ran.length).assertEqual(0);
      queue.later('later', () => {
        ran.push('later');
      });
      expect(ran.length).assertEqual(0);
      queue.release('open notebook');
      expect(ran.join(',')).assertEqual('models,later');
    });

    it('everyOpeningDocumentHolds', 0, () => {
      const queue = new StartupQueue();
      const ran: string[] = [];
      queue.open();
      queue.hold('open notebook');
      queue.hold('open notebook');
      queue.later('work', () => {
        ran.push('work');
      });
      queue.release('open notebook');
      expect(ran.length).assertEqual(0);
      queue.release('open notebook');
      expect(ran.join(',')).assertEqual('work');
      queue.release('open notebook');
      queue.later('more', () => {
        ran.push('more');
      });
      expect(ran.join(',')).assertEqual('work,more');
    });
  });
}
