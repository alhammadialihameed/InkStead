// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { InkLibrary, TimerState } from 'libinkstead_ohos.so';
import { appLibrary, errorText } from '../core/CoreBridge';
import { LibraryApi } from '../core/LibraryApi';
import { LibrarySwitch } from '../core/LibrarySwitch';
import { DeviceStore } from '../knowledge/DeviceStore';
import { settingNumber, setSettingJson, setSettingNumber } from '../knowledge/KnowledgeSettings';
import { emptyTimer } from './StubStudy';
import { Study, timerVisible } from './StudyCore';
import { str, strArgs } from './StudyText';

// The study timer (LRN-09) on HarmonyOS. The timer itself lives in the core, as times in the
// synced study state, so it runs on with the app closed and a timer started on another device
// shows here too. This side keeps the state for the screens, shows the countdown as a
// notification, publishes a timer reminder for the end (the system rings it with the app
// closed), and settles phases that ended while the app was away.

/** The timer's state for the screens, as a TimerState. */
export const TIMER_STATE_KEY: string = 'inkstead.timerState';

const TAG = 'Inkstead';
const REMINDER_ID = 'study.timerReminder';
const ASKED = 'study.timerAsked';
/** This device: the timer turned focus mode on, so the timer turns it off again (REM-18). */
const FOCUS_FROM_TIMER = 'study.focusFromTimer';
const ID_COUNTDOWN = 0x7100;
const ID_END = 0x7101;

/**
 * The timer's and focus mode's settings. They are the library's synced settings, under the keys
 * the core uses (`study.timer.*`, `study.focus.*`); only the timer's corner is this device's.
 */
export class TimerPrefs {
  static readonly FOCUS_MIN: string = 'study.timer.focus';
  static readonly SHORT_MIN: string = 'study.timer.shortBreak';
  static readonly LONG_MIN: string = 'study.timer.longBreak';
  static readonly LONG_EVERY: string = 'study.timer.longEvery';
  static readonly AUTO_CONTINUE: string = 'study.timer.autoContinue';
  static readonly DAILY_LINE: string = 'study.timer.dailyNote';
  static readonly END_SOUND: string = 'study.timer.sound';
  static readonly FOCUS_WITH_TIMER: string = 'study.focus.withTimer';
  private static readonly CORNER: string = 'study.timerCorner';

  /** Booleans are JSON `true` or `false`; the sound is `"on"` or `"off"` (on by default). */
  static parse(key: string, raw: string | null | undefined): boolean {
    const v = (raw ?? '').trim();
    if (v === 'true' || v === '"on"') {
      return true;
    }
    if (v === 'false' || v === '"off"') {
      return false;
    }
    return key === TimerPrefs.END_SOUND;
  }

  static json(key: string, value: boolean): string {
    if (key === TimerPrefs.END_SOUND) {
      return value ? '"on"' : '"off"';
    }
    return value ? 'true' : 'false';
  }

  static get(lib: InkLibrary, key: string): boolean {
    let raw: string | null | undefined = undefined;
    try {
      raw = lib.setting(key);
    } catch (e) {
      raw = undefined;
    }
    return TimerPrefs.parse(key, raw);
  }

  static set(lib: InkLibrary, key: string, value: boolean): void {
    setSettingJson(lib, key, TimerPrefs.json(key, value));
  }

  static minutes(lib: InkLibrary, key: string, fallback: number): number {
    return settingNumber(lib, key, fallback);
  }

  static setMinutes(lib: InkLibrary, key: string, value: number): void {
    setSettingNumber(lib, key, value);
  }

  /** 0 top start, 1 top end, 2 bottom start, 3 bottom end (the default: clear of the title bars). */
  static corner(context: common.Context): number {
    const v = parseInt(DeviceStore.get(context, TimerPrefs.CORNER, '3'), 10);
    return isNaN(v) || v < 0 || v > 3 ? 3 : v;
  }

  static setCorner(context: common.Context, corner: number): void {
    DeviceStore.put(context, TimerPrefs.CORNER, `${corner}`);
  }
}

/**
 * The timer's state as shown: empty when it belongs to another library than the open one (TIM-2). When the open
 * library's id can't be read, it's shown without its subject, so a running timer can still be paused or stopped. Plain
 * logic.
 */
export function timerShown(state: TimerState, owner: string, openLibrary: string): TimerState {
  if (openLibrary.length === 0) {
    const shown = emptyTimer();
    shown.phase = state.phase;
    shown.running = state.running;
    shown.paused = state.paused;
    shown.endsAtMs = state.endsAtMs;
    shown.remainingMs = state.remainingMs;
    shown.elapsedMs = state.elapsedMs;
    shown.durationMs = state.durationMs;
    shown.block = state.block;
    shown.longEvery = state.longEvery;
    shown.next = state.next;
    shown.device = state.device;
    return shown;
  }
  return owner === openLibrary ? state : emptyTimer();
}

/**
 * Whether a timer may start for `subject` (TIM-2): no subject, or one shown for the open library that's an item in it.
 * Never a path from another library. Plain logic.
 */
export function timerStartAllowed(subject: string, owner: string, openLibrary: string,
  isItemHere: (path: string) => boolean): boolean {
  if (subject.length === 0) {
    return true;
  }
  return owner.length > 0 && owner === openLibrary && isItemHere(subject);
}

/**
 * What happens to focus mode after a timer call (REM-18): 'begin', 'end' or 'keep'. `fromTimer`: the timer turned focus
 * mode on. `wantsFocus`: a start with "focus with timer" on. `next`: the timer's new state, or undefined when the call
 * failed. Focus mode begins only once a focus phase really runs. What the timer turned on ends when the timer stops,
 * fails or leaves its focus phase; a pause keeps it. Focus mode that the person turned on alone is never ended here.
 * Plain logic.
 */
export function timerFocusStep(fromTimer: boolean, wantsFocus: boolean, next: TimerState | undefined): string {
  const inFocus = next !== undefined && next.phase === 'focus' && (next.running || next.paused);
  if (inFocus) {
    return wantsFocus && !fromTimer ? 'begin' : 'keep';
  }
  return fromTimer ? 'end' : 'keep';
}

/** Whether libraryChanged ends the timer's focus mode itself: when the switch hook didn't finish. Plain logic. */
export function librarySwitchFallback(hookFinished: boolean): boolean {
  return !hookFinished;
}

/** Seconds left now, or elapsed for the stopwatch. readAtMs: when the state was read. */
export function timerSeconds(s: TimerState, nowMs: number, readAtMs: number): number {
  if (s.phase === 'stopwatch') {
    return Math.floor((s.paused ? s.elapsedMs : s.elapsedMs + (nowMs - readAtMs)) / 1000);
  }
  if (s.paused || !s.running) {
    return Math.floor(s.remainingMs / 1000);
  }
  return Math.floor((Math.max(0, s.endsAtMs - nowMs) + 999) / 1000);
}

/** "12:05", or "1:02:05" past an hour. */
export function clockText(seconds: number): string {
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  const s = seconds % 60;
  const mm = h > 0 ? m.toString().padStart(2, '0') : `${m}`;
  return `${h > 0 ? `${h}:` : ''}${mm}:${s.toString().padStart(2, '0')}`;
}

/** "Biology" for `Courses/Biology.ink`. */
export function subjectName(subject: string): string {
  const name = subject.substring(subject.lastIndexOf('/') + 1);
  for (const ext of ['.ink', '.md', '.pdf', '.epub']) {
    if (name.endsWith(ext)) {
      return name.substring(0, name.length - ext.length);
    }
  }
  return name;
}

export function phaseTitle(context: common.Context, phase: string): string {
  switch (phase) {
    case 'focus':
      return str(context, $r('app.string.timer_focus'));
    case 'short-break':
      return str(context, $r('app.string.timer_short_break'));
    case 'long-break':
      return str(context, $r('app.string.timer_long_break'));
    case 'stopwatch':
      return str(context, $r('app.string.timer_stopwatch'));
    default:
      return '';
  }
}

/** The line under the time: "Block 2 of 4 · Biology", or the break. */
export function timerSubtitle(context: common.Context, s: TimerState): string {
  if (s.phase !== 'focus') {
    return phaseTitle(context, s.phase);
  }
  const block = strArgs(context, $r('app.string.timer_block_of'), [s.block, s.longEvery]);
  const subject = subjectName(s.subject);
  return subject.length > 0 ? `${block} · ${subject}` : block;
}

/**
 * The countdown notification and the end signal. The countdown is a notification that counts
 * down to the end; the end is a timer reminder, which the system rings even when the app is
 * closed, and which is published again whenever the timer changes.
 */
export class TimerSignals {
  static async update(context: common.UIAbilityContext, s: TimerState): Promise<void> {
    await TimerSignals.cancelEnd(context);
    if (!s.running) {
      TimerSignals.cancel(ID_COUNTDOWN);
      return;
    }
    TimerSignals.cancel(ID_END);
    const now = Date.now();
    if (!s.paused && s.phase !== 'stopwatch' && s.endsAtMs > now) {
      await TimerSignals.publishEnd(context, s, Math.max(1, Math.round((s.endsAtMs - now) / 1000)));
    }
    TimerSignals.countdown(context, s);
  }

  private static cancel(id: number): void {
    notificationManager.cancel(id).catch(() => {
      // Not shown.
    });
  }

  private static async cancelEnd(context: common.Context): Promise<void> {
    const id = parseInt(DeviceStore.get(context, REMINDER_ID, '-1'), 10);
    if (isNaN(id) || id < 0) {
      return;
    }
    DeviceStore.put(context, REMINDER_ID, '-1');
    try {
      await reminderAgentManager.cancelReminder(id);
    } catch (e) {
      // It fired or was dismissed.
    }
  }

  private static endText(context: common.Context, phase: string): string[] {
    return phase === 'focus' ?
      [str(context, $r('app.string.timer_block_done')), str(context, $r('app.string.timer_time_for_break'))] :
      [str(context, $r('app.string.timer_break_over')), str(context, $r('app.string.timer_ready_next'))];
  }

  private static async publishEnd(context: common.UIAbilityContext, s: TimerState, seconds: number): Promise<void> {
    const text = TimerSignals.endText(context, s.phase);
    let sound = true;
    try {
      sound = TimerPrefs.get(appLibrary(context), TimerPrefs.END_SOUND);
    } catch (e) {
      sound = true;
    }
    const request: reminderAgentManager.ReminderRequestTimer = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
      triggerTimeInSeconds: seconds,
      title: text[0],
      content: text[1],
      ringDuration: sound ? 5 : 0,
      wantAgent: { pkgName: context.abilityInfo.bundleName, abilityName: context.abilityInfo.name },
      slotType: sound ? notificationManager.SlotType.SOCIAL_COMMUNICATION : notificationManager.SlotType.SERVICE_INFORMATION,
      tapDismissed: true
    };
    try {
      const id = await reminderAgentManager.publishReminder(request);
      DeviceStore.put(context, REMINDER_ID, `${id}`);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'timer reminder failed: %{public}s', errorText(e));
    }
  }

  /** The running phase as a notification counting down to its end (or up, for the stopwatch). */
  private static countdown(context: common.Context, s: TimerState): void {
    const title = s.paused ? str(context, $r('app.string.timer_paused')) : phaseTitle(context, s.phase);
    const request: notificationManager.NotificationRequest = {
      id: ID_COUNTDOWN,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: timerSubtitle(context, s) }
      },
      notificationSlotType: notificationManager.SlotType.SERVICE_INFORMATION,
      isOngoing: true,
      showDeliveryTime: !s.paused,
      isCountDown: s.phase !== 'stopwatch' && !s.paused,
      isStopwatch: s.phase === 'stopwatch' && !s.paused,
      // The end of a phase, or the start (less paused time) of a stopwatch.
      deliveryTime: s.endsAtMs,
      autoDeletedTime: s.phase !== 'stopwatch' && !s.paused ? s.endsAtMs : undefined,
      tapDismissed: false
    };
    notificationManager.publish(request).catch(() => {
      // Notifications are off: the timer pill still shows.
    });
  }

  /** A phase ended and no reminder rang for it (the reminder was refused): show it here. */
  static showEnd(context: common.Context, phase: string): void {
    if (parseInt(DeviceStore.get(context, REMINDER_ID, '-1'), 10) >= 0) {
      return;
    }
    const text = TimerSignals.endText(context, phase);
    const request: notificationManager.NotificationRequest = {
      id: ID_END,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: text[0], text: text[1] }
      },
      notificationSlotType: notificationManager.SlotType.SOCIAL_COMMUNICATION
    };
    notificationManager.publish(request).catch(() => {
      // Notifications are off.
    });
  }

  /** Asks once for notifications, the first time a timer starts. */
  static askOnce(context: common.UIAbilityContext): void {
    if (DeviceStore.get(context, ASKED, '0') === '1') {
      return;
    }
    DeviceStore.put(context, ASKED, '1');
    notificationManager.requestEnableNotification(context).catch(() => {
      // Declined: the pill still shows.
    });
  }
}

/** The library's study timer as the app sees it. */
export class StudyTimer {
  private static context: common.UIAbilityContext | undefined = undefined;
  private static readAt: number = 0;
  /** Asks for focus mode on or off: 'changed', 'same' or 'failed' (FocusMode.request). */
  static onFocusRequest: (on: boolean) => string = (): string => 'failed';
  /** Whether focus mode is on now. */
  static focusOn: () => boolean = (): boolean => false;
  /** A start was refused: its subject belongs to another library (TIM-2). */
  static onRefused: () => void = () => {
  };
  /** The old library's timer still runs there, and this device no longer signals it (TIM-2). */
  static onLeftRunning: () => void = () => {
  };
  /** Set just before a switch when the old library's timer was running. */
  private static leftRunning: boolean = false;
  /** Set when the switch hook ended the timer's focus mode in the old library; otherwise libraryChanged does. */
  private static switchHandled: boolean = false;
  /** The id of the library the shown state belongs to. */
  private static owner: string = '';

  /** The shown state, only while it belongs to the open library (TIM-2). */
  static state(): TimerState {
    return timerShown(AppStorage.get<TimerState>(TIMER_STATE_KEY) ?? emptyTimer(), StudyTimer.owner, StudyTimer.openId());
  }

  /** The open library's lasting id, or '' when it can't be read. */
  private static openId(): string {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return '';
    }
    try {
      return appLibrary(ctx).id();
    } catch (e) {
      return '';
    }
  }

  /** When the state the screens show was read, so a stopwatch counts up between reads. */
  static readAtMs(): number {
    return StudyTimer.readAt;
  }

  /** The library's timer from now on; a timer started on another device gets its signals here too. */
  static attach(context: common.UIAbilityContext): void {
    StudyTimer.context = context;
    // Just before another library becomes the app's: the focus mode this timer turned on ends in the old library.
    LibrarySwitch.setBefore(() => StudyTimer.beforeLibrarySwitch());
    StudyTimer.owner = StudyTimer.openId();
    StudyTimer.refresh();
    const s = StudyTimer.state();
    if (s.running) {
      TimerSignals.update(context, s);
    }
  }

  private static set(next: TimerState): void {
    StudyTimer.readAt = Date.now();
    StudyTimer.owner = StudyTimer.openId();
    AppStorage.setOrCreate<TimerState>(TIMER_STATE_KEY, next);
  }

  /**
   * Another library is open (TIM-2): the old library's state is no longer shown, this device's signals for it end,
   * and the new library's timer is read. The old library's timer itself isn't changed; it shows again with its library.
   */
  static libraryChanged(): void {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return;
    }
    // Its focus mode ended in it just before the switch (LibrarySwitch), or ends below if that didn't finish. Its own
    // timer goes on there, without this device's signals: the person is told.
    if (StudyTimer.leftRunning) {
      StudyTimer.leftRunning = false;
      StudyTimer.onLeftRunning();
    }
    if (librarySwitchFallback(StudyTimer.switchHandled)) {
      // The hook didn't finish (its read or store failed): the timer's focus mode ends here, and its reminders go.
      StudyTimer.focusAfter(false, undefined);
    }
    StudyTimer.switchHandled = false;
    StudyTimer.set(emptyTimer());
    TimerSignals.update(ctx, emptyTimer());
    StudyTimer.refresh();
    const s = StudyTimer.state();
    if (s.running) {
      TimerSignals.update(ctx, s);
    }
  }

  /** Reads the timer again and settles a phase that ended (another device may have changed it). */
  static refresh(): void {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return;
    }
    try {
      const tick = Study.of(ctx).timerTick(Date.now());
      StudyTimer.set(tick.state);
      if (tick.ended !== null) {
        // Whoever settles a phase first gives the end signal; the reminder already rang for it.
        TimerSignals.showEnd(ctx, tick.ended);
        TimerSignals.update(ctx, tick.state);
      }
      StudyTimer.focusAfter(false, tick.state);
    } catch (e) {
      hilog.warn(0x0000, TAG, 'timer read failed: %{public}s', errorText(e));
      StudyTimer.focusAfter(false, undefined);
    }
  }

  /** Starts `focus`, a break or the stopwatch for the subject. */
  static start(phase: string, subject: string): void {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return;
    }
    // Never a subject from another library (TIM-2).
    if (!timerStartAllowed(subject, StudyTimer.owner, StudyTimer.openId(), (path: string): boolean => {
      try {
        return LibraryApi.of(ctx).find(path) !== undefined;
      } catch (e) {
        return false;
      }
    })) {
      StudyTimer.onRefused();
      return;
    }
    TimerSignals.askOnce(ctx);
    let withFocus = false;
    try {
      withFocus = phase === 'focus' && TimerPrefs.get(appLibrary(ctx), TimerPrefs.FOCUS_WITH_TIMER);
    } catch (e) {
      withFocus = false;
    }
    // Focus mode only once the focus block really runs (REM-18).
    StudyTimer.focusAfter(withFocus, StudyTimer.run((study: Study, now: number) => study.timerStart(phase, subject, now)));
  }

  static pause(): void {
    StudyTimer.focusAfter(false, StudyTimer.run((study: Study, now: number) => study.timerPause(now)));
  }

  static resume(): void {
    StudyTimer.focusAfter(false, StudyTimer.run((study: Study, now: number) => study.timerResume(now)));
  }

  static stop(): void {
    StudyTimer.focusAfter(false, StudyTimer.run((study: Study, now: number) => {
      study.timerStop(now);
      return study.timer(now);
    }));
  }

  static skip(): void {
    StudyTimer.focusAfter(false, StudyTimer.run((study: Study, now: number) => study.timerSkip(now)));
  }

  /**
   * Another library is about to be the app's; the old one still is. Focus mode that the timer turned on ends there,
   * with its reminders released; focus mode the person turned on alone stays.
   */
  static beforeLibrarySwitch(): void {
    StudyTimer.switchHandled = false;
    StudyTimer.leftRunning = StudyTimer.state().running;
    StudyTimer.focusAfter(false, undefined);
    StudyTimer.switchHandled = true;
  }

  /** The new state, or undefined when the call failed. */
  private static run(action: (study: Study, now: number) => TimerState): TimerState | undefined {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return undefined;
    }
    try {
      const next = action(Study.of(ctx), Date.now());
      StudyTimer.set(next);
      TimerSignals.update(ctx, next);
      return next;
    } catch (e) {
      hilog.warn(0x0000, TAG, 'timer failed: %{public}s', errorText(e));
      return undefined;
    }
  }

  /** Focus mode after a timer call: timerFocusStep decides, and this device remembers what the timer turned on. */
  private static focusAfter(wantsFocus: boolean, next: TimerState | undefined): void {
    const ctx = StudyTimer.context;
    if (ctx === undefined) {
      return;
    }
    let fromTimer = DeviceStore.get(ctx, FOCUS_FROM_TIMER, '') === '1';
    if (fromTimer && !StudyTimer.focusOn()) {
      // Focus mode ended another way (the person, or a restart): it's no longer the timer's.
      DeviceStore.put(ctx, FOCUS_FROM_TIMER, '');
      fromTimer = false;
    }
    const step = timerFocusStep(fromTimer, wantsFocus, next);
    if (step === 'begin') {
      if (StudyTimer.onFocusRequest(true) === 'changed') {
        DeviceStore.put(ctx, FOCUS_FROM_TIMER, '1');
      }
    } else if (step === 'end') {
      DeviceStore.put(ctx, FOCUS_FROM_TIMER, '');
      StudyTimer.onFocusRequest(false);
    }
  }

  static visible(): boolean {
    return timerVisible(StudyTimer.state());
  }
}
