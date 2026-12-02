// SPDX-License-Identifier: GPL-3.0-or-later

// The touch model on HarmonyOS (ADR 0001, #203): the page reports every touch and the core says what
// it is, the same rules as on the iPad and Android. Words as in GLOSSARY.md (Touch input). Without
// the native core the stub below follows the same rules (core/crates/inkstead-core/src/touch.rs).

import inkstead, { TouchMeaning, TouchModel, TouchPhase, TouchPointer, TouchRules, TouchTapAction,
  TouchZoomLimits } from 'libinkstead_ohos.so';
import { isNativeCore } from '../core/CoreBridge';
import { PerfTrace } from '../perf/PerfTrace';

/** For this long after the pen lifts (ms), a finger that lands is a palm (PEN-04). */
export const PEN_GUARD_MS: number = 300;
/** A finger that moves past this (pt) is no longer still: no tap, no long press, no held finger. */
export const MOVE_LIMIT_PT: number = 10;
/** A finger that lifts within this time (ms), still, tapped an object. */
export const FINGER_TAP_MS: number = 500;
/** The pen or the mouse tapped when it lifts within this time (ms), moving at most PEN_TAP_SLOP_PT. */
export const PEN_TAP_MS: number = 350;
export const PEN_TAP_SLOP_PT: number = 4;
/** A finger resting still this long (ms) is a long press. */
export const LONG_PRESS_MS: number = 500;
/** While the model does not agree yet (the finger still settling, #247, or the pen just lifted), the page
 * asks again this often (ms), as Android does, until twice LONG_PRESS_MS after the finger landed. */
export const LONG_PRESS_POLL_MS: number = 60;

/** Whether the page asks the model about a long press again `sinceDownMs` after the finger landed. */
/**
 * With finger drawing on, a second finger this soon after a finger stroke began makes it a two-finger
 * scroll after all: the stroke is taken back, ink and all, so the scroll leaves no mark (Ali's iPad
 * beta notes 2026-11-27, as on Apple).
 */
export const SECOND_FINGER_MS: number = 250;

/** True when a finger landing now takes back the finger stroke that began `sinceMs` ago. Pure. */
export function secondFingerCancelsStroke(strokeIsFinger: boolean, landingIsFinger: boolean, sinceMs: number): boolean {
  return strokeIsFinger && landingIsFinger && sinceMs >= 0 && sinceMs < SECOND_FINGER_MS;
}

export function asksLongPressAgain(sinceDownMs: number): boolean {
  return sinceDownMs < LONG_PRESS_MS * 2;
}
/** A drawing stroke whose end moves less than this (pt) is resting, for hold to shape. */
export const HOLD_SLOP_PT: number = 3;
/** A finger is resting while its end moves less than this (pt) (#247). */
export const STILL_SLOP_PT: number = 2;
/** A finger that moved within this time (ms) is on its way: no long press, not the held finger (#247). */
export const STILL_MS: number = 150;
/** The writing hand's palm lands this close to the pen at most (pt), as in the core (PEN-31). */
export const PALM_AREA_PT: number = 250;
/** How far the palm area reaches across the pen's x (pt). */
export const PALM_SIDE_SLACK_PT: number = 35;
/** How far above the pen the palm area reaches (pt), for a hooked grip. */
export const PALM_ABOVE_PT: number = 120;
const PAGE_WIDTH_TOLERANCE: number = 0.02;

export function defaultTouchRules(): TouchRules {
  const r: TouchRules = {
    fingerDrawing: false,
    palmRadiusPt: 40,
    undoTap: true,
    redoTap: true,
    readMode: false,
    holdToShape: 'short'
  };
  return r;
}

/** The core's touch model, or the stub without the native core. */
export function newPageTouchModel(): TouchModel {
  if (isNativeCore() && typeof inkstead.newTouchModel === 'function') {
    const model = inkstead.newTouchModel();
    if (PerfTrace.recordTo !== undefined) {
      model.recordTo(PerfTrace.recordTo);
    }
    return model;
  }
  return new StubTouchModel();
}

/** The contact radius (pt) from which a touch is a palm: Small 34, Medium 40, Large 52. */
export function palmRadiusFor(size: string): number {
  if (isNativeCore() && typeof inkstead.palmRadiusPt === 'function') {
    return inkstead.palmRadiusPt(size);
  }
  return size === 'small' ? 34 : size === 'large' ? 52 : 40;
}

function holdDelayMs(hold: string): number {
  return hold === 'off' ? -1 : hold === 'long' ? 1000 : 500;
}

class DownTouch {
  id: number = 0;
  pointer: TouchPointer = 'finger';
  meaning: TouchMeaning = 'scroll';
  startX: number = 0;
  startY: number = 0;
  startMs: number = 0;
  travelled: boolean = false;
  farthest: number = 0;
  onObject: boolean = false;
  crowded: boolean = false;
  restX: number = 0;
  restY: number = 0;
  restMs: number = 0;
  stillX: number = 0;
  stillY: number = 0;
  stillMs: number = 0;
  atX: number = 0;
  atY: number = 0;

  /** Not on its way: it hasn't moved more than STILL_SLOP_PT since it landed, or not lately. */
  resting(nowMs: number): boolean {
    return this.stillMs === this.startMs || nowMs - this.stillMs >= STILL_MS;
  }
}

/** The rules of core/crates/inkstead-core/src/touch.rs, for builds without the native core. */
export class StubTouchModel implements TouchModel {
  private rules: TouchRules = defaultTouchRules();
  private whiteboard: boolean = false;
  private down: DownTouch[] = [];
  private pen: number = -1;
  private penUpMs: number = Number.NaN;
  private palmMs: number = Number.NaN;
  private previousZoom: number = Number.NaN;
  private previousWidth: number = Number.NaN;

  setRules(rules: TouchRules): void {
    this.rules = rules;
  }

  setWhiteboard(whiteboard: boolean): void {
    this.whiteboard = whiteboard;
  }

  touch(id: number, pointer: TouchPointer, phase: TouchPhase, x: number, y: number, radius: number | null,
    tMs: number, onObject: boolean): TouchMeaning {
    let meaning: TouchMeaning = 'palm';
    if (phase === 'down') {
      meaning = this.landed(id, pointer, radius, tMs, x, y);
      let crowded = false;
      if (pointer === 'finger' && meaning !== 'palm') {
        for (const d of this.down) {
          if (d.pointer === 'finger' && d.meaning !== 'palm') {
            d.crowded = true;
            crowded = true;
          }
        }
      }
      const d = new DownTouch();
      d.id = id;
      d.pointer = pointer;
      d.meaning = meaning;
      d.startX = x;
      d.startY = y;
      d.startMs = tMs;
      d.onObject = onObject;
      d.crowded = crowded;
      d.restX = x;
      d.restY = y;
      d.restMs = tMs;
      d.stillX = x;
      d.stillY = y;
      d.stillMs = tMs;
      d.atX = x;
      d.atY = y;
      this.down.push(d);
    } else if (phase === 'move') {
      meaning = this.moved(id, pointer, x, y, radius, tMs);
    } else if (phase === 'up') {
      this.moved(id, pointer, x, y, radius, tMs);
      meaning = this.lifted(id, tMs);
    } else {
      const d = this.find(id);
      meaning = d === undefined ? 'palm' : d.meaning;
    }
    if (meaning === 'palm' || meaning === 'heldFinger') {
      this.palmMs = tMs;
    }
    if (phase === 'up' || phase === 'cancel') {
      this.down = this.down.filter((d: DownTouch) => d.id !== id);
      if (this.pen === id) {
        this.pen = -1;
        this.penUpMs = tMs;
      }
    }
    return meaning;
  }

  private find(id: number): DownTouch | undefined {
    return this.down.find((d: DownTouch) => d.id === id);
  }

  private landed(id: number, pointer: TouchPointer, radius: number | null, tMs: number, x: number,
    y: number): TouchMeaning {
    const palmSized = radius !== null && radius >= this.rules.palmRadiusPt;
    if (this.rules.readMode) {
      // Nothing draws: the pen and the mouse scroll like a finger.
      return pointer === 'finger' && palmSized ? 'palm' : 'scroll';
    }
    if (pointer === 'pen') {
      this.pen = id;
      // A finger resting in the palm area next to the pen is the writing hand's palm (UI-06); one that
      // scrolls stays a scroll (#182).
      for (const o of this.down) {
        if (o.pointer === 'finger' && o.meaning === 'scroll' && !o.travelled && o.resting(tMs) &&
          this.inPalmArea(o.atX, o.atY, x, y)) {
          o.meaning = 'palm';
        }
      }
      // A finger resting still when the pen lands is the held finger now; one on its way stays
      // a scroll (#247).
      if (this.heldIndex() < 0) {
        const resting = this.down.find((d: DownTouch) => d.meaning === 'scroll' && !d.travelled && d.resting(tMs));
        if (resting !== undefined) {
          resting.meaning = 'heldFinger';
        }
      }
      return 'drawingStroke';
    }
    if (pointer === 'mouse') {
      return 'drawingStroke';
    }
    if (palmSized) {
      return 'palm';
    }
    const pen = this.find(this.pen);
    if (pen !== undefined && this.inPalmArea(x, y, pen.atX, pen.atY)) {
      return 'palm';
    }
    if (this.pen >= 0) {
      return this.heldIndex() < 0 ? 'heldFinger' : 'palm';
    }
    if (this.justLifted(tMs)) {
      return 'palm';
    }
    if (this.rules.fingerDrawing && !this.fingerDraws()) {
      return 'drawingStroke';
    }
    return 'scroll';
  }

  private moved(id: number, pointer: TouchPointer, x: number, y: number, radius: number | null,
    tMs: number): TouchMeaning {
    const d = this.find(id);
    if (d === undefined) {
      return 'palm';
    }
    d.atX = x;
    d.atY = y;
    const distance = Math.hypot(x - d.startX, y - d.startY);
    d.farthest = Math.max(d.farthest, distance);
    if (Math.hypot(x - d.restX, y - d.restY) > HOLD_SLOP_PT) {
      d.restX = x;
      d.restY = y;
      d.restMs = tMs;
    }
    if (Math.hypot(x - d.stillX, y - d.stillY) > STILL_SLOP_PT) {
      d.stillX = x;
      d.stillY = y;
      d.stillMs = tMs;
    }
    if (distance > MOVE_LIMIT_PT) {
      d.travelled = true;
    }
    const palmSized = pointer === 'finger' && radius !== null && radius >= this.rules.palmRadiusPt;
    if ((d.meaning === 'scroll' || d.meaning === 'heldFinger') &&
      (palmSized || (d.meaning === 'heldFinger' && d.travelled))) {
      d.meaning = 'palm';
    }
    return d.meaning;
  }

  private lifted(id: number, tMs: number): TouchMeaning {
    const d = this.find(id);
    if (d === undefined) {
      return 'palm';
    }
    const finger = d.pointer === 'finger';
    const slop = finger ? MOVE_LIMIT_PT : PEN_TAP_SLOP_PT;
    const time = finger ? FINGER_TAP_MS : PEN_TAP_MS;
    const tapped = d.onObject && !d.crowded && (d.meaning === 'scroll' || d.meaning === 'drawingStroke') &&
      d.farthest <= slop && tMs - d.startMs <= time;
    return tapped ? 'objectTap' : d.meaning;
  }

  /** The core's palm area (PEN-31): within PALM_AREA_PT of the pen, at most PALM_ABOVE_PT above it, on the writing
   * hand's side with PALM_SIDE_SLACK_PT across the pen's x; either side with no hand set. */
  private inPalmArea(x: number, y: number, penX: number, penY: number): boolean {
    const dx = x - penX;
    const dy = y - penY;
    if (Math.hypot(dx, dy) > PALM_AREA_PT || dy < -PALM_ABOVE_PT) {
      return false;
    }
    const hand = this.rules.writingHand;
    return hand === 'right' ? dx >= -PALM_SIDE_SLACK_PT : hand === 'left' ? dx <= PALM_SIDE_SLACK_PT : true;
  }

  letGoHeldFinger(tMs: number): boolean {
    const i = this.heldIndex();
    if (i < 0) {
      return false;
    }
    this.down[i].meaning = 'palm';
    this.palmMs = tMs;
    return true;
  }

  downIds(): number[] {
    return this.down.map((d: DownTouch) => d.id);
  }

  private heldIndex(): number {
    return this.down.findIndex((d: DownTouch) => d.meaning === 'heldFinger');
  }

  private justLifted(tMs: number): boolean {
    return !Number.isNaN(this.penUpMs) && tMs - this.penUpMs < PEN_GUARD_MS;
  }

  private fingerDraws(): boolean {
    return this.down.some((d: DownTouch) => d.meaning === 'drawingStroke' && d.id !== this.pen);
  }

  tap(fingers: number, taps: number, startMs: number, endMs: number): TouchTapAction {
    const penDuring = this.pen >= 0 ||
      (!Number.isNaN(this.penUpMs) && this.penUpMs + PEN_GUARD_MS > startMs && this.penUpMs <= endMs);
    const palmDuring = this.down.some((d: DownTouch) => d.meaning === 'palm' || d.meaning === 'heldFinger') ||
      (!Number.isNaN(this.palmMs) && this.palmMs >= startMs && this.palmMs <= endMs);
    if (penDuring || palmDuring) {
      return 'nothing';
    }
    if (taps === 1 && fingers === 2) {
      return this.rules.undoTap ? 'undo' : 'nothing';
    }
    if (taps === 1 && fingers === 3) {
      return this.rules.redoTap ? 'redo' : 'nothing';
    }
    if (taps === 2 && fingers === this.doubleTapFingers()) {
      return this.whiteboard ? 'fitEverything' : 'switchZoom';
    }
    return 'nothing';
  }

  zoomLimits(pageWidth: number, wholePage: number | null): TouchZoomLimits {
    if (this.whiteboard) {
      const board: TouchZoomLimits = { min: 0.1, max: 8 };
      return board;
    }
    const min = 0.5 * pageWidth;
    const limits: TouchZoomLimits = { min: wholePage === null ? min : Math.min(min, wholePage), max: 4 * pageWidth };
    return limits;
  }

  switchZoom(current: number, pageWidth: number): number {
    if (Math.abs(current / pageWidth - 1) >= PAGE_WIDTH_TOLERANCE) {
      this.previousZoom = current;
      this.previousWidth = pageWidth;
      return pageWidth;
    }
    if (!Number.isNaN(this.previousZoom) && Math.abs(this.previousWidth / pageWidth - 1) < PAGE_WIDTH_TOLERANCE) {
      return this.previousZoom;
    }
    return pageWidth;
  }

  doubleTapFingers(): number {
    return this.rules.fingerDrawing ? 2 : 1;
  }

  wouldDraw(pointer: TouchPointer, radius: number | null, tMs: number): boolean {
    if (this.rules.readMode) {
      return false;
    }
    if (pointer !== 'finger') {
      return true;
    }
    if (radius !== null && radius >= this.rules.palmRadiusPt) {
      return false;
    }
    if (this.pen >= 0 || this.justLifted(tMs)) {
      return false;
    }
    return this.rules.fingerDrawing && !this.fingerDraws();
  }

  isPalmSized(radius: number): boolean {
    return radius >= this.rules.palmRadiusPt;
  }

  heldFinger(): number[] {
    const i = this.heldIndex();
    return i < 0 ? [] : [this.down[i].startX, this.down[i].startY];
  }

  shapeHoldIn(nowMs: number): number {
    const delay = holdDelayMs(this.rules.holdToShape);
    const d = this.down.find((t: DownTouch) => t.meaning === 'drawingStroke');
    if (delay < 0 || d === undefined) {
      return -1;
    }
    if (!d.travelled) {
      return delay;
    }
    return Math.max(0, d.restMs + delay - nowMs);
  }

  longPress(nowMs: number): boolean {
    if (this.rules.readMode || this.pen >= 0 || this.justLifted(nowMs)) {
      return false;
    }
    const fingers = this.down.filter((d: DownTouch) => d.pointer === 'finger' && d.meaning !== 'palm');
    if (fingers.length !== 1) {
      return false;
    }
    const d = fingers[0];
    const still = !d.crowded && !d.travelled && d.farthest <= MOVE_LIMIT_PT && d.resting(nowMs);
    if (still && (d.meaning === 'scroll' || d.meaning === 'drawingStroke') && nowMs - d.startMs >= LONG_PRESS_MS) {
      d.meaning = 'longPress';
      return true;
    }
    return false;
  }

  scrollBlocked(nowMs: number): boolean {
    return this.pen >= 0 || this.justLifted(nowMs) ||
      this.down.some((d: DownTouch) => d.meaning === 'palm' || d.meaning === 'heldFinger' || d.meaning === 'longPress');
  }

  /** Recording needs the core's touch model. */
  recordTo(dir?: string | null): void {
  }

  reset(): void {
    this.down = [];
    this.pen = -1;
  }
}
