// SPDX-License-Identifier: GPL-3.0-or-later

// "Keep views up to date" (AUD-23 step 4) on HarmonyOS. Notes that change are remembered; once
// a note has been quiet for a minute the core updates its out-of-date views on a worker thread
// with its own rule (the setting, the switch, long notes only while charging). Changes arrive
// through SyncCenter's document listeners. Views are made on the device only.

import { batteryInfo } from '@kit.BasicServicesKit';
import { InkLibrary } from 'libinkstead_ohos.so';
import { SyncCenter } from '../core/SyncCenter';
import { aiOf } from './AiDevice';

export const VIEWS_QUIET_MS: number = 60000;

export class DueNote {
  path: string = '';
  quietMs: number = 0;
}

/** Which notes changed when; pure, so the local tests run it. */
export class ViewsSchedule {
  private changed: Map<string, number> = new Map<string, number>();

  get pending(): number {
    return this.changed.size;
  }

  noteChanged(path: string, atMs: number): void {
    const note = path.endsWith('.md') || path.endsWith('.md.age') || path.endsWith('.ink');
    if (!note || path.includes('.views/')) {
      return;
    }
    this.changed.set(path, atMs);
  }

  /** The notes quiet long enough, with how long; they leave the schedule. */
  due(nowMs: number): DueNote[] {
    const out: DueNote[] = [];
    this.changed.forEach((at: number, path: string) => {
      if (nowMs - at >= VIEWS_QUIET_MS) {
        const d = new DueNote();
        d.path = path;
        d.quietMs = nowMs - at;
        out.push(d);
      }
    });
    out.forEach((d: DueNote) => {
      this.changed.delete(d.path);
    });
    return out.sort((a: DueNote, b: DueNote) => a.path < b.path ? -1 : 1);
  }
}

export class ViewsKeeper {
  private static schedule: ViewsSchedule = new ViewsSchedule();
  private static lib: InkLibrary | undefined = undefined;
  private static listener: number = -1;
  private static timer: number = -1;

  static attach(lib: InkLibrary): void {
    ViewsKeeper.lib = lib;
    if (ViewsKeeper.listener >= 0) {
      return;
    }
    ViewsKeeper.listener = SyncCenter.addDocumentListener((path: string) => {
      ViewsKeeper.schedule.noteChanged(path, Date.now());
      if (ViewsKeeper.timer < 0) {
        ViewsKeeper.timer = setInterval(() => ViewsKeeper.tick(), 15000);
      }
    });
  }

  private static tick(): void {
    const due = ViewsKeeper.schedule.due(Date.now());
    if (ViewsKeeper.schedule.pending === 0 && ViewsKeeper.timer >= 0) {
      clearInterval(ViewsKeeper.timer);
      ViewsKeeper.timer = -1;
    }
    const ai = aiOf(ViewsKeeper.lib);
    if (due.length === 0 || ai === undefined || typeof ai.updateStaleViews !== 'function') {
      return;
    }
    const charging = batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.ENABLE ||
      batteryInfo.chargingStatus === batteryInfo.BatteryChargeState.FULL;
    due.forEach((d: DueNote) => {
      ai.updateStaleViews(d.path, d.quietMs, charging).catch(() => {
      });
    });
  }
}
