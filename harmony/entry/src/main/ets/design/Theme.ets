// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { dark, eink, light, ThemeColors } from './Tokens';

/**
 * The color mode AppStorage holds in e-ink mode (M9): not dark, so every screen draws its light
 * layout, and its own value, so every screen reads its colors again when the mode changes.
 */
export const EINK_COLOR_MODE: number = 100;

/** Token colors for the color mode that EntryAbility stores in AppStorage. */
export function inkColors(colorMode: number): ThemeColors {
  if (colorMode === EINK_COLOR_MODE) {
    return eink;
  }
  return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? dark : light;
}

export const DEFAULT_COLOR_MODE: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
