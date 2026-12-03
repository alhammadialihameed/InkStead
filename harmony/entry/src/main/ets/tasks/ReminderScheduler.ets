// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { Knowledge } from '../knowledge/KnowledgeCore';
import { AppLockCenter } from '../encryption/AppLockCenter';
import { Reminder } from 'libinkstead_ohos.so';
import {
  decodeState,
  encodeState,
  markHandled,
  missedSince,
  ReminderLook,
  reminderLook,
  ReminderState,
  ReminderStore,
  ReminderSystem,
  syncReminders
} from './ReminderPlan';

const TAG = 'Inkstead';
const STORE = 'reminders';
const KEY = 'state';
/**
 * Set by older versions while focus mode held the reminders back, after they had cancelled them. Read once, to publish
 * every reminder again, then cleared (REM-3).
 */
const HELD = 'held';
/** System snooze when the person picks "Later" in the notification. */
const SNOOZE_SECONDS = 10 * 60;
/** Parameters the notification passes back to EntryAbility (see capture/IntentRouter.ets). */
export const REMINDER_ACTION = 'inksteadReminderAction';
export const REMINDER_TASK = 'inksteadReminderTask';

/** The system's reminder agent, for syncReminders. */
class AgentSystem implements ReminderSystem {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  validIds(): Promise<Set<number> | undefined> {
    return ReminderScheduler.validIdsNow();
  }

  async cancel(systemId: number): Promise<void> {
    try {
      await reminderAgentManager.cancelReminder(systemId);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'cancelReminder failed: %{public}s', errorText(e));
    }
  }

  publish(r: Reminder, look: ReminderLook): Promise<number> {
    return ReminderScheduler.publishNow(this.context, r, look);
  }
}

/** This device's preferences, for syncReminders. */
class PrefsStore implements ReminderStore {
  private context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  state(): ReminderState | undefined {
    return ReminderScheduler.state(this.context);
  }

  save(state: ReminderState): boolean {
    return ReminderScheduler.save(this.context, state);
  }

  held(): boolean {
    return ReminderScheduler.heldByOlderVersion(this.context);
  }

  clearHeld(): void {
    ReminderScheduler.clearHeld(this.context);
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

  /** The stored state, or undefined when it can't be read: then nothing is changed or saved over it (1034-6). */
  static state(context: common.Context): ReminderState | undefined {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return undefined;
    }
    try {
      const raw = s.getSync(KEY, '');
      return typeof raw === 'string' ? decodeState(raw) : undefined;
    } catch (e) {
      return undefined;
    }
  }

  /** True while this device's saved reminder list can't be read: no new reminder is set until it can (1034-6). */
  static stateUnreadable(context: common.Context): boolean {
    return ReminderScheduler.state(context) === undefined;
  }

  /** False when it couldn't be saved. */
  static save(context: common.Context, state: ReminderState): boolean {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return false;
    }
    try {
      s.putSync(KEY, encodeState(state));
      s.flush();
      return true;
    } catch (e) {
      hilog.warn(0x0000, TAG, 'reminder state not saved: %{public}s', errorText(e));
      return false;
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
      // While the app lock is on they are published without their text (UI-26).
      const look = reminderLook(AppLockCenter.value().on);
      // Focus mode never takes reminders away (REM-3); an older version's hold ends once all are back (R17-1).
      await syncReminders(new AgentSystem(context), new PrefsStore(context), all, now, look);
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

  /** Focus mode began. Its reminders stay with the system (REM-3), so this only brings them in step. */
  static hold(context: common.UIAbilityContext): void {
    ReminderScheduler.sync(context);
  }

  /** Focus mode ended. */
  static release(context: common.UIAbilityContext): void {
    ReminderScheduler.sync(context);
  }

  static heldByOlderVersion(context: common.Context): boolean {
    const s = ReminderScheduler.store(context);
    return s !== undefined && s.getSync(HELD, false) === true;
  }

  static clearHeld(context: common.Context): void {
    const s = ReminderScheduler.store(context);
    if (s === undefined) {
      return;
    }
    try {
      s.putSync(HELD, false);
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
      return state === undefined ? [] : missedSince(all, state, now);
    } catch (e) {
      return [];
    }
  }

  /** Remembers when the app last looked; the missed list starts from here next time. */
  static checked(context: common.UIAbilityContext): void {
    const state = ReminderScheduler.state(context);
    if (state === undefined) {
      return;
    }
    state.lastCheckMs = Date.now();
    ReminderScheduler.save(context, state);
  }

  static handled(context: common.UIAbilityContext, reminderId: string): void {
    const state = ReminderScheduler.state(context);
    if (state === undefined) {
      return;
    }
    markHandled(state, reminderId);
    ReminderScheduler.save(context, state);
  }

  /** The ids the system has, or undefined when it couldn't say. */
  static async validIdsNow(): Promise<Set<number> | undefined> {
    const out = new Set<number>();
    try {
      const list: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
      for (const info of list) {
        out.add(info.reminderId);
      }
    } catch (e) {
      hilog.warn(0x0000, TAG, 'getValidReminders failed: %{public}s', errorText(e));
      return undefined;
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

  static async publishNow(context: common.UIAbilityContext, r: Reminder, look: ReminderLook): Promise<number> {
    try {
      return await reminderAgentManager.publishReminder(ReminderScheduler.request(context, r, look));
    } catch (e) {
      hilog.warn(0x0000, TAG, 'publishReminder failed: %{public}s', errorText(e));
      return -1;
    }
  }
}
