// SPDX-License-Identifier: GPL-3.0-or-later

import { hiTraceMeter } from '@kit.PerformanceAnalysisKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/**
 * Performance runs (docs/perf/measuring.md): the budgeted intervals (open notebook, back, go to
 * page) as trace sections that SmartPerf and `hitrace` show, logged with their duration under
 * the tag InksteadPerf. The flags come from the launch: `aa start ... --pb demo.perf true
 * --pb touch.record true`.
 */
export class PerfTrace {
  /** Seed the performance notebook (50 pages of handwriting) when the library opens. */
  static seedRequested: boolean = false;
  /** Save every gesture on a page to a JSON file in this folder. */
  static recordTo: string | undefined = undefined;

  private static starts: Map<string, number> = new Map();
  private static ids: Map<string, number> = new Map();
  private static next: number = 1;

  static begin(name: string): void {
    const id = PerfTrace.next++;
    PerfTrace.ids.set(name, id);
    PerfTrace.starts.set(name, Date.now());
    hiTraceMeter.startTrace(name, id);
  }

  static end(name: string): void {
    const start = PerfTrace.starts.get(name);
    const id = PerfTrace.ids.get(name);
    if (start === undefined || id === undefined) {
      return;
    }
    PerfTrace.starts.delete(name);
    PerfTrace.ids.delete(name);
    hiTraceMeter.finishTrace(name, id);
    hilog.info(0x0000, 'InksteadPerf', '%{public}s took %{public}d ms', name, Date.now() - start);
  }

  /** Ends the interval after the next frame: what the person sees is the frame. */
  static endAtNextFrame(name: string): void {
    setTimeout(() => PerfTrace.end(name), 16);
  }
}
