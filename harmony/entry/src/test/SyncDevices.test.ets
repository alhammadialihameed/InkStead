// SPDX-License-Identifier: GPL-3.0-or-later

import { describe, expect, it } from '@ohos/hypium';
import { DeviceInfo } from 'libinkstead_ohos.so';
import { addDeviceWay, onlyThisDevice, onlyThisKey } from '../main/ets/sync/AddDeviceWay';

function device(id: string, thisDevice: boolean): DeviceInfo {
  return { id: id, name: id, platform: 'harmonyos', lastSeenMs: 0, thisDevice: thisDevice };
}

export default function syncDevicesTest() {
  describe('SyncDevices', () => {
    it('aCloudAloneAddsThroughThatCloud', 0, () => {
      expect(addDeviceWay(['googledrive'])).assertEqual('googledrive');
      expect(addDeviceWay(['dropbox', 'onedrive'])).assertEqual('onedrive');
      expect(addDeviceWay(['webdav'])).assertEqual('webdav');
    });

    it('aServerOrTheSameWiFiShowsTheCode', 0, () => {
      expect(addDeviceWay(['server'])).assertEqual('');
      expect(addDeviceWay(['lan'])).assertEqual('');
      expect(addDeviceWay(['googledrive', 'lan'])).assertEqual('');
      expect(addDeviceWay([])).assertEqual('');
    });

    it('devicesSaysWhenThisDeviceIsAlone', 0, () => {
      expect(onlyThisDevice([device('a', true)])).assertTrue();
      expect(onlyThisDevice([device('a', true), device('b', false)])).assertFalse();
      expect(onlyThisDevice([])).assertFalse();
      expect(onlyThisKey('phone')).assertEqual('sync_only_this_phone');
      expect(onlyThisKey('tablet')).assertEqual('sync_only_this_tablet');
      expect(onlyThisKey('2in1')).assertEqual('sync_only_this_computer');
    });
  });
}
