// SPDX-License-Identifier: GPL-3.0-or-later

import { hiTraceMeter } from '@kit.PerformanceAnalysisKit';
import { FrameCallback, UIContext } from '@kit.ArkUI';
import { StartupQueue } from './StartupQueue';

let nextTraceId: number = 1;

/** A launch phase as a trace section, which SmartPerf and `hitrace` show. */
export function launchSection(name: string, work: () => void): void {
  const id = nextTraceId++;
  hiTraceMeter.startTrace(name, id);
  try {
    work();
  } finally {
    hiTraceMeter.finishTrace(name, id);
  }
}

/** The first frame: the deferred work starts DELAY_MS later. */
class FirstFrame extends FrameCallback {
  onFrame(_time: number): void {
    launchSection('launch: first frame', () => {});
    setTimeout(() => StartupGate.queue.open(), StartupGate.DELAY_MS);
  }

  onIdle(_left: number): void {
  }
}

/**
 * Work that can wait until the library is on screen (#258, budget: a usable library within 1.5 s
 * of a cold start): loading the local AI models and the AI index start a few seconds after the
 * first frame instead of beside the page being built.
 */
export class StartupGate {
  /** How long after the first frame the deferred work starts. */
  static readonly DELAY_MS: number = 3000;
  static readonly queue: StartupQueue = new StartupQueue(launchSection);

  /** After the first page is on screen the open animation still runs; work waits this much longer. */
  static readonly SETTLE_MS: number = 1000;
  /** A hold nobody released (an open that failed) stops holding after this. */
  static readonly HOLD_LIMIT_MS: number = 10000;
  private static limits: Map<string, number[]> = new Map();

  static later(name: string, work: () => void): void {
    StartupGate.queue.later(name, work);
  }

  /**
   * A document starts opening (#258): start-up work (models, indexing) waits until its first page
   * is on screen and has settled.
   */
  static opening(reason: string): void {
    StartupGate.queue.hold(reason);
    const timer = setTimeout(() => {
      const timers = StartupGate.limits.get(reason) ?? [];
      const i = timers.indexOf(timer);
      if (i >= 0) {
        timers.splice(i, 1);
        StartupGate.queue.release(reason);
      }
    }, StartupGate.HOLD_LIMIT_MS);
    const timers = StartupGate.limits.get(reason) ?? [];
    timers.push(timer);
    StartupGate.limits.set(reason, timers);
  }

  /** The document's first page is on screen. */
  static opened(reason: string): void {
    const timers = StartupGate.limits.get(reason) ?? [];
    const timer = timers.shift();
    if (timer === undefined) {
      return;
    }
    clearTimeout(timer);
    setTimeout(() => StartupGate.queue.release(reason), StartupGate.SETTLE_MS);
  }

  /** Opens the gate DELAY_MS after the next frame. */
  static openAfterFirstFrame(ui: UIContext): void {
    if (StartupGate.queue.isOpen) {
      return;
    }
    ui.postFrameCallback(new FirstFrame());
  }
}
