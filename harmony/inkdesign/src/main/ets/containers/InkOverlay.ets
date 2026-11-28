// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { DialogTokens, ListMenuTokens, PopoverTokens, SheetTokens } from '../ElementTokens';
import { ThemeColors } from '../Tokens';
import { InkTheme } from '../InkTheme';

/** AppStorage key of the eye comfort tint ('#AARRGGBB', '#00…' when off). */
export const INK_EYE_TINT_KEY: string = 'inkstead.eyeTint';

/** The colors of a sheet, menu or dialog of one theme under the eye comfort tint. Pure, for the tests. */
/** The API where sheets and dialogs learned hover mode (half-folded screens). */
const HOVER_MODE_API: number = 14;

export class InkOverlayLook {
  /** The panel, with the tint blended in (ArkUI draws overlays above the page's tint layer). */
  container: string = '';
  edge: string = '';
  content: string = '';
  muted: string = '';
  scrim: string = '';
  /** E-ink: no shadows. */
  flat: boolean = false;

  /** Sheet (group 2, element 5): sheet-container, sheet-edge, sheet-title, sheet-text. */
  static sheet(c: ThemeColors, eink: boolean, tint: string): InkOverlayLook {
    const look = new InkOverlayLook();
    look.container = InkOverlayLook.underTint(SheetTokens.container(c), tint);
    look.edge = SheetTokens.edge(c);
    look.content = SheetTokens.title(c);
    look.muted = SheetTokens.text(c);
    look.scrim = c.scrim;
    look.flat = eink;
    return look;
  }

  /** List menu (group 2, element 7): list-menu-container, list-menu-edge, list-menu-label, list-menu-title. */
  static menu(c: ThemeColors, eink: boolean, tint: string): InkOverlayLook {
    const look = new InkOverlayLook();
    look.container = InkOverlayLook.underTint(ListMenuTokens.container(c), tint);
    look.edge = ListMenuTokens.edge(c);
    look.content = ListMenuTokens.label(c);
    look.muted = ListMenuTokens.title(c);
    look.scrim = c.scrim;
    look.flat = eink;
    return look;
  }

  /** Popover (group 2, element 6): popover-panel, popover-edge, popover-text, popover-label. */
  static popover(c: ThemeColors, eink: boolean, tint: string): InkOverlayLook {
    const look = new InkOverlayLook();
    look.container = InkOverlayLook.underTint(PopoverTokens.panel(c), tint);
    look.edge = PopoverTokens.edge(c);
    look.content = PopoverTokens.text(c);
    look.muted = PopoverTokens.label(c);
    look.scrim = c.scrim;
    look.flat = eink;
    return look;
  }

  /** Dialog (group 1, element 16) as the system's dialogs show it: dialog-container, dialog-edge. */
  static dialog(c: ThemeColors, eink: boolean, tint: string): InkOverlayLook {
    const look = new InkOverlayLook();
    look.container = InkOverlayLook.underTint(DialogTokens.container(c), tint);
    look.edge = DialogTokens.edge(c);
    look.content = DialogTokens.title(c);
    look.muted = DialogTokens.message(c);
    look.scrim = c.scrim;
    look.flat = eink;
    return look;
  }

  /**
   * An opaque '#RRGGBB' color as it shows under a '#AARRGGBB' tint (normal blending), the way the
   * tint over the page blends with it. The color itself when the tint is off.
   */
  static underTint(color: string, tint: string): string {
    if (tint.length !== 9 || tint.startsWith('#00')) {
      return color;
    }
    const rgb = color.length === 9 ? color.substring(3) : color.substring(1);
    const a = InkOverlayLook.channel(tint, 1);
    let out = '#';
    for (let i = 0; i < 3; i++) {
      const v = InkOverlayLook.channel(rgb, i * 2);
      const t = InkOverlayLook.channel(tint, 3 + i * 2);
      out += InkOverlayLook.hex2(v * (1 - a) + t * a);
    }
    return out;
  }

  private static channel(hex: string, at: number): number {
    return parseInt(hex.substring(at, at + 2), 16) / 255;
  }

  private static hex2(v: number): string {
    return Math.round(Math.min(1, Math.max(0, v)) * 255).toString(16).toUpperCase().padStart(2, '0');
  }
}

/**
 * The overlays' options with their element tokens: Sheet, List menu, Popover and the system's
 * dialogs. ArkUI draws overlays above the page, so the eye comfort tint over the page doesn't
 * reach them and their own colors are the system's; these give them the theme's colors with the
 * tint blended in. Read when the overlay opens.
 */
export class InkOverlay {
  private static mode(): number {
    return AppStorage.get<number>(InkTheme.COLOR_MODE_KEY) ?? InkTheme.LIGHT;
  }

  private static tint(): string {
    return AppStorage.get<string>(INK_EYE_TINT_KEY) ?? '#00000000';
  }

  private static now(kind: string): InkOverlayLook {
    const mode = InkOverlay.mode();
    const c = InkTheme.colors(mode);
    const eink = InkTheme.isEink(mode);
    if (kind === 'menu') {
      return InkOverlayLook.menu(c, eink, InkOverlay.tint());
    }
    if (kind === 'popover') {
      return InkOverlayLook.popover(c, eink, InkOverlay.tint());
    }
    if (kind === 'dialog') {
      return InkOverlayLook.dialog(c, eink, InkOverlay.tint());
    }
    return InkOverlayLook.sheet(c, eink, InkOverlay.tint());
  }

  /** The Sheet's colors of the moment. */
  static sheetLook(): InkOverlayLook {
    return InkOverlay.now('sheet');
  }

  /** bindSheet options: the container, its 1 vp edge, the scrim; no shadow in e-ink mode. */
  static sheet(options: SheetOptions): SheetOptions {
    const s = InkOverlay.now('sheet');
    options.backgroundColor = s.container;
    options.maskColor = s.scrim;
    options.borderWidth = 1;
    options.borderColor = s.edge;
    if (s.flat) {
      options.shadow = { radius: 0 };
    }
    // HDS foldables: on a half-folded screen the sheet sits in one half, not across the crease (API 14).
    if (deviceInfo.sdkApiVersion >= HOVER_MODE_API) {
      options.enableHoverMode = true;
    }
    return options;
  }

  /** bindContentCover options: a cover fills the window like a screen, on the surface color. */
  static cover(options: ContentCoverOptions): ContentCoverOptions {
    options.backgroundColor = InkTheme.colors(InkOverlay.mode()).surface;
    return options;
  }

  /** bindMenu options: the List menu's container instead of the system's blur. */
  static menu(options?: MenuOptions): MenuOptions {
    const o: MenuOptions = options ?? {};
    o.backgroundColor = InkOverlay.now('menu').container;
    o.backgroundBlurStyle = BlurStyle.NONE;
    return o;
  }

  /** bindContextMenu options: the List menu's container instead of the system's blur. */
  static contextMenu(options?: ContextMenuOptions): ContextMenuOptions {
    const o: ContextMenuOptions = options ?? {};
    o.backgroundColor = InkOverlay.now('menu').container;
    o.backgroundBlurStyle = BlurStyle.NONE;
    return o;
  }

  /** promptAction.showDialog options in the Dialog's colors. */
  static dialog(options: promptAction.ShowDialogOptions): promptAction.ShowDialogOptions {
    const s = InkOverlay.now('dialog');
    options.backgroundColor = s.container;
    options.backgroundBlurStyle = BlurStyle.NONE;
    if (s.flat) {
      options.shadow = { radius: 0 };
    }
    // HDS foldables: a dialog on a half-folded screen keeps to one half (API 14).
    if (deviceInfo.sdkApiVersion >= HOVER_MODE_API) {
      options.enableHoverMode = true;
    }
    return options;
  }

  /** TimePickerDialog.show options in the Dialog's colors. */
  static timePicker(options: TimePickerDialogOptions): TimePickerDialogOptions {
    options.backgroundColor = InkOverlay.now('dialog').container;
    options.backgroundBlurStyle = BlurStyle.NONE;
    return options;
  }

  static datePicker(options: DatePickerDialogOptions): DatePickerDialogOptions {
    options.backgroundColor = InkOverlay.now('dialog').container;
    options.backgroundBlurStyle = BlurStyle.NONE;
    return options;
  }

  /** bindPopup's popupColor for a Popover; its 1 vp edge is drawn by the builder (popoverEdge). */
  static popupColor(): string {
    return InkOverlay.now('popover').container;
  }

  static popoverEdge(): string {
    return InkOverlay.now('popover').edge;
  }
}
