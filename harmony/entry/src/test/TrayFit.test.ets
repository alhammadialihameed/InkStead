// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { trayFit, trayWidth } from '../main/ets/editor/TrayFit';

const PHONE: string[] = ['ballpoint', 'fountain', 'pencil', 'highlighter', 'art', 'eraser', 'lasso'];

export default function trayFitTest() {
  describe('TrayFit', () => {
    it('everythingFitsOnAWideWindow', 0, () => {
      const fit = trayFit(900, PHONE, 'ballpoint', 3);
      expect(fit.tools.length).assertEqual(7);
      expect(fit.ruler).assertTrue();
      expect(fit.colors).assertEqual(3);
      expect(fit.hidden.length).assertEqual(0);
    });

    it('aPhoneKeepsTheEverydayToolsAt48', 0, () => {
      // 360 vp window, 12 vp margin each side.
      const fit = trayFit(336, PHONE, 'ballpoint', 3);
      expect(fit.tools.join(',')).assertEqual('ballpoint,highlighter,eraser,lasso');
      expect(fit.ruler).assertFalse();
      expect(fit.colors).assertEqual(0);
      expect(fit.hidden.join(',')).assertEqual('fountain,pencil,art');
      expect(fit.gap).assertEqual(4);
      expect(trayWidth(6, false, 4) <= 336).assertTrue();
    });

    it('theCurrentToolStaysOnTheTray', 0, () => {
      const fit = trayFit(400, PHONE, 'pencil', 3);
      expect(fit.tools.indexOf('pencil') >= 0).assertTrue();
      expect(fit.hidden.indexOf('pencil') < 0).assertTrue();
    });

    it('noRoomGivenMeansNoLimit', 0, () => {
      expect(trayFit(0, PHONE, 'ballpoint', 3).hidden.length).assertEqual(0);
    });
  });
}
