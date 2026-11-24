// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { StubLibrary } from '../main/ets/core/StubCore';
import { SystemSearchSetting } from '../main/ets/search/SystemSearchSetting';

/** ORG-08: the per-library switch for titles in system search. */
export default function systemSearchSettingTest() {
  describe('SystemSearchSetting', () => {
    it('onByDefaultAndOffIsKept', 0, () => {
      const lib = new StubLibrary();
      expect(SystemSearchSetting.isOn(lib)).assertTrue();
      SystemSearchSetting.setOn(lib, false);
      expect(SystemSearchSetting.isOn(lib)).assertFalse();
      expect(SystemSearchSetting.indexedTitles(lib).length).assertEqual(0);
      SystemSearchSetting.setOn(lib, true);
      expect(SystemSearchSetting.isOn(lib)).assertTrue();
    });
  });
}
