// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { dayOfYear, isSouthern, sunTimes } from '../main/ets/common/SunTimes';

export default function sunTimesTest() {
  describe('SunTimes', () => {
    it('summerEveningsAreLaterThanWinterOnes', 0, () => {
      // Amsterdam's zone (UTC+1, +2 in summer) at 45° north: about 20:30 and 16:50.
      const june = sunTimes(172, 120, 60, false);
      const december = sunTimes(355, 60, 0, false);
      expect(june.sunset > december.sunset).assertTrue();
      expect(june.sunrise < december.sunrise).assertTrue();
      expect(Math.abs(june.sunset - (20 * 60 + 30)) < 60).assertTrue();
      expect(Math.abs(december.sunset - (16 * 60 + 50)) < 60).assertTrue();
    });

    it('theSouthHasItsSummerInDecember', 0, () => {
      expect(isSouthern('Australia/Sydney')).assertTrue();
      expect(isSouthern('Europe/Amsterdam')).assertFalse();
      const december = sunTimes(355, 660, 60, true);
      const june = sunTimes(172, 600, 0, true);
      expect(december.sunset > june.sunset).assertTrue();
    });

    it('countsTheDaysOfTheYear', 0, () => {
      expect(dayOfYear(new Date(2026, 0, 1))).assertEqual(1);
      expect(dayOfYear(new Date(2026, 11, 31))).assertEqual(365);
    });
  });
}
