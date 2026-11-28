// SPDX-License-Identifier: GPL-3.0-or-later

import { ThemeColors } from '../Tokens';

/**
 * The selected state of a hand-made choice (a chip, a segment, a list row, a swatch): fill + accent edge. A container
 * fill alone measures 1.0–1.7:1 against the surface (contrast audit, 28 Nov 2026); the accent edge 6:1 or more. And
 * `outline` is decoration only: an interactive edge that must be seen uses `outlineStrong` (3.8:1).
 */
export class InkSelection {
  /** The selected edge's width, in vp. */
  static readonly EDGE: number = 1.5;

  /** Selected: the accent container fill; not selected: no fill (the surface shows). */
  static fill(c: ThemeColors, selected: boolean): string {
    return selected ? c.accentContainer : '#00000000';
  }

  /** Selected: the accent edge; not selected: none. */
  static edge(c: ThemeColors, selected: boolean): BorderOptions {
    return selected ? { width: InkSelection.EDGE, color: c.accent } : { width: 0 };
  }

  /** An interactive control's edge when it is not selected: outlineStrong, which can be seen (not `outline`). */
  static controlEdge(c: ThemeColors, selected: boolean): BorderOptions {
    return selected ? { width: InkSelection.EDGE, color: c.accent } : { width: 1, color: c.outlineStrong };
  }
}
