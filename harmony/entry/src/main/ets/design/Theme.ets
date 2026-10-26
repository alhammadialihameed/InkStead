// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { dark, light, ThemeColors } from './Tokens';

/** Token colors for the system color mode that EntryAbility stores in AppStorage. */
export function inkColors(colorMode: number): ThemeColors {
  return colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? dark : light;
}

export const DEFAULT_COLOR_MODE: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
