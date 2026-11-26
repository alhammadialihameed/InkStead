// SPDX-License-Identifier: GPL-3.0-or-later

/*
 * Folds (nothing on the hinge, docs/design-system/folds.md). A half-open foldable's crease splits the window; a
 * control across it is hard to see and to press. The pattern, the same on every platform:
 *
 *  1. The app frame knows the folds: the creases that separate the window, in window vp (HarmonyOS:
 *     display.getCurrentFoldCreaseRegion() while the fold status is half folded).
 *  2. A bar that runs across the window takes its compact form while a fold splits it, so each half holds a
 *     phone-width bar.
 *  3. A floating bar moves clear of the fold to the nearer side it fits on.
 *
 * A crease can be a line (0 vp wide): an element reaching over the line is across it.
 */

/** A rectangle in window vp. */
export interface FoldRect {
  left: number;
  top: number;
  right: number;
  bottom: number;
}

export class InkFold {
  /** True when `box` reaches over `fold` (a 0-wide fold included); touching it is not over it. */
  static crosses(box: FoldRect, fold: FoldRect): boolean {
    return box.left < fold.right && box.right > fold.left && box.top < fold.bottom && box.bottom > fold.top;
  }

  /** The first fold that `box` reaches over, or undefined. */
  static across(box: FoldRect, folds: FoldRect[]): FoldRect | undefined {
    for (const f of folds) {
      if (InkFold.crosses(box, f)) {
        return f;
      }
    }
    return undefined;
  }

  /**
   * How far to move a span starting at `x` and `width` wide, so it no longer reaches over `fold` and stays
   * within `min`..`max`: toward the side it moves least on, of the sides it fits; 0 when it fits on neither.
   */
  static shiftClear(x: number, width: number, fold: FoldRect, min: number, max: number): number {
    const toStart = fold.left - (x + width);
    const toEnd = fold.right - x;
    const fitsStart = x + toStart >= min;
    const fitsEnd = x + width + toEnd <= max;
    if (fitsStart && fitsEnd) {
      return -toStart <= toEnd ? toStart : toEnd;
    }
    if (fitsStart) {
      return toStart;
    }
    if (fitsEnd) {
      return toEnd;
    }
    return 0;
  }

  /** How far a floating bar at `box` moves to be clear of the folds, within a window `windowWidth` vp wide. */
  static shiftFor(box: FoldRect, folds: FoldRect[], windowWidth: number): number {
    const fold = InkFold.across(box, folds);
    return fold === undefined ? 0 : InkFold.shiftClear(box.left, box.right - box.left, fold, 0, windowWidth);
  }
}
