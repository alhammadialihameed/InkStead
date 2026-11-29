// SPDX-License-Identifier: GPL-3.0-or-later

import { InkTheme, ThemeColors } from 'inkdesign';

/**
 * The color mode AppStorage holds in e-ink mode (M9): not dark, so every screen draws its light
 * layout, and its own value, so every screen reads its colors again when the mode changes.
 */
export const EINK_COLOR_MODE: number = InkTheme.EINK;

/**
 * The color mode AppStorage holds with the Paper theme (flow 8): a light theme with its own warm
 * colors, as on the iPad; not dark, and its own value so every screen reads its colors again.
 */
export const PAPER_COLOR_MODE: number = InkTheme.PAPER;

/** Token colors for the color mode that EntryAbility stores in AppStorage (InkTheme, the library's). */
export function inkColors(colorMode: number): ThemeColors {
  return InkTheme.colors(colorMode);
}

export const DEFAULT_COLOR_MODE: number = InkTheme.LIGHT;

/** Whether a color mode is dark: the dark theme, or high contrast on a dark appearance. */
export function isDarkMode(colorMode: number): boolean {
  return colorMode === InkTheme.DARK || colorMode === InkTheme.HC_DARK;
}

/**
 * Settings › Accessibility › Increase contrast (flow 8): a light or dark mode in high contrast (7:1 text, #237). Paper
 * turns into high-contrast light; e-ink stays as it is.
 */
export function withContrast(colorMode: number, on: boolean): number {
  if (!on || colorMode === InkTheme.EINK) {
    return colorMode;
  }
  return isDarkMode(colorMode) ? InkTheme.HC_DARK : InkTheme.HC_LIGHT;
}
