// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { dark, eink, light, paper, ThemeColors } from './Tokens';

/**
 * The color mode AppStorage holds in e-ink mode (M9): not dark, so every screen draws its light
 * layout, and its own value, so every screen reads its colors again when the mode changes.
 */
export const EINK_COLOR_MODE: number = 100;

/**
 * The color mode AppStorage holds with the Paper theme (flow 8): a light theme with its own warm
 * colors, as on the iPad; not dark, and its own value so every screen reads its colors again.
 */
export const PAPER_COLOR_MODE: number = 101;

/** Token colors for the color mode that EntryAbility stores in AppStorage. */
export function inkColors(colorMode: number): ThemeColors {
  if (colorMode === EINK_COLOR_MODE) {
    return eink;
  }
  if (colorMode === PAPER_COLOR_MODE) {
    return paper;
  }
  return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? dark : light;
}

export const DEFAULT_COLOR_MODE: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
