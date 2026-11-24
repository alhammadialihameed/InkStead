// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';

/** A request that waits longer than this (a day) is dropped: it no longer means what it did. */
export const WAITING_EXPIRY_MS: number = 24 * 60 * 60 * 1000;

export class WaitingIntent {
  /** The intent as the ability left it in AppStorage (see capture/IntentRouter.ets). */
  raw: string = '';
  atMs: number = 0;
}

/**
 * Requests from outside the app (a reminder, a link, a capture with "Quick capture while locked" off) that wait for
 * the app lock's unlock (UI-26), in turn and kept on disk, as on Android and iPad/iPhone (#546): one slot lost the
 * first of two requests, and every one when the system ended the app in the meantime.
 */
export class WaitingQueue {
  items: WaitingIntent[] = [];

  add(raw: string, nowMs: number): void {
    if (raw.length === 0) {
      return;
    }
    const last = this.items.length > 0 ? this.items[this.items.length - 1] : undefined;
    if (last !== undefined && last.raw === raw) {
      last.atMs = nowMs;
      return;
    }
    const item = new WaitingIntent();
    item.raw = raw;
    item.atMs = nowMs;
    this.items.push(item);
  }

  /** Drops what waited too long; true when something was dropped. */
  expire(nowMs: number): boolean {
    const before = this.items.length;
    this.items = this.items.filter((i: WaitingIntent) => nowMs - i.atMs < WAITING_EXPIRY_MS && i.atMs <= nowMs);
    return this.items.length !== before;
  }

  /** The request whose turn it is, taken off the queue; '' when none waits. */
  take(nowMs: number): string {
    this.expire(nowMs);
    const first = this.items.shift();
    return first === undefined ? '' : first.raw;
  }
}

export function encodeWaiting(q: WaitingQueue): string {
  return JSON.stringify(q.items);
}

export function decodeWaiting(json: string): WaitingQueue {
  const q = new WaitingQueue();
  if (json.trim().length === 0) {
    return q;
  }
  try {
    const list = JSON.parse(json) as WaitingIntent[];
    if (Array.isArray(list)) {
      for (const x of list) {
        if (typeof x.raw === 'string' && x.raw.length > 0 && typeof x.atMs === 'number') {
          const item = new WaitingIntent();
          item.raw = x.raw;
          item.atMs = x.atMs;
          q.items.push(item);
        }
      }
    }
  } catch (e) {
    return new WaitingQueue();
  }
  return q;
}

const PREFS = 'inkstead-waiting';
const KEY = 'intents';

/** The app's queue of waiting requests, in app preferences (per device). Main thread. */
export class WaitingIntents {
  private static store(context: common.Context): preferences.Preferences | undefined {
    try {
      return preferences.getPreferencesSync(context, { name: PREFS });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'waiting requests: opening the store failed: %{public}s', errorText(e));
      return undefined;
    }
  }

  private static read(context: common.Context): WaitingQueue {
    const store = WaitingIntents.store(context);
    return decodeWaiting(store === undefined ? '' : store.getSync(KEY, '') as string);
  }

  private static write(context: common.Context, q: WaitingQueue): void {
    const store = WaitingIntents.store(context);
    if (store === undefined) {
      return;
    }
    try {
      if (q.items.length === 0) {
        store.deleteSync(KEY);
      } else {
        store.putSync(KEY, encodeWaiting(q));
      }
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'waiting requests: saving failed: %{public}s', errorText(e));
    }
  }

  static add(context: common.Context, raw: string): void {
    const q = WaitingIntents.read(context);
    q.add(raw, Date.now());
    WaitingIntents.write(context, q);
  }

  /** True when a request (not yet expired) waits. */
  static has(context: common.Context): boolean {
    const q = WaitingIntents.read(context);
    if (q.expire(Date.now())) {
      WaitingIntents.write(context, q);
    }
    return q.items.length > 0;
  }

  /** The request whose turn it is, taken off the queue; '' when none waits. */
  static take(context: common.Context): string {
    const q = WaitingIntents.read(context);
    const raw = q.take(Date.now());
    WaitingIntents.write(context, q);
    return raw;
  }
}
