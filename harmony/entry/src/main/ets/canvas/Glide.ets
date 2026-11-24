// SPDX-License-Identifier: GPL-3.0-or-later

// The page glides on after a finger scroll and slows down, as on the iPad and Android (#192 there): the speed of the
// fingers' middle over the last moments before they lift, then the same deceleration as a scroll view on the iPad.
// A pinch doesn't glide: its last finger is still moving in or out.

/** Speed lost per second: 0.998 per ms, the normal deceleration of a scroll view on the iPad and Android's. */
export const GLIDE_DECAY_PER_S: number = 0.135;
/** Slower than this when the finger lifts, the page stays (vp/s, Android's minimum fling velocity). */
export const GLIDE_MIN_VP_S: number = 50;
/** The glide ends below this speed (vp/s). */
export const GLIDE_STOP_VP_S: number = 20;
/** The speed is that of the last 100 ms; a finger that rested 80 ms before lifting doesn't glide. */
const WINDOW_MS: number = 100;
const STILL_MS: number = 80;
/** A zoom change of 5 % or more is a pinch; two fingers never keep exactly the same distance (#455 on Android). */
const ZOOMED: number = 0.05;

class Sample {
  x: number;
  y: number;
  ms: number;

  constructor(x: number, y: number, ms: number) {
    this.x = x;
    this.y = y;
    this.ms = ms;
  }
}

/** The speed of the fingers' middle over the last moments of a scroll. */
export class GlideTracker {
  private samples: Sample[] = [];

  /** A new scroll, or a finger joined or left: speed from here on. */
  reset(): void {
    this.samples = [];
  }

  add(x: number, y: number, ms: number): void {
    this.samples.push(new Sample(x, y, ms));
    while (this.samples.length > 2 && this.samples[0].ms < ms - WINDOW_MS) {
      this.samples.shift();
    }
  }

  /** vp/s in x and y when the fingers lift at `ms`. */
  velocity(ms: number): number[] {
    const n = this.samples.length;
    if (n < 2) {
      return [0, 0];
    }
    const last = this.samples[n - 1];
    // Rested before lifting: no glide.
    if (ms - last.ms > STILL_MS) {
      return [0, 0];
    }
    let first = this.samples[0];
    for (const s of this.samples) {
      if (s.ms >= last.ms - WINDOW_MS) {
        first = s;
        break;
      }
    }
    // The finger rested inside the window: speed since it moved last.
    for (let i = n - 2; i >= 0; i--) {
      const s = this.samples[i];
      if (last.ms - s.ms > STILL_MS && s.x === last.x && s.y === last.y) {
        return [0, 0];
      }
    }
    const dt = (last.ms - first.ms) / 1000;
    if (dt <= 0) {
      return [0, 0];
    }
    return [(last.x - first.x) / dt, (last.y - first.y) / dt];
  }
}

/** Whether the page glides on after a gesture that zoomed from `startScale` to `endScale` (PinchEnd on Android). */
export function glidesAfter(scrolled: boolean, startScale: number, endScale: number): boolean {
  return scrolled && startScale > 0 && Math.abs(endScale / startScale - 1) < ZOOMED;
}

/** A glide under way. */
export class Glide {
  vx: number;
  vy: number;

  private constructor(vx: number, vy: number) {
    this.vx = vx;
    this.vy = vy;
  }

  /** A glide at `v` (vp/s), or none when it is too slow. */
  static start(v: number[]): Glide | undefined {
    return Math.hypot(v[0], v[1]) < GLIDE_MIN_VP_S ? undefined : new Glide(v[0], v[1]);
  }

  get moving(): boolean {
    return Math.hypot(this.vx, this.vy) > GLIDE_STOP_VP_S;
  }

  /** The move over the next `dtMs` (vp in x and y); the speed drops as it goes. */
  step(dtMs: number): number[] {
    const dt = Math.max(1, dtMs) / 1000;
    const d = [this.vx * dt, this.vy * dt];
    const decay = Math.pow(GLIDE_DECAY_PER_S, dt);
    this.vx *= decay;
    this.vy *= decay;
    return d;
  }
}
