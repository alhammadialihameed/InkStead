// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { Reminder } from 'libinkstead_ohos.so';
import {
  decodeState,
  encodeState,
  HARMONY_REMINDER_LIMIT,
  markHandled,
  missedSince,
  planReminders,
  ReminderState,
  Scheduled,
  upcoming
} from './ReminderPlan';

const TAG = 'Inkstead';
const STORE = 'reminders';
const KEY = 'state';
/** System snooze when the person picks "Later" in the notification. */
const SNOOZE_SECONDS = 10 * 60;
/** Parameters the notification passes back to EntryAbility (see capture/IntentRouter.ets). */
export const REMINDER_ACTION = 'inksteadReminderAction';
export const REMINDER_TASK = 'inksteadReminderTask';

/**
 * Task reminders through reminderAgentManager (LRN-02, reminders table in 06): the next 25 are
 * published as calendar reminders with "Done" and "Later" buttons; tapping opens the task. The
 * schedule is brought in step when the app starts, comes to the foreground, and after any task
 * change. Ids and handled reminders are kept in app preferences (per device, not synced).
 */
export class ReminderScheduler {
  private static busy: boolean = false;
  private static again: boolean = false;
  /** Whether the custom "Done" button is accepted on this system (it may be system-only). */
  private static customDone: boolean = true;

  private static store(context: common.Context): preferences.Preferences | undefined {
    try {
      return preferences.getPreferencesSync(context, { name: STORE });
    } catch (e) {
      return undefined;
    }
  }

  static state(context: common.Context): ReminderState {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return new ReminderState();
    }
    return decodeState(s.getSync(KEY, '') as string);
  }

  static save(context: common.Context, state: ReminderState): void {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return;
    }
    try {
      s.putSync(KEY, encodeState(state));
      s.flush();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'reminder state not saved: %{public}s', errorText(e));
    }
  }

  /** Asks once for notifications; the Tasks screen shows a banner while they are off. */
  static async notificationsAllowed(context: common.UIAbilityContext, ask: boolean): Promise<boolean> {
    try {
      const on = await notificationManager.isNotificationEnabled();
      if (on || !ask) {
        return on;
      }
      await notificationManager.requestEnableNotification(context);
      return await notificationManager.isNotificationEnabled();
    } catch (e) {
      return false;
    }
  }

  /** Brings the system's reminders in step with the library. Safe to call often. */
  static async sync(context: common.UIAbilityContext): Promise<void> {
    if (ReminderScheduler.busy) {
      ReminderScheduler.again = true;
      return;
    }
    ReminderScheduler.busy = true;
    try {
      const now = Date.now();
      const all = Knowledge.of(context).reminders(now, 200);
      const state = ReminderScheduler.state(context);
      const valid = await ReminderScheduler.validIds();
      // Reminders the system no longer has (fired, dismissed) are not counted as scheduled.
      state.scheduled = state.scheduled.filter((s: Scheduled) => valid.has(s.systemId) && s.fireAtMs > now);
      const diff = planReminders(upcoming(all, now, HARMONY_REMINDER_LIMIT), state.scheduled);
      for (const c of diff.cancel) {
        try {
          await reminderAgentManager.cancelReminder(c.systemId);
        } catch (e) {
          hilog.warn(0x0000, TAG, 'cancelReminder failed: %{public}s', errorText(e));
        }
      }
      const kept: Scheduled[] = diff.keep.slice();
      for (const r of diff.add) {
        const id = await ReminderScheduler.publish(context, r);
        if (id >= 0) {
          const s = new Scheduled();
          s.stableId = r.id;
          s.systemId = id;
          s.fireAtMs = r.fireAtMs;
          s.taskId = r.taskId;
          kept.push(s);
        }
      }
      state.scheduled = kept;
      ReminderScheduler.save(context, state);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'reminder sync failed: %{public}s', errorText(e));
    } finally {
      ReminderScheduler.busy = false;
    }
    if (ReminderScheduler.again) {
      ReminderScheduler.again = false;
      await ReminderScheduler.sync(context);
    }
  }

  /** Reminders that fired while the app was not looking and were not handled (one summary). */
  static missed(context: common.UIAbilityContext): Reminder[] {
    try {
      const now = Date.now();
      const all = Knowledge.of(context).reminders(now - 7 * 86400000, 500);
      const state = ReminderScheduler.state(context);
      return missedSince(all, state, now);
    } catch (e) {
      return [];
    }
  }

  /** Remembers when the app last looked; the missed list starts from here next time. */
  static checked(context: common.UIAbilityContext): void {
    const state = ReminderScheduler.state(context);
    state.lastCheckMs = Date.now();
    ReminderScheduler.save(context, state);
  }

  static handled(context: common.UIAbilityContext, reminderId: string): void {
    const state = ReminderScheduler.state(context);
    markHandled(state, reminderId);
    ReminderScheduler.save(context, state);
  }

  private static async validIds(): Promise<Set<number>> {
    const out = new Set<number>();
    try {
      const list: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
      for (const info of list) {
        out.add(info.reminderId);
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'getValidReminders failed: %{public}s', errorText(e));
    }
    return out;
  }

  private static request(context: common.UIAbilityContext, r: Reminder,
    customDone: boolean): reminderAgentManager.ReminderRequestCalendar {
    const d = new Date(r.fireAtMs);
    const bundle = context.abilityInfo.bundleName;
    const ability = context.abilityInfo.name;
    const done: reminderAgentManager.ActionButton = customDone ? {
      title: context.resourceManager.getStringByNameSync('kn_done'),
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CUSTOM,
      wantAgent: {
        pkgName: bundle,
        abilityName: ability,
        parameters: { inksteadReminderAction: 'done', inksteadReminderTask: r.taskId, inksteadReminderId: r.id }
      }
    } : {
      title: context.resourceManager.getStringByNameSync('kn_dismiss'),
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_CLOSE
    };
    const later: reminderAgentManager.ActionButton = {
      title: context.resourceManager.getStringByNameSync('kn_later'),
      type: reminderAgentManager.ActionButtonType.ACTION_BUTTON_TYPE_SNOOZE
    };
    return {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: d.getFullYear(),
        month: d.getMonth() + 1,
        day: d.getDate(),
        hour: d.getHours(),
        minute: d.getMinutes(),
        second: 0
      },
      actionButton: [done, later],
      wantAgent: {
        pkgName: bundle,
        abilityName: ability,
        parameters: { inksteadReminderAction: 'open', inksteadReminderTask: r.taskId, inksteadReminderId: r.id }
      },
      title: r.title,
      content: r.body,
      snoozeTimes: 3,
      timeInterval: SNOOZE_SECONDS,
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      groupId: 'inkstead-tasks'
    };
  }

  private static async publish(context: common.UIAbilityContext, r: Reminder): Promise<number> {
    if (ReminderScheduler.customDone) {
      try {
        return await reminderAgentManager.publishReminder(ReminderScheduler.request(context, r, true));
      } catch (e) {
        // A custom button can be refused; fall back to Dismiss and Later for the rest of the run.
        ReminderScheduler.customDone = false;
        hilog.info(0x0000, TAG, 'custom Done button refused: %{public}s', (e as BusinessError).message);
      }
    }
    try {
      return await reminderAgentManager.publishReminder(ReminderScheduler.request(context, r, false));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'publishReminder failed: %{public}s', errorText(e));
      return -1;
    }
  }
}
