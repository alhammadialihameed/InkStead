// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { reminderParts } from '../common/SettingsChoices';
import { errorText } from '../core/CoreBridge';
import { DeviceStore } from '../knowledge/DeviceStore';

const ID_KEY = 'study.reminderId';
const TIME_KEY = 'study.reminderPublished';

/**
 * Settings › Study › Daily reminder (flow 8, LRN-05): one alarm reminder through
 * reminderAgentManager that repeats every day at the chosen time and asks to study; tapping it
 * opens the app. The setting follows you; each device publishes its own reminder, when the
 * setting changes here and each time the app comes to the front (so a time set on another device
 * takes over).
 */
export class StudyReminder {
  private static busy: boolean = false;

  /** Brings the system's reminder in step with Settings: published, moved or cancelled. */
  static async apply(context: common.UIAbilityContext): Promise<void> {
    if (StudyReminder.busy) {
      return;
    }
    StudyReminder.busy = true;
    try {
      const time = AppSettings.studyReminder();
      const published = DeviceStore.get(context, TIME_KEY, '');
      const id = Number(DeviceStore.get(context, ID_KEY, '-1'));
      if (published === time && (time === '' || await StudyReminder.valid(id))) {
        return;
      }
      if (id >= 0) {
        try {
          await reminderAgentManager.cancelReminder(id);
        } catch (e) {
          // Already gone.
        }
      }
      DeviceStore.put(context, ID_KEY, '-1');
      DeviceStore.put(context, TIME_KEY, '');
      if (time === '') {
        return;
      }
      const next = await reminderAgentManager.publishReminder(StudyReminder.request(context, time));
      DeviceStore.put(context, ID_KEY, `${next}`);
      DeviceStore.put(context, TIME_KEY, time);
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'study reminder not published: %{public}s', errorText(e));
    } finally {
      StudyReminder.busy = false;
    }
  }

  /** Asks for notifications when the reminder is turned on; false when they stay off. */
  static async allowed(context: common.UIAbilityContext): Promise<boolean> {
    try {
      if (await notificationManager.isNotificationEnabled()) {
        return true;
      }
      await notificationManager.requestEnableNotification(context);
      return await notificationManager.isNotificationEnabled();
    } catch (e) {
      return false;
    }
  }

  private static async valid(id: number): Promise<boolean> {
    if (id < 0) {
      return false;
    }
    try {
      const list: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
      return list.some((r: reminderAgentManager.ReminderInfo) => r.reminderId === id);
    } catch (e) {
      return false;
    }
  }

  private static request(context: common.UIAbilityContext, time: string): reminderAgentManager.ReminderRequestAlarm {
    const parts = reminderParts(time);
    return {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_ALARM,
      hour: parts[0],
      minute: parts[1],
      daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
      wantAgent: {
        pkgName: context.abilityInfo.bundleName,
        abilityName: context.abilityInfo.name
      },
      title: context.resourceManager.getStringByNameSync('study_reminder_title'),
      content: context.resourceManager.getStringByNameSync('study_reminder_body'),
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      groupId: 'inkstead-study'
    };
  }
}
