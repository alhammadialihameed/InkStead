// SPDX-License-Identifier: GPL-3.0-or-later

// Page flow on HarmonyOS (PAG-09, #203): a notebook's pages below each other, scrolling continuously
// (vertical, the default), or side by side and one at a time like a book (horizontal). The core lays
// them out; without the native core the stub below follows core/crates/inkstead-core/src/pageflow.rs.

import inkstead, { PageFlowLayout, PageFlowRange, PageFlowRest, PageFlowSlot } from 'libinkstead_ohos.so';
import { isNativeCore } from '../core/CoreBridge';

/** The gap between pages (PAG-09: 8 pt). */
export const PAGE_GAP_PT: number = 8;
/** From this speed (views per second along the flow) a swipe pulled past a page's edge turns it. */
export const FLICK_VIEWS_PER_S: number = 0.3;

export function pageSize(width: number, height: number): PageFlowSlot {
  const s: PageFlowSlot = { x: 0, y: 0, width: width, height: height };
  return s;
}

/** The pages laid out by the core (or the stub): below each other, or a row in reading order. */
export function newFlowLayout(sizes: PageFlowSlot[], horizontal: boolean, rtl: boolean): PageFlowLayout {
  if (isNativeCore() && typeof inkstead.newPageFlow === 'function' && typeof inkstead.newPageFlowRow === 'function') {
    const gap = inkstead.pageFlowGap();
    return horizontal ? inkstead.newPageFlowRow(sizes, gap, rtl) : inkstead.newPageFlow(sizes, gap);
  }
  return new StubPageFlow(sizes, PAGE_GAP_PT, horizontal, rtl);
}

/** The rules of the core's PageFlow, for builds without the native core. */
export class StubPageFlow implements PageFlowLayout {
  private list: PageFlowSlot[] = [];
  private w: number = 0;
  private h: number = 0;
  private row: boolean;

  constructor(sizes: PageFlowSlot[], gap: number, row: boolean, rtl: boolean) {
    this.row = row;
    if (!row) {
      this.w = sizes.reduce((m: number, s: PageFlowSlot) => Math.max(m, s.width), 0);
      let y = 0;
      sizes.forEach((s: PageFlowSlot, k: number) => {
        if (k > 0) {
          y += gap;
        }
        this.list.push({ x: (this.w - s.width) / 2, y: y, width: s.width, height: s.height });
        y += s.height;
      });
      this.h = y;
      return;
    }
    this.h = sizes.reduce((m: number, s: PageFlowSlot) => Math.max(m, s.height), 0);
    let x = 0;
    sizes.forEach((s: PageFlowSlot, k: number) => {
      if (k > 0) {
        x += gap;
      }
      this.list.push({ x: x, y: (this.h - s.height) / 2, width: s.width, height: s.height });
      x += s.width;
    });
    this.w = x;
    if (rtl) {
      for (const s of this.list) {
        s.x = x - s.x - s.width;
      }
    }
  }

  slots(): PageFlowSlot[] {
    return this.list;
  }

  width(): number {
    return this.w;
  }

  height(): number {
    return this.h;
  }

  private spanLo(k: number): number {
    return this.row ? this.list[k].x : this.list[k].y;
  }

  private spanHi(k: number): number {
    return this.row ? this.list[k].x + this.list[k].width : this.list[k].y + this.list[k].height;
  }

  private backwards(): boolean {
    return this.list.length > 1 && this.list[1].x < this.list[0].x;
  }

  pageAt(start: number, length: number): number {
    const middle = start + length / 2;
    for (let k = 0; k < this.list.length; k++) {
      if (this.backwards() ? middle > this.spanLo(k) : middle < this.spanHi(k)) {
        return k;
      }
    }
    return Math.max(0, this.list.length - 1);
  }

  near(start: number, length: number, margin: number): PageFlowRange {
    const from = start - margin;
    const to = start + length + margin;
    let first = -1;
    let last = -1;
    for (let k = 0; k < this.list.length; k++) {
      if (this.spanHi(k) > from && this.spanLo(k) < to) {
        if (first < 0) {
          first = k;
        }
        last = k;
      }
    }
    if (first >= 0) {
      const r: PageFlowRange = { start: first, end: last + 1 };
      return r;
    }
    if (this.list.length === 0) {
      const empty: PageFlowRange = { start: 0, end: 0 };
      return empty;
    }
    const k = this.pageAt(start, length);
    const one: PageFlowRange = { start: k, end: k + 1 };
    return one;
  }

  rest(page: number, start: number, length: number): number {
    if (this.list.length === 0) {
      return start;
    }
    const k = Math.min(page, this.list.length - 1);
    const lo = this.spanLo(k);
    const hi = this.spanHi(k);
    if (hi - lo <= length) {
      return (lo + hi - length) / 2;
    }
    return Math.max(lo, Math.min(hi - length, start));
  }

  settle(from: number, start: number, projected: number, length: number, speed: number): PageFlowRest {
    if (this.list.length === 0) {
      const none: PageFlowRest = { page: 0, start: start };
      return none;
    }
    const last = this.list.length - 1;
    const f = Math.min(from, last);
    const lo = this.spanLo(f);
    const hi = this.spanHi(f);
    const restLo = this.rest(f, -Infinity, length);
    const restHi = this.rest(f, Infinity, length);
    const middle = start + length / 2;
    const pulled = length * 0.01;
    const forward = speed > -FLICK_VIEWS_PER_S &&
      (middle > hi || (speed >= FLICK_VIEWS_PER_S && start > restHi + pulled));
    const back = speed < FLICK_VIEWS_PER_S &&
      (middle < lo || (speed <= -FLICK_VIEWS_PER_S && start < restLo - pulled));
    let step = 0;
    if (forward !== back) {
      step = forward ? 1 : -1;
      if (this.backwards()) {
        step = -step;
      }
    }
    const page = Math.max(0, Math.min(last, f + step));
    const at = page === f ? projected : start;
    const r: PageFlowRest = { page: page, start: this.rest(page, at, length) };
    return r;
  }
}
