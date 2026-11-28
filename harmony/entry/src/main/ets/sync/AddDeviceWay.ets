// SPDX-License-Identifier: GPL-3.0-or-later

import { DeviceInfo } from 'libinkstead_ohos.so';

/**
 * How Add a device adds one (Ali's beta: "I can't add another device or see that it was added").
 * Without a server the core offers the code over the local network only, so a library that syncs
 * only through a cloud folder adds a device through that folder: the new device asks with "Join
 * through your own cloud" (SYN-29) and this one says yes. As on the iPad (AddDeviceWay). Pure.
 */

/** The clouds in the order Add a device names them when several are on. */
export const CLOUD_ORDER: string[] = ['googledrive', 'onedrive', 'dropbox', 'webdav'];

/** '' for the code (a server, the same Wi-Fi, or nothing), else the cloud a device joins through. */
export function addDeviceWay(transports: string[]): string {
  if (transports.indexOf('server') >= 0 || transports.indexOf('lan') >= 0) {
    return '';
  }
  for (const cloud of CLOUD_ORDER) {
    if (transports.indexOf(cloud) >= 0) {
      return cloud;
    }
  }
  return '';
}

/** Whether this device is the only one so far ("Only this phone so far…"); not while the list is empty. */
export function onlyThisDevice(devices: DeviceInfo[]): boolean {
  return devices.length === 1 && devices[0].thisDevice;
}

/** The "Only this … so far" line for this device type: 'phone', 'tablet' or '2in1'. */
export function onlyThisKey(deviceType: string): string {
  return deviceType === 'phone' ? 'sync_only_this_phone' :
    deviceType === '2in1' ? 'sync_only_this_computer' : 'sync_only_this_tablet';
}
