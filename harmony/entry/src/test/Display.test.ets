// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { EyeComfort, ToolbarLayout } from 'libinkstead_ohos.so';
import {
  DEFAULT_EYE_COMFORT,
  stubClean,
  stubComfort,
  stubComfortJson,
  stubMinutesToChange,
  stubParse,
  stubTint,
  TOOLBAR_OFFER
} from '../main/ets/common/DisplaySettings';
import { EINK_COLOR_MODE, inkColors } from '../main/ets/design/Theme';
import { eink } from '../main/ets/design/Tokens';

function comfort(on: boolean, scheduled: boolean): EyeComfort {
  return { on: on, strength: 1, scheduled: scheduled, fromMinute: 21 * 60, toMinute: 7 * 60 };
}

export default function displayTest() {
  describe('Display', () => {
    it('damagedToolbarGivesTheDefault', 0, () => {
      const layout: ToolbarLayout = stubParse('not json', TOOLBAR_OFFER);
      expect(layout.tools.join(',')).assertEqual(TOOLBAR_OFFER.defaults.join(','));
      expect(layout.position).assertEqual('floating');
    });

    it('cleaningKeepsMoreAndDropsRepeats', 0, () => {
      const layout = stubClean({ tools: ['laser', 'laser', 'shapes', 'eraser'], position: 'left' }, TOOLBAR_OFFER);
      expect(layout.tools.join(',')).assertEqual('laser,eraser,more');
      expect(layout.position).assertEqual('left');
      const empty = stubClean({ tools: ['more'], position: 'sideways' }, TOOLBAR_OFFER);
      expect(empty.tools.join(',')).assertEqual(TOOLBAR_OFFER.defaults.join(','));
      expect(empty.position).assertEqual('floating');
    });

    it('eyeComfortRoundTrips', 0, () => {
      const c: EyeComfort = { on: true, strength: 0.35, scheduled: true, fromMinute: 1230, toMinute: 390 };
      const back = stubComfort(stubComfortJson(c));
      expect(back.on).assertTrue();
      expect(back.strength).assertEqual(0.35);
      expect(back.fromMinute).assertEqual(1230);
      expect(back.toMinute).assertEqual(390);
      expect(stubComfort('{broken').on).assertEqual(DEFAULT_EYE_COMFORT.on);
    });

    it('tintFollowsTheSchedule', 0, () => {
      expect(stubTint(comfort(true, true), 12 * 60).alpha).assertEqual(0);
      expect(stubTint(comfort(true, true), 23 * 60).alpha).assertEqual(0.4);
      expect(stubTint(comfort(true, false), 12 * 60).alpha).assertEqual(0.4);
      expect(stubTint(comfort(false, false), 23 * 60).alpha).assertEqual(0);
      expect(stubMinutesToChange(comfort(true, true), 20 * 60)).assertEqual(60);
      expect(stubMinutesToChange(comfort(true, false), 20 * 60)).assertNull();
    });

    it('einkModeHasItsOwnColors', 0, () => {
      expect(inkColors(EINK_COLOR_MODE).onSurface).assertEqual(eink.onSurface);
      expect(inkColors(EINK_COLOR_MODE).outline).assertEqual(eink.outline);
    });
  });
}
