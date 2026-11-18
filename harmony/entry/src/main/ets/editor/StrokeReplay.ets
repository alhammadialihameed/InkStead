// SPDX-License-Identifier: GPL-3.0-or-later

import { StrokeView } from 'libinkstead_ohos.so';

/**
 * Replay strokes (flow 2 `e2-replay`): the page's strokes in the order they were written, at 1× a
 * steady writing speed with pauses of at most LONGEST_PAUSE s. The canvas hides ink not reached yet
 * through its replay map (AUD-03), so the pen and the renderer stay as they are.
 */
export const REPLAY_SPEED = 220;
export const LONGEST_PAUSE = 0.6;
export const SHORTEST_STROKE = 0.12;
const CROCKFORD = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

export interface ReplayItem {
  id: string;
  start: number;
  end: number;
  /** x, y, x, y, … along the stroke, for the dot. */
  path: number[];
}

export class StrokeReplayTimeline {
  items: ReplayItem[] = [];

  constructor(strokes: StrokeView[]) {
    const indexed = strokes.map((s: StrokeView, i: number): IndexedStroke => ({ stroke: s, index: i }));
    indexed.sort((a: IndexedStroke, b: IndexedStroke): number => {
      const ta = writtenMs(a.stroke.id);
      const tb = writtenMs(b.stroke.id);
      if (ta >= 0 && tb >= 0 && ta !== tb) {
        return ta - tb;
      }
      return a.index - b.index;
    });
    let clock = 0;
    let last = -1;
    for (const entry of indexed) {
      const s = entry.stroke;
      const path = centreLine(s.outline);
      const ms = writtenMs(s.id);
      if (last >= 0 && ms > last) {
        clock += Math.min((ms - last) / 1000, LONGEST_PAUSE);
      } else if (this.items.length > 0) {
        clock += 0.15;
      }
      let length = 0;
      for (let i = 2; i + 1 < path.length; i += 2) {
        length += Math.hypot(path[i] - path[i - 2], path[i + 1] - path[i - 1]);
      }
      const duration = Math.max(SHORTEST_STROKE, length / REPLAY_SPEED);
      this.items.push({ id: s.id, start: clock, end: clock + duration, path: path });
      clock += duration;
      if (ms >= 0) {
        last = ms;
      }
    }
  }

  total(): number {
    return this.items.length > 0 ? this.items[this.items.length - 1].end : 0;
  }

  /** The strokes not reached yet at t. */
  hidden(t: number): string[] {
    return this.items.filter((i: ReplayItem) => i.start > t).map((i: ReplayItem) => i.id);
  }

  /** Where the pen is at t: [x, y], or [] before the first stroke. */
  dot(t: number): number[] {
    let item: ReplayItem | undefined = undefined;
    for (const i of this.items) {
      if (i.start <= t) {
        item = i;
      }
    }
    if (item === undefined || item.path.length < 2) {
      return [];
    }
    const f = item.end > item.start ? Math.min(1, Math.max(0, (t - item.start) / (item.end - item.start))) : 1;
    const n = item.path.length / 2;
    const k = Math.min(n - 1, Math.round((n - 1) * f));
    return [item.path[k * 2], item.path[k * 2 + 1]];
  }
}

interface IndexedStroke {
  stroke: StrokeView;
  index: number;
}

/** The time in a ULID id (`s-01J…`), in milliseconds; -1 for other ids. */
export function writtenMs(id: string): number {
  const dash = id.indexOf('-');
  const ulid = dash >= 0 ? id.substring(dash + 1) : '';
  if (ulid.length !== 26) {
    return -1;
  }
  let value = 0;
  const head = ulid.substring(0, 10).toUpperCase();
  for (let i = 0; i < head.length; i++) {
    const digit = CROCKFORD.indexOf(head.charAt(i));
    if (digit < 0) {
      return -1;
    }
    value = value * 32 + digit;
  }
  return value;
}

/** One side of the outline (it goes along one edge and back), for the dot. */
export function centreLine(outline: number[]): number[] {
  const n = Math.floor(outline.length / 2);
  if (n <= 3) {
    return outline.slice(0, n * 2);
  }
  return outline.slice(0, Math.floor(n / 2) * 2);
}

/** m:ss */
export function replayClock(seconds: number): string {
  const s = Math.floor(seconds);
  const m = Math.floor(s / 60);
  const r = s % 60;
  return `${m}:${r < 10 ? '0' : ''}${r}`;
}
