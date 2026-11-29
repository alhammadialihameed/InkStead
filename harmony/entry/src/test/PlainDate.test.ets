// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { PLAIN_DATES, plainDateText } from '../main/ets/tasks/PlainDate';

export default function plainDateTest() {
  describe('PlainDate', () => {
    it('aTypedDateBecomesThePlainDate', 0, () => {
      expect(plainDateText('2026-11-30', null)).assertEqual('2026-11-30');
      expect(plainDateText('2026-11-30', '')).assertEqual('2026-11-30');
      // With the time that was said.
      expect(plainDateText('2026-11-30', '09:00')).assertEqual('2026-11-30 09:00');
      // Neither a Tasks plugin date nor a Dataview field.
      expect(plainDateText('2026-11-30', null).indexOf('📅')).assertEqual(-1);
      expect(PLAIN_DATES).assertEqual('plain');
    });
  });
}
