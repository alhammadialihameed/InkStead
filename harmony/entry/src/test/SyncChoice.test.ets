// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { SyncView } from '../main/ets/core/SyncModel';
import {
  continueAction,
  DeviceLike,
  dimmedReason,
  firstPick,
  orderedDevices,
  platformsOf,
  popoverRows,
  ringFraction,
  stalled,
  STALLED_AFTER_MS,
  SyncOffer,
  wayOf
} from '../main/ets/sync/SyncChoice';

class Dev implements DeviceLike {
  id: string;
  thisDevice: boolean;
  lastSeenMs: number;
  platform: string;

  constructor(id: string, platform: string, lastSeenMs: number, thisDevice: boolean) {
    this.id = id;
    this.platform = platform;
    this.lastSeenMs = lastSeenMs;
    this.thisDevice = thisDevice;
  }
}

function view(state: string, server: string, pending: number, last: number, transports: string[]): SyncView {
  const v = new SyncView();
  v.state = state;
  v.server = server;
  v.pending = pending;
  v.lastSyncedMs = last;
  v.transports = transports;
  return v;
}

export default function syncChoiceTest() {
  describe('SyncChoice', () => {
    it('dimsWhatThisBuildCannotOffer', 0, () => {
      const none = new SyncOffer(false, true, []);
      expect(dimmedReason('hosted', none)).assertEqual('notYet');
      expect(dimmedReason('cloud', none)).assertEqual('notConfigured');
      expect(dimmedReason('server', none)).assertEqual('');
      expect(dimmedReason('lan', none)).assertEqual('');
      expect(dimmedReason('lan', new SyncOffer(false, false, []))).assertEqual('notConfigured');
      expect(dimmedReason('cloud', new SyncOffer(false, true, ['dropbox']))).assertEqual('');
    });

    it('startsOnTheFirstCloudElseTheServer', 0, () => {
      const cloud = firstPick(new SyncOffer(false, true, ['onedrive', 'dropbox']));
      expect(cloud.method).assertEqual('cloud');
      expect(cloud.provider).assertEqual('onedrive');
      expect(firstPick(new SyncOffer(false, true, [])).method).assertEqual('server');
    });

    it('theButtonNamesTheChoice', 0, () => {
      expect(continueAction(firstPick(new SyncOffer(false, true, [])))).assertEqual('server');
      expect(continueAction(firstPick(new SyncOffer(false, true, ['dropbox'])))).assertEqual('cloud');
    });

    it('theRingEmptiesOverFiveMinutes', 0, () => {
      expect(ringFraction(5 * 60 * 1000)).assertEqual(1);
      expect(ringFraction(150 * 1000)).assertEqual(0.5);
      expect(ringFraction(0)).assertEqual(0);
      expect(ringFraction(-5)).assertEqual(0);
    });

    it('syncStopsAfterADayOfflineWithChangesWaiting', 0, () => {
      const now = 10 * STALLED_AFTER_MS;
      expect(stalled(view('offline', '', 3, now - STALLED_AFTER_MS, []), now)).assertTrue();
      expect(stalled(view('offline', '', 3, now - STALLED_AFTER_MS + 1, []), now)).assertFalse();
      expect(stalled(view('offline', '', 0, now - 2 * STALLED_AFTER_MS, []), now)).assertFalse();
      expect(stalled(view('online', '', 3, now - 2 * STALLED_AFTER_MS, []), now)).assertFalse();
      expect(stalled(view('off', '', 3, 1, []), now)).assertFalse();
    });

    it('thePopoverNamesTheWayAndLeavesOutStorage', 0, () => {
      expect(wayOf(view('online', 'https://sync.example.org', 0, 1, ['server']))).assertEqual('server');
      expect(wayOf(view('online', 'lan', 0, 1, ['lan']))).assertEqual('lan');
      expect(wayOf(view('online', '', 0, 1, ['dropbox']))).assertEqual('cloud');
      expect(wayOf(view('off', '', 0, 0, []))).assertEqual('');
      expect(popoverRows(view('online', 'lan', 0, 1, ['lan'])).join(',')).assertEqual('sync,connection,waiting');
      expect(popoverRows(view('off', '', 0, 0, [])).length).assertEqual(0);
    });

    it('listsThisDeviceFirstAndEachPlatformOnce', 0, () => {
      const devices = [new Dev('a', 'android', 10, false), new Dev('b', 'harmonyos', 30, false),
        new Dev('c', 'Android', 20, false), new Dev('d', 'ipados', 5, true)];
      expect(orderedDevices(devices).map((d: Dev) => d.id).join(',')).assertEqual('d,b,c,a');
      expect(platformsOf(devices).join(',')).assertEqual('ipados,harmonyos,android');
    });
  });
}
