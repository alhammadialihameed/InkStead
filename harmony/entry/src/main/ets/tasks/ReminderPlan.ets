// SPDX-License-Identifier: GPL-3.0-or-later

import { Reminder } from 'libinkstead_ohos.so';

// Keeping the system's reminders in step with the library (LRN-02, reminders table in 06):
// HarmonyOS allows 30 valid reminders per app; tasks get the next 25 and 5 stay free for the
// study timer. The core hands over the list with stable ids; this works out what to cancel and
// what to publish, and keeps the per-device state (scheduled ids, missed, snoozed) as JSON in
// app-private preferences. Pure code, unit tested.

export const HARMONY_REMINDER_LIMIT: number = 25;

/** A reminder this device has published to the system. */
export class Scheduled {
  stableId: string = '';
  /** The id reminderAgentManager returned. */
  systemId: number = -1;
  fireAtMs: number = 0;
  taskId: string = '';
}

export class ReminderDiff {
  cancel: Scheduled[] = [];
  add: Reminder[] = [];
  keep: Scheduled[] = [];
}

/**
 * The reminders the system should have now. Focus mode doesn't change this (REM-3): a reminder taken away while focus
 * mode is on would never ring if the app ended before focus mode did. `focusHeld` is a parameter only so that the rule
 * is plain and tested. Plain logic.
 */
export function wantedReminders(all: Reminder[], nowMs: number, focusHeld: boolean): Reminder[] {
  return upcoming(all, nowMs, HARMONY_REMINDER_LIMIT);
}

/** The next `limit` reminders after `nowMs`, by time. */
export function upcoming(all: Reminder[], nowMs: number, limit: number): Reminder[] {
  return all.filter((r: Reminder) => r.fireAtMs > nowMs)
    .sort((a: Reminder, b: Reminder) => a.fireAtMs !== b.fireAtMs ? a.fireAtMs - b.fireAtMs : (a.id < b.id ? -1 : 1))
    .slice(0, limit);
}

/**
 * What a reminder shows and offers while the app lock is on (UI-26, security review): no task text where the lock
 * screen shows it, only "Reminder", and no Dismiss or Later; tapping it opens the task after the unlock.
 */
export class ReminderLook {
  hidesText: boolean = false;
  buttons: boolean = true;
}

export function reminderLook(appLockOn: boolean): ReminderLook {
  const look = new ReminderLook();
  look.hidesText = appLockOn;
  look.buttons = !appLockOn;
  return look;
}

/**
 * What to change so that the system has exactly `desired` (never the same reminder twice). With `republish`
 * (the app lock was turned on or off since they were published) every reminder is published again in the new look.
 */
export function planReminders(desired: Reminder[], scheduled: Scheduled[], republish: boolean = false): ReminderDiff {
  const diff = new ReminderDiff();
  if (republish) {
    diff.cancel = scheduled.slice();
    diff.add = desired.slice();
    return diff;
  }
  const wanted = new Set<string>(desired.map((r: Reminder) => r.id));
  const have = new Set<string>();
  for (const s of scheduled) {
    if (wanted.has(s.stableId) && !have.has(s.stableId)) {
      diff.keep.push(s);
      have.add(s.stableId);
    } else {
      diff.cancel.push(s);
    }
  }
  for (const r of desired) {
    if (!have.has(r.id)) {
      diff.add.push(r);
    }
  }
  return diff;
}

/** Per-device reminder state (not synced; ARCHITECTURE keeps it out of the library). */
export class ReminderState {
  scheduled: Scheduled[] = [];
  /** Stable ids handled with Done or Later, so they are not counted as missed. */
  handled: string[] = [];
  /** When the app last looked, to find reminders that fired while the device was off. */
  lastCheckMs: number = 0;
  /** The scheduled reminders were published without their text (the app lock was on). */
  hidden: boolean = false;
}

export function encodeState(s: ReminderState): string {
  return JSON.stringify(s);
}

/**
 * The stored state. Nothing stored is an empty state; a stored state that can't be read is undefined (1034-6), so
 * nothing is planned, cancelled or saved over it on a guess.
 */
export function decodeState(json: string): ReminderState | undefined {
  const s = new ReminderState();
  if (json.trim().length === 0) {
    return s;
  }
  try {
    const o = JSON.parse(json) as ReminderState;
    if (Array.isArray(o.scheduled)) {
      for (const x of o.scheduled) {
        const sc = new Scheduled();
        sc.stableId = typeof x.stableId === 'string' ? x.stableId : '';
        sc.systemId = typeof x.systemId === 'number' ? x.systemId : -1;
        sc.fireAtMs = typeof x.fireAtMs === 'number' ? x.fireAtMs : 0;
        sc.taskId = typeof x.taskId === 'string' ? x.taskId : '';
        if (sc.stableId.length > 0) {
          s.scheduled.push(sc);
        }
      }
    }
    s.handled = Array.isArray(o.handled) ? o.handled.filter((h: string) => typeof h === 'string').slice(-500) : [];
    s.lastCheckMs = typeof o.lastCheckMs === 'number' ? o.lastCheckMs : 0;
    s.hidden = o.hidden === true;
  } catch (e) {
    return undefined;
  }
  return s;
}

/**
 * Reminders that were due between the last check and now and were not handled: the device was
 * off or the app was not running (LRN-02 edge case: one summary notification).
 */
export function missedSince(all: Reminder[], state: ReminderState, nowMs: number): Reminder[] {
  if (state.lastCheckMs <= 0) {
    return [];
  }
  const handled = new Set<string>(state.handled);
  return all.filter((r: Reminder) => r.fireAtMs > state.lastCheckMs && r.fireAtMs <= nowMs && !handled.has(r.id));
}

/** Records a reminder as handled (Done or Later), keeping the list short. */
export function markHandled(state: ReminderState, id: string): void {
  if (state.handled.indexOf(id) < 0) {
    state.handled.push(id);
  }
  if (state.handled.length > 500) {
    state.handled = state.handled.slice(state.handled.length - 500);
  }
  state.scheduled = state.scheduled.filter((s: Scheduled) => s.stableId !== id);
}

/** What a sync needs from the system's reminder agent. Neither call throws. */
export interface ReminderSystem {
  /** The ids the system still has, or undefined when it couldn't say. */
  validIds(): Promise<Set<number> | undefined>;
  cancel(systemId: number): Promise<void>;
  /** The system's id, or -1 when it couldn't be published. */
  publish(r: Reminder, look: ReminderLook): Promise<number>;
}

/** This device's reminder state. */
export interface ReminderStore {
  /** The stored state, or undefined when it can't be read. */
  state(): ReminderState | undefined;
  /** False when it couldn't be saved. */
  save(state: ReminderState): boolean;
  /** An older version's focus hold, which had cancelled the reminders. */
  held(): boolean;
  clearHeld(): void;
}

/**
 * Brings the system's reminders in step with `all`. Focus mode never empties the plan (REM-3). An older version's hold
 * is cleared only once the state with every reminder published is saved (R17-1); a reminder that couldn't be published
 * is wanted again at the next sync. When the system can't say which reminders it has, nothing is cancelled, published
 * or saved: that sync is skipped. The same when this device's stored state can't be read. Plain logic.
 */
export async function syncReminders(system: ReminderSystem, store: ReminderStore, all: Reminder[], nowMs: number,
  look: ReminderLook): Promise<void> {
  const valid = await system.validIds();
  if (valid === undefined) {
    return;
  }
  const state = store.state();
  if (state === undefined) {
    // 1034-6: the ids already published aren't known, so nothing is published again, cancelled or saved over them.
    return;
  }
  // Reminders the system no longer has (fired, dismissed) are not counted as scheduled.
  state.scheduled = state.scheduled.filter((s: Scheduled) => valid.has(s.systemId) && s.fireAtMs > nowMs);
  const held = store.held();
  // A change of the app lock's look publishes all again.
  const republish = state.hidden !== look.hidesText;
  const diff = planReminders(wantedReminders(all, nowMs, held), state.scheduled, republish);
  for (const c of diff.cancel) {
    await system.cancel(c.systemId);
  }
  const kept: Scheduled[] = diff.keep.slice();
  for (const r of diff.add) {
    const id = await system.publish(r, look);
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
  if (store.save(state) && held) {
    store.clearHeld();
  }
}

