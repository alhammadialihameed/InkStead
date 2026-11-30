// SPDX-License-Identifier: GPL-3.0-or-later

import { promptAction } from '@kit.ArkUI';
import { InkOverlay, InkOverlayLook } from 'inkdesign';
import { deviceInfo } from '@kit.BasicServicesKit';
import { clearOfCrease } from '../common/Folds';
import { LockState } from '../encryption/LockState';
import { DisplayKeys } from '../common/DisplaySettings';
import { AppKeys } from '../common/Breakpoints';
import { DEFAULT_COLOR_MODE, EINK_COLOR_MODE, inkColors } from './Theme';
import { ThemeColors } from './Tokens';

/*
 * Sheets, dialogs, menus and pickers (M9). ArkUI draws them in an overlay above the page, so the
 * eye comfort tint that Index and WindowPage lay over the page does not reach them. Their colors
 * come from the design system's Sheet, List menu and Dialog elements (InkOverlay in the library),
 * with the same tint blended in; every bindSheet, bindContentCover, bindMenu, bindContextMenu,
 * promptAction.showDialog and TimePickerDialog.show goes through here.
 */

/** The colors of every sheet, dialog and menu. */
export interface SheetColors {
  /** The background, with the eye comfort tint blended in. */
  container: string;
  content: string;
  muted: string;
  scrim: string;
  /** The Sheet's 1 vp edge (sheet-edge). */
  border: string;
}

/** An opaque '#RRGGBB' token color as it shows under a '#AARRGGBB' tint (InkOverlayLook.underTint). */
export function underTint(color: string, tint: string): string {
  return InkOverlayLook.underTint(color, tint);
}

/** The sheet colors of a theme under a tint ('#AARRGGBB', '#00…' when off). */
export function sheetColorsOf(c: ThemeColors, eink: boolean, tint: string): SheetColors {
  const look = InkOverlayLook.sheet(c, eink, tint);
  return {
    container: look.container,
    content: look.content,
    muted: look.muted,
    scrim: look.scrim,
    border: look.edge
  };
}

/** The sheet colors for a color mode (Theme) and a tint. */
export function sheetColors(colorMode: number, tint: string): SheetColors {
  return sheetColorsOf(inkColors(colorMode), colorMode === EINK_COLOR_MODE, tint);
}

/** The sheet colors of the moment, from what EntryAbility and DisplaySettings keep in AppStorage. */
export function currentSheetColors(): SheetColors {
  return sheetColors(AppStorage.get<number>(AppKeys.COLOR_MODE) ?? DEFAULT_COLOR_MODE,
    AppStorage.get<string>(DisplayKeys.EYE_TINT) ?? '#00000000'); // ink-content: no eye-comfort tint: the transparent default of the tint setting
}

/*
 * The app lock (UI-26). Nothing may be above it, also not what something in the background opens after it: a dialog, a
 * toast, the share panel and a save screen wait for the unlock (lockedDialog, inkToast, LockState.whileUnlocked). A
 * sheet, full-screen cover or menu that still opens tells the lock here, which goes above it again.
 */
function tellsLock(then?: () => void): () => void {
  return () => {
    then?.();
    LockState.layerOpened();
  };
}

/** promptAction.showDialog, once Inkstead is unlocked. */
export async function lockedDialog(options: promptAction.ShowDialogOptions):
  Promise<promptAction.ShowDialogSuccessResponse> {
  await LockState.unlocked();
  return promptAction.showDialog(options);
}

/** bindSheet options in the Sheet's colors (InkOverlay.sheet). */
export function inkSheet(options: SheetOptions): SheetOptions {
  options.onAppear = tellsLock(options.onAppear);
  return InkOverlay.sheet(options);
}

/** bindContentCover options on the screen's surface; a cover carries its own ComfortTintLayer. */
export function inkCover(options: ContentCoverOptions): ContentCoverOptions {
  options.onAppear = tellsLock(options.onAppear);
  return InkOverlay.cover(options);
}

/** bindMenu options in the List menu's colors. */
export function inkMenu(options?: MenuOptions): MenuOptions {
  const menu = InkOverlay.menu(options);
  menu.onAppear = tellsLock(menu.onAppear);
  return menu;
}

/** bindContextMenu options in the List menu's colors. */
export function inkContextMenu(options?: ContextMenuOptions): ContextMenuOptions {
  const menu = InkOverlay.contextMenu(options);
  menu.onAppear = tellsLock(menu.onAppear);
  return menu;
}

/** promptAction.showDialog options in the Dialog's colors. */
export function inkDialog(options: promptAction.ShowDialogOptions): promptAction.ShowDialogOptions {
  return InkOverlay.dialog(options);
}

/** TimePickerDialog.show options in the Dialog's colors. */
export function inkTimePicker(options: TimePickerDialogOptions): TimePickerDialogOptions {
  return InkOverlay.timePicker(options);
}

/** DatePickerDialog.show options in the Dialog's colors. */
export function inkDatePicker(options: DatePickerDialogOptions): DatePickerDialogOptions {
  return InkOverlay.datePicker(options);
}

/**
 * The eye comfort tint as a layer that takes no touches: the last child of a Stack that fills a
 * window (Index, WindowPage) or a full-screen cover, which ArkUI draws above the page's tint.
 */
@Component
export struct ComfortTintLayer {
  @StorageProp('inkstead.eyeTint') eyeTint: string = '#00000000'; // ink-content: no eye-comfort tint: the transparent default of the tint setting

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

/**
 * Every toast goes through here (HDS foldables): on a half-folded screen it moves into the larger
 * half, off the crease, and on API 14+ it uses hover mode too. While Inkstead is locked none shows: it can name a note
 * or a person, and would lie over the lock. The newest one shows after the unlock.
 */
export function inkToast(options: promptAction.ShowToastOptions): void {
  LockState.whenUnlocked('toast', () => showToast(options));
}

function showToast(options: promptAction.ShowToastOptions): void {
  const fit = clearOfCrease(AppStorage.get<string>('inkstead.folds') ?? '', TOAST_WIDTH);
  if (fit[0] !== 0) {
    options.offset = { dx: fit[0], dy: 0 };
  }
  if (deviceInfo.sdkApiVersion >= 14) {
    options.enableHoverMode = true;
  }
  promptAction.showToast(options);
}

/** About how wide a toast draws, for keeping it off a crease. */
const TOAST_WIDTH: number = 280;

