// SPDX-License-Identifier: GPL-3.0-or-later

// Settings › Accessibility › Colors for color blindness (flow 8, spec 09 UI-22): each highlight color also carries a
// shape on its swatch, so the colors are told apart by more than hue, as on Apple (HighlightMark.swift): yellow a
// circle, green a triangle, blue a square, pink a diamond, orange a star, in dark ink on the light colors.

import { Ink } from '../design/Tokens';
import { InkIcon } from '../components/InkIcon';

/** AppStorage key: the shapes are on (AppSettings.colorBlindMarks). */
export const COLOR_BLIND_KEY: string = 'inkstead.colorBlindMarks';

/** The shapes in the order of HIGHLIGHT_COLORS, as SVG paths on the 24-unit icon grid (InkIcon). */
export const HIGHLIGHT_SHAPES: string[] = [
  'M 12 2 A 10 10 0 1 1 11.98 2 Z',
  'M 12 2 L 22 22 L 2 22 Z',
  'M 3 3 L 21 3 L 21 21 L 3 21 Z',
  'M 12 1 L 23 12 L 12 23 L 1 12 Z',
  'M 12 1 L 15 8.6 L 23 9 L 16.8 14.2 L 19 22 L 12 17.6 L 5 22 L 7.2 14.2 L 1 9 L 9 8.6 Z'
];

/** The shape over the swatch of highlight color `index` when `on`; nothing otherwise. */
@Builder
export function highlightShape(index: number, on: boolean) {
  if (on && index >= 0 && index < HIGHLIGHT_SHAPES.length) {
    InkIcon({ path: HIGHLIGHT_SHAPES[index], color: Ink.inkBlack, fillColor: Ink.inkBlack, iconSize: 12 })
      .hitTestBehavior(HitTestMode.Transparent)
      .accessibilityLevel('no')
  }
}
