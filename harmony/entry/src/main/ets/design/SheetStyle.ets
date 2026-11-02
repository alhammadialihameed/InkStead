// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { DisplayKeys } from '../common/DisplaySettings';
import { AppKeys } from '../common/Breakpoints';
import { DEFAULT_COLOR_MODE, EINK_COLOR_MODE, inkColors } from './Theme';
import { ThemeColors } from './Tokens';

/*
 * Sheets, dialogs, menus and pickers (M9). ArkUI draws them in an overlay above the page, so the
 * eye comfort tint that Index and WindowPage lay over the page does not reach them, and their own
 * colors are the system's. This is the one place that gives them the token colors with the same
 * tint already blended in; every bindSheet, bindContentCover, bindMenu, bindContextMenu,
 * promptAction.showDialog and TimePickerDialog.show goes through it.
 */

/** The colors of every sheet, dialog and menu. */
export interface SheetColors {
  /** The background, with the eye comfort tint blended in. */
  container: string;
  content: string;
  muted: string;
  scrim: string;
  /** An edge in e-ink mode, where there are no shadows; undefined elsewhere. */
  border: string | undefined;
}

function channel(hex: string, at: number): number {
  return parseInt(hex.substring(at, at + 2), 16) / 255;
}

function hex2(v: number): string {
  return Math.round(Math.min(1, Math.max(0, v)) * 255).toString(16).toUpperCase().padStart(2, '0');
}

/**
 * An opaque '#RRGGBB' token color as it shows under a '#AARRGGBB' tint (normal blending), the
 * way the tint over the page blends with it. Returns the color itself when the tint is off.
 */
export function underTint(color: string, tint: string): string {
  if (tint.length !== 9 || tint.startsWith('#00')) {
    return color;
  }
  const rgb = color.length === 9 ? color.substring(3) : color.substring(1);
  const a = channel(tint, 1);
  let out = '#';
  for (let i = 0; i < 3; i++) {
    const c = channel(rgb, i * 2);
    const t = channel(tint, 3 + i * 2);
    out += hex2(c * (1 - a) + t * a);
  }
  return out;
}

/** The sheet colors of a theme under a tint ('#AARRGGBB', '#00…' when off). */
export function sheetColorsOf(c: ThemeColors, eink: boolean, tint: string): SheetColors {
  return {
    container: underTint(c.surfaceRaised, tint),
    content: c.onSurface,
    muted: c.onSurfaceMuted,
    scrim: c.scrim,
    border: eink ? c.outlineStrong : undefined
  };
}

/** The sheet colors for a color mode (Theme) and a tint. */
export function sheetColors(colorMode: number, tint: string): SheetColors {
  return sheetColorsOf(inkColors(colorMode), colorMode === EINK_COLOR_MODE, tint);
}

/** The sheet colors of the moment, from what EntryAbility and DisplaySettings keep in AppStorage. */
export function currentSheetColors(): SheetColors {
  return sheetColors(AppStorage.get<number>(AppKeys.COLOR_MODE) ?? DEFAULT_COLOR_MODE,
    AppStorage.get<string>(DisplayKeys.EYE_TINT) ?? '#00000000');
}

/** bindSheet options with the token colors and the tint; read when the sheet opens. */
export function inkSheet(options: SheetOptions): SheetOptions {
  const s = currentSheetColors();
  options.backgroundColor = s.container;
  options.maskColor = s.scrim;
  if (s.border !== undefined) {
    options.borderWidth = 1;
    options.borderColor = s.border;
    options.shadow = { radius: 0 };
  }
  return options;
}

/**
 * bindContentCover options with the screen's surface color. A cover fills the window like a
 * screen, so it carries its own ComfortTintLayer instead of a blended color.
 */
export function inkCover(options: ContentCoverOptions): ContentCoverOptions {
  options.backgroundColor = inkColors(AppStorage.get<number>(AppKeys.COLOR_MODE) ?? DEFAULT_COLOR_MODE).surface;
  return options;
}

/** bindMenu options with the token colors and the tint, instead of the system's blur. */
export function inkMenu(options?: MenuOptions): MenuOptions {
  const o: MenuOptions = options ?? {};
  o.backgroundColor = currentSheetColors().container;
  o.backgroundBlurStyle = BlurStyle.NONE;
  return o;
}

/** bindContextMenu options with the token colors and the tint, instead of the system's blur. */
export function inkContextMenu(options?: ContextMenuOptions): ContextMenuOptions {
  const o: ContextMenuOptions = options ?? {};
  o.backgroundColor = currentSheetColors().container;
  o.backgroundBlurStyle = BlurStyle.NONE;
  return o;
}

/** promptAction.showDialog options with the token colors and the tint; read when it shows. */
export function inkDialog(options: promptAction.ShowDialogOptions): promptAction.ShowDialogOptions {
  const s = currentSheetColors();
  options.backgroundColor = s.container;
  options.backgroundBlurStyle = BlurStyle.NONE;
  if (s.border !== undefined) {
    options.shadow = { radius: 0 };
  }
  return options;
}

/** TimePickerDialog.show options with the token colors and the tint. */
export function inkTimePicker(options: TimePickerDialogOptions): TimePickerDialogOptions {
  options.backgroundColor = currentSheetColors().container;
  options.backgroundBlurStyle = BlurStyle.NONE;
  return options;
}

/**
 * The eye comfort tint as a layer that takes no touches: the last child of a Stack that fills a
 * window (Index, WindowPage) or a full-screen cover, which ArkUI draws above the page's tint.
 */
@Component
export struct ComfortTintLayer {
  @StorageProp('inkstead.eyeTint') eyeTint: string = '#00000000';

  build() {
    Column()
      .width('100%')
      .height('100%')
      .position({ x: 0, y: 0 })
      .backgroundColor(this.eyeTint)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no')
      .visibility(this.eyeTint.startsWith('#00') ? Visibility.None : Visibility.Visible)
  }
}
