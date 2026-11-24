// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { decodeWaiting, encodeWaiting, WAITING_EXPIRY_MS, WaitingQueue } from '../main/ets/encryption/WaitingIntents';

/** Requests that wait for the unlock (UI-26, security review; Android and iPad/iPhone in #546). */
export default function waitingIntentsTest() {
  describe('WaitingIntents', () => {
    it('twoRequestsBothGetTheirTurnInOrder', 0, () => {
      const q = new WaitingQueue();
      q.add('{"kind":"reminder","value":"t1"}', 1000);
      q.add('{"kind":"daily"}', 2000);
      expect(q.take(3000)).assertEqual('{"kind":"reminder","value":"t1"}');
      expect(q.take(3000)).assertEqual('{"kind":"daily"}');
      expect(q.take(3000)).assertEqual('');
    });

    it('theSameRequestTwiceInARowWaitsOnce', 0, () => {
      const q = new WaitingQueue();
      q.add('{"kind":"daily"}', 1000);
      q.add('{"kind":"daily"}', 2000);
      expect(q.items.length).assertEqual(1);
    });

    it('theQueueOutlivesTheApp', 0, () => {
      const q = new WaitingQueue();
      q.add('a', 1000);
      q.add('b', 2000);
      const back = decodeWaiting(encodeWaiting(q));
      expect(back.take(3000)).assertEqual('a');
      expect(back.take(3000)).assertEqual('b');
      expect(decodeWaiting('not json').items.length).assertEqual(0);
      expect(decodeWaiting('').items.length).assertEqual(0);
    });

    it('aRequestThatWaitedADayIsDropped', 0, () => {
      const q = new WaitingQueue();
      q.add('old', 1000);
      q.add('new', 1000 + WAITING_EXPIRY_MS - 10);
      expect(q.take(1000 + WAITING_EXPIRY_MS)).assertEqual('new');
      // A time from the future (the clock was set back) does not keep a request forever.
      const r = new WaitingQueue();
      r.add('future', 5000);
      expect(r.take(1000)).assertEqual('');
    });
  });
}
