// SPDX-License-Identifier: GPL-3.0-or-later

import { display } from '@kit.ArkUI';
import { FoldRect, InkFold } from 'inkdesign';

/**
 * The folds of the window (docs/design-system/folds.md): the ability writes them to AppStorage under
 * AppKeys.FOLDS as JSON, in window vp, with the window's width; a flat or closed screen has none.
 */
export class FoldState {
  windowWidth: number = 0;
  folds: FoldRect[] = [];

  static parse(json: string): FoldState {
    const state = new FoldState();
    try {
      const raw = JSON.parse(json) as FoldJson;
      state.windowWidth = raw.windowWidth ?? 0;
      state.folds = raw.folds ?? [];
    } catch (e) {
      // Nothing stored yet: no folds.
    }
    return state;
  }

  /**
   * The creases of a half-folded screen in window vp: display px minus the window's place, over the density.
   * `creases` are the display's crease rectangles (left, top, width, height).
   */
  static fromCreases(creases: display.Rect[], windowLeft: number, windowTop: number, windowWidth: number,
    density: number): FoldState {
    const state = new FoldState();
    state.windowWidth = windowWidth / density;
    state.folds = creases.map((c: display.Rect): FoldRect => ({
      left: (c.left - windowLeft) / density,
      top: (c.top - windowTop) / density,
      right: (c.left - windowLeft + c.width) / density,
      bottom: (c.top - windowTop + c.height) / density
    }));
    return state;
  }

  /** Whether a fold splits the element at `box` (window vp): a bar across it then takes its compact form. */
  splits(box: FoldRect): boolean {
    return InkFold.across(box, this.folds) !== undefined;
  }

  /**
   * HDS sizes: the width of the larger part of `box` beside an up-and-down crease (half-folded), or
   * the box's own width when no crease splits it. A bar sized to it fits wholly in one half.
   */
  largerHalf(box: FoldRect): number {
    let best = box.right - box.left;
    for (const f of this.folds) {
      if (f.left > box.left && f.right < box.right && f.bottom - f.top >= f.right - f.left) {
        best = Math.min(best, Math.max(f.left - box.left, box.right - f.right));
      }
    }
    return best;
  }

  /** How far a floating bar at `box` moves to be wholly in one half. */
  shift(box: FoldRect): number {
    return InkFold.shiftFor(box, this.folds, this.windowWidth);
  }
}

/** What AppStorage holds. */
interface FoldJson {
  windowWidth?: number;
  folds?: FoldRect[];
}

/** An element's box in window vp from its area (onAreaChange). */
export function boxOf(area: Area): FoldRect {
  const x = area.globalPosition.x as number;
  const y = area.globalPosition.y as number;
  return { left: x, top: y, right: x + (area.width as number), bottom: y + (area.height as number) };
}

/**
 * HDS foldables: a centred card `width` vp wide (a dialog, a centre sheet, a toast) on a half-folded
 * screen: how far to move it so it sits wholly in one half, and the width it may take there
 * ([shift, maxWidth]). No crease, or none under it: [0, width].
 */
export function clearOfCrease(foldsJson: string, width: number): number[] {
  const state = FoldState.parse(foldsJson);
  const w = state.windowWidth;
  if (state.folds.length === 0 || w <= 0) {
    return [0, width];
  }
  const box: FoldRect = { left: (w - width) / 2, right: (w + width) / 2, top: 0, bottom: 100000 };
  const shift = state.shift(box);
  if (shift !== 0 || !state.splits(box)) {
    return [shift, width];
  }
  // Too wide for either half: as wide as the larger half allows, then moved into it.
  const room = state.largerHalf({ left: 0, right: w, top: 0, bottom: 100000 }) - 2 * 16;
  const narrow = Math.max(240, Math.min(width, room));
  const box2: FoldRect = { left: (w - narrow) / 2, right: (w + narrow) / 2, top: 0, bottom: 100000 };
  return [state.shift(box2), narrow];
}

