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

  static later(name: string, work: () => void): void {
    StartupGate.queue.later(name, work);
  }

  /** Opens the gate DELAY_MS after the next frame. */
  static openAfterFirstFrame(ui: UIContext): void {
    if (StartupGate.queue.isOpen) {
      return;
    }
    ui.postFrameCallback(new FirstFrame());
  }
}
