// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** AppStorage key the audience page shows: the current slide's whole HTML document. */
export const AUDIENCE_SLIDE_KEY = 'inkstead.audienceSlide';
/** AppStorage key: how far down the current slide is scrolled, 0 to 1. */
export const AUDIENCE_SCROLL_KEY = 'inkstead.audienceScroll';
const WINDOW_NAME = 'inkstead-audience';

/**
 * The slide alone on a second display (LRN-12 presenter view): a window created on that display
 * (`window.createWindow` with its displayId) that loads slides/AudiencePage, which follows the
 * slide through AppStorage. Without a second display nothing opens and open() resolves false.
 */
export class AudienceDisplay {
  private win: window.Window | undefined = undefined;

  async open(context: common.UIAbilityContext): Promise<boolean> {
    if (this.win !== undefined) {
      return true;
    }
    try {
      const main = display.getDefaultDisplaySync();
      const all: display.Display[] = await display.getAllDisplays();
      const other = all.find((d: display.Display) => d.id !== main.id && d.state !== display.DisplayState.STATE_OFF);
      if (other === undefined) {
        return false;
      }
      const config: window.Configuration = {
        name: WINDOW_NAME,
        windowType: window.WindowType.TYPE_DIALOG,
        ctx: context,
        displayId: other.id
      };
      const win = await window.createWindow(config);
      await win.setUIContent('slides/AudiencePage');
      await win.resize(other.width, other.height);
      await win.moveWindowTo(0, 0);
      try {
        await win.setWindowLayoutFullScreen(true);
      } catch (e) {
        // A dialog window may not go full screen; it already covers the display.
      }
      await win.showWindow();
      this.win = win;
      return true;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'second display failed: %{public}s', (e as BusinessError).message);
      return false;
    }
  }

  show(doc: string): void {
    AppStorage.setOrCreate<number>(AUDIENCE_SCROLL_KEY, 0);
    AppStorage.setOrCreate<string>(AUDIENCE_SLIDE_KEY, doc);
  }

  /** The slide on the second display, as far down as the one here. */
  scrollTo(at: number): void {
    AppStorage.setOrCreate<number>(AUDIENCE_SCROLL_KEY, at);
  }

  close(): void {
    const win = this.win;
    this.win = undefined;
    if (win !== undefined) {
      win.destroyWindow().catch((e: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'closing the audience window failed: %{public}s', e.message);
      });
    }
  }
}
