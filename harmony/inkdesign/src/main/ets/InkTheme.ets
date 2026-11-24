// SPDX-License-Identifier: GPL-3.0-or-later

import { ConfigurationConstant } from '@kit.AbilityKit';
import { ColorMetrics, LengthMetrics } from '@kit.ArkUI';
import { dark, eink, hcDark, hcLight, light, paper, Size, ThemeColors } from './Tokens';

/**
 * The six themes for the elements (#237). The app keeps its color mode in AppStorage under
 * COLOR_MODE_KEY: the system's light or dark, or one of the modes below. Every element reads it
 * itself, so a screen passes only content, variant and state; the gallery passes a theme to show
 * an element in each of the six.
 */
export class InkTheme {
  /** AppStorage key of the color mode. Decorators need literals, so @StorageProp repeats it. */
  static readonly COLOR_MODE_KEY: string = 'inkstead.colorMode';
  static readonly LIGHT: number = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  static readonly DARK: number = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  /** E-ink mode (M9): not dark, so screens draw their light layout, with its own value. */
  static readonly EINK: number = 100;
  /** The Paper theme (flow 8): a light theme with its own warm colors. */
  static readonly PAPER: number = 101;
  /** High contrast, light and dark (#237: 7:1 text, 4.5:1 parts). */
  static readonly HC_LIGHT: number = 102;
  static readonly HC_DARK: number = 103;

  /** How long a control waits for its screen to take a tap before it shows the screen's value again (ms). */
  static readonly RESYNC_MS: number = 150;

  /** The theme ids an element's `theme` takes; '' follows the app. Same names as design/tokens. */
  static readonly IDS: string[] = ['light', 'dark', 'paper', 'hc-light', 'hc-dark', 'eink'];

  /** Token colors for a color mode from AppStorage. */
  static colors(colorMode: number): ThemeColors {
    switch (colorMode) {
      case InkTheme.EINK:
        return eink;
      case InkTheme.PAPER:
        return paper;
      case InkTheme.HC_LIGHT:
        return hcLight;
      case InkTheme.HC_DARK:
        return hcDark;
      case InkTheme.DARK:
        return dark;
      default:
        return light;
    }
  }

  /** The color mode of a theme id ('light', 'hc-dark', …); an unknown id is light. */
  static modeOf(theme: string): number {
    switch (theme) {
      case 'dark':
        return InkTheme.DARK;
      case 'paper':
        return InkTheme.PAPER;
      case 'hc-light':
        return InkTheme.HC_LIGHT;
      case 'hc-dark':
        return InkTheme.HC_DARK;
      case 'eink':
        return InkTheme.EINK;
      default:
        return InkTheme.LIGHT;
    }
  }

  /** The color mode an element draws in: its own `theme` when set, else the app's. */
  static modeFor(theme: string, appColorMode: number): number {
    return theme.length > 0 ? InkTheme.modeOf(theme) : appColorMode;
  }

  /** E-ink: no animation, larger targets. */
  static isEink(colorMode: number): boolean {
    return colorMode === InkTheme.EINK;
  }

  /** The smallest touch target: 48 vp, 56 in e-ink mode. */
  static hitTarget(colorMode: number): number {
    return InkTheme.isEink(colorMode) ? Size.hitTargetEink : Size.hitTarget;
  }

  /** Animation length: none in e-ink mode. */
  static duration(ms: number, colorMode: number): number {
    return InkTheme.isEink(colorMode) ? 0 : ms;
  }

  /** The focus ring of every element (#237): 2 vp in focus-ring with a 2 vp gap. */
  static focusBox(c: ThemeColors): FocusBoxStyle {
    return {
      margin: LengthMetrics.vp(Size.focusWidth),
      strokeColor: ColorMetrics.resourceColor(c.focusRing),
      strokeWidth: LengthMetrics.vp(Size.focusWidth)
    };
  }
}
