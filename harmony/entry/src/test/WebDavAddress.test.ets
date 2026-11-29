// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { addressToEdit, showsEditAddress, WebDavAddress } from '../main/ets/backup/WebDavAddress';

/** #877 on HarmonyOS: "Edit address" after the core refused a plain http:// address. */
export default function webDavAddressTest() {
  describe('WebDavAddress', () => {
    it('editAddressShowsOnlyForTheRefusalWhileNothingRuns', 0, () => {
      expect(showsEditAddress(true, '', false)).assertTrue();
      // Not for another failure, not while it connects, not after a Nextcloud sign-in failed since.
      expect(showsEditAddress(false, '', false)).assertFalse();
      expect(showsEditAddress(true, '', true)).assertFalse();
      expect(showsEditAddress(true, 'timed out', false)).assertFalse();
    });

    it('editAddressPutsBackTheAttemptElseTheRunningSyncs', 0, () => {
      const attempt = new WebDavAddress('http://cloud.example.org/dav', 'ali');
      const running = new WebDavAddress('http://nas.example.org/dav', 'sam');
      expect(addressToEdit(attempt, running)?.url ?? '').assertEqual('http://cloud.example.org/dav');
      expect(addressToEdit(undefined, running)?.user ?? '').assertEqual('sam');
      expect(addressToEdit(new WebDavAddress('', ''), running)?.url ?? '').assertEqual('http://nas.example.org/dav');
      // Nothing to put back: the form only switches to Other WebDAV.
      expect(addressToEdit(undefined, undefined) === undefined).assertTrue();
    });
  });
}
