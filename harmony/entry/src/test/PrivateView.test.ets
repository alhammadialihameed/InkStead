// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { AppLock } from 'libinkstead_ohos.so';
import { PlainAppLockRules, PrivacyReasons } from '../main/ets/encryption/AppLockModel';
import { Cover, CoverLoop } from '../main/ets/encryption/CoverLoop';
import { PrivateView, WindowPrivacy } from '../main/ets/encryption/PrivateView';

/** Privacy mode whose next `failures` calls fail. */
class FakeMode implements Cover {
  failures: number = 0;

  async open(): Promise<void> {
    if (this.failures > 0) {
      this.failures--;
      throw new Error('not now');
    }
  }

  async close(): Promise<void> {
  }

  isClear(): boolean {
    return true;
  }
}

function now(hidden: boolean, settled: boolean, active: boolean): WindowPrivacy {
  const p = new WindowPrivacy();
  p.hidden = hidden;
  p.settled = settled;
  p.active = active;
  return p;
}

/** A recovery code or locked notebook that can't be hidden shows only after a choice, in an active window (UI-26). */
export default function privateViewTest() {
  describe('PrivateView', () => {
    it('whileItIsHiddenItShowsWithoutAWarning', 0, () => {
      const view = new PrivateView();
      expect(view.state(now(false, false, true))).assertEqual('wait');
      expect(view.state(now(true, true, true))).assertEqual('show');
      expect(view.state(now(true, true, false))).assertEqual('show');
      expect(view.takeWorksNow(now(true, true, true))).assertFalse();
    });

    it('whenHidingFailsItShowsOnlyAfterTheChoiceAndWhileActive', 0, () => {
      const view = new PrivateView();
      // A choice before the warning was there doesn't count.
      view.agree();
      expect(view.state(now(false, false, true))).assertEqual('wait');
      expect(view.state(now(false, true, true))).assertEqual('ask');
      expect(view.state(now(false, true, false))).assertEqual('ask');
      view.agree();
      expect(view.state(now(false, true, true))).assertEqual('show');
      expect(view.state(now(false, true, false))).assertEqual('cover');
      // Also while it is being tried again.
      expect(view.state(now(false, false, false))).assertEqual('cover');
      expect(view.state(now(false, false, true))).assertEqual('show');
    });

    it('aFailureAfterItWasShownAsksFirst', 0, () => {
      const view = new PrivateView();
      expect(view.state(now(true, true, true))).assertEqual('show');
      expect(view.state(now(false, false, true))).assertEqual('wait');
      expect(view.state(now(false, true, true))).assertEqual('ask');
    });

    it('theChoiceIsForThisTimeOnly', 0, () => {
      const first = new PrivateView();
      expect(first.state(now(false, true, true))).assertEqual('ask');
      first.agree();
      expect(first.state(now(false, true, true))).assertEqual('show');
      // Opened again, or the other screen over it.
      const second = new PrivateView();
      expect(second.state(now(false, true, true))).assertEqual('ask');
      expect(first.state(now(false, true, true))).assertEqual('show');
    });

    it('itSaysOnceThatItWorksAgainAndANewFailureNeedsANewChoice', 0, () => {
      const view = new PrivateView();
      expect(view.takeWorksNow(now(false, true, true))).assertFalse();
      view.state(now(false, true, true));
      view.agree();
      expect(view.takeWorksNow(now(true, true, true))).assertTrue();
      expect(view.state(now(true, true, true))).assertEqual('show');
      expect(view.takeWorksNow(now(true, true, true))).assertFalse();
      expect(view.state(now(false, true, true))).assertEqual('ask');
    });

    it('theWarningWaitsForAllTheTriesAndStaysWhileItIsTriedAgain', 0, async () => {
      const mode = new FakeMode();
      const loop = new CoverLoop(mode, 1);
      mode.failures = 5;
      let early = false;
      loop.onFailure = () => {
        early = early || loop.hasGivenUp();
      };
      await loop.want(true);
      expect(early).assertFalse();
      expect(loop.hasGivenUp()).assertTrue();
      // It is tried again, and fails once more: the warning doesn't come and go.
      mode.failures = 1;
      const again = loop.want(true);
      expect(loop.hasGivenUp()).assertTrue();
      await again;
      expect(loop.isOpen()).assertTrue();
      expect(loop.hasGivenUp()).assertFalse();
    });

    it('aWindowIsPrivateWhileAnyOfItsScreensIs', 0, () => {
      const rules = new PlainAppLockRules();
      const off: AppLock = { on: false, afterMinutes: 0, quickCapture: true };
      const reasons = new PrivacyReasons();
      reasons.lockedNotebook('w1', true);
      reasons.secret('', true);
      reasons.secret('', true);
      expect(reasons.inWindow('')).assertTrue();
      expect(reasons.inWindow('w1')).assertTrue();
      expect(reasons.inWindow('w2')).assertFalse();
      // One of two codes in the main window closes, and the notebook stays open.
      reasons.secret('', false);
      expect(reasons.inWindow('')).assertTrue();
      reasons.secret('', false);
      expect(reasons.inWindow('')).assertFalse();
      expect(reasons.hides(rules, off)).assertTrue();
      // The extra window is gone, with everything in it.
      reasons.secret('w1', true);
      reasons.closed('w1');
      expect(reasons.inWindow('w1')).assertFalse();
      expect(reasons.hides(rules, off)).assertFalse();
    });
  });
}
