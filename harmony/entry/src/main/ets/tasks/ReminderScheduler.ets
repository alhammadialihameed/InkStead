// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText, isLibraryOpen } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { Reminder } from 'libinkstead_ohos.so';
import {
  decodeState,
  encodeState,
  HARMONY_REMINDER_LIMIT,
  markHandled,
  missedSince,
  planReminders,
  ReminderLook,
  reminderLook,
  ReminderState,
  Scheduled,
  upcoming
} from './ReminderPlan';

const TAG = 'Inkstead';
const STORE = 'reminders';
const KEY = 'state';
/** True while focus mode holds the reminders back. */
const HELD = 'held';
/** System snooze when the person picks "Later" in the notification. */
const SNOOZE_SECONDS = 10 * 60;
/** Parameters the notification passes back to EntryAbility (see capture/IntentRouter.ets). */
export const REMINDER_ACTION = 'inksteadReminderAction';
export const REMINDER_TASK = 'inksteadReminderTask';

/** A foreground notification can arrive before the first library open. Leave that open to the main window. */
export async function syncRemindersWhenOpen(sync: () => Promise<void>): Promise<void> {
  if (isLibraryOpen()) {
    await sync();
  }
}

/**
 * Task reminders through reminderAgentManager (LRN-02, reminders table in 06): the next 25 are
 * published as calendar reminders with "Dismiss" and "Later" buttons; tapping opens the task. The
 * schedule is brought in step when the app starts, comes to the foreground, and after any task
 * change. Ids and handled reminders are kept in app preferences (per device, not synced).
 */
export class ReminderScheduler {
  private static busy: boolean = false;
  private static again: boolean = false;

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
    await syncRemindersWhenOpen(() => ReminderScheduler.syncOpenLibrary(context));
  }

  private static async syncOpenLibrary(context: common.UIAbilityContext): Promise<void> {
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
      // In focus mode (LRN-10) reminders wait: none stays published until it ends.
      const held = ReminderScheduler.isHeld(context);
      // While the app lock is on they are published without their text; a change of the lock publishes all again.
      const look = reminderLook(AppLockCenter.value().on);
      const republish = state.hidden !== look.hidesText;
      const diff = planReminders(held ? [] : upcoming(all, now, HARMONY_REMINDER_LIMIT), state.scheduled, republish);
      for (const c of diff.cancel) {
        try {
          await reminderAgentManager.cancelReminder(c.systemId);
        } catch (e) {
          hilog.warn(0x0000, TAG, 'cancelReminder failed: %{public}s', errorText(e));
        }
      }
      const kept: Scheduled[] = diff.keep.slice();
      for (const r of diff.add) {
        const id = await ReminderScheduler.publish(context, r, look);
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
      state.hidden = look.hidesText;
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

  /** Focus mode began: task reminders wait until it ends. */
  static hold(context: common.UIAbilityContext): void {
    ReminderScheduler.setHeld(context, true);
    ReminderScheduler.sync(context);
  }

  /** Focus mode ended: the reminders come back, and the ones it held show as missed. */
  static release(context: common.UIAbilityContext): void {
    ReminderScheduler.setHeld(context, false);
    ReminderScheduler.sync(context);
  }

  private static isHeld(context: common.Context): boolean {
    const s = ReminderScheduler.store(context);
    return s !== undefined && s.getSync(HELD, false) === true;
  }

  private static setHeld(context: common.Context, held: boolean): void {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return;
    }
    try {
      s.putSync(HELD, held);
      s.flush();
    } catch (e) {
      hilog.warn(0x0000, TAG, 'reminder hold not saved: %{public}s', errorText(e));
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
    look: ReminderLook): reminderAgentManager.ReminderRequestCalendar {
    const d = new Date(r.fireAtMs);
    const bundle = context.abilityInfo.bundleName;
    const ability = context.abilityInfo.name;
    // ACTION_BUTTON_TYPE_CUSTOM (a "Done" button with its own wantAgent) is a system API and is
    // not in the public SDK, so the notification offers Dismiss and Later; tapping it opens the task.
    const done: reminderAgentManager.ActionButton = {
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
      // With the app lock on: no buttons (Dismiss and Later would act without the unlock); a tap opens the task
      // after it.
      actionButton: look.buttons ? [done, later] : [],
      wantAgent: {
        pkgName: bundle,
        abilityName: ability,
        parameters: { inksteadReminderAction: 'open', inksteadReminderTask: r.taskId, inksteadReminderId: r.id }
      },
      // With the app lock on the lock screen shows "Reminder" only, without the task.
      title: look.hidesText ? context.resourceManager.getStringByNameSync('applock_reminder_public') : r.title,
      content: look.hidesText ? '' : r.body,
      snoozeTimes: 3,
      timeInterval: SNOOZE_SECONDS,
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      groupId: 'inkstead-tasks'
    };
  }

  private static async publish(context: common.UIAbilityContext, r: Reminder, look: ReminderLook): Promise<number> {
    try {
      return await reminderAgentManager.publishReminder(ReminderScheduler.request(context, r, look));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'publishReminder failed: %{public}s', errorText(e));
      return -1;
    }
  }
}
