// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DeviceSettings } from '../common/DeviceSettings';
import { SyncView } from '../core/SyncModel';
import { stalled } from './SyncChoice';

/** The notification of "Tell me when sync stops". */
const STOP_NOTICE_ID: number = 7007;

/**
 * Flow 7, Options, "Tell me when sync stops": while the app runs, a notification once per stop when
 * changes have waited a day without a sync. Off in Sync and devices › Options.
 */
export function checkSyncStop(context: common.Context, v: SyncView): void {
  if (!DeviceSettings.syncStopAlert() || !stalled(v, Date.now())) {
    return;
  }
  if (DeviceSettings.syncStopNotifiedFor() === `${v.lastSyncedMs}`) {
    return;
  }
  DeviceSettings.setSyncStopNotifiedFor(v.lastSyncedMs);
  try {
    const title = context.resourceManager.getStringSync($r('app.string.sync_stop_title').id);
    const text = context.resourceManager.getStringSync($r('app.string.sync_stop_text').id);
    const request: notificationManager.NotificationRequest = {
      id: STOP_NOTICE_ID,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: text }
      },
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION
    };
    notificationManager.publish(request).catch(() => {
      // Notifications are off for the app: nothing to tell.
    });
  } catch (e) {
    hilog.warn(0x0000, 'Inkstead', 'sync stop notice failed: %{public}s', JSON.stringify(e));
  }
}
