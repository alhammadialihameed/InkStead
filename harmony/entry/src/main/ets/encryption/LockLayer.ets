// SPDX-License-Identifier: GPL-3.0-or-later

import { ComponentContent, UIContext, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { currentSheetColors } from '../design/SheetStyle';
import { AppLockScreen, LockPlace } from './AppLockView';
import { Cover } from './CoverLoop';
import { LockFaults } from './LockFaults';

/** What ComponentContent passes to the builder; the lock screen needs nothing. */
class LockLayerParams {
}

@Builder
function lockLayer(_params: LockLayerParams) {
  Column() {
    AppLockScreen({ place: LockPlace.LAYER })
  }
  .width('100%')
  .height('100%')
}

/**
 * The lock screen as a dialog over the whole window (UI-26): above the sheets, dialogs and menus that are open in it,
 * which stay as they are. It is there from the first frame after the lock, and also when the lock's own window
 * (LockWindow) isn't there yet, can't be made or is taken away. What opens after it would be above it, so then it goes
 * to the top again (LockState.layerOpened); dialogs and toasts wait for the unlock (design/SheetStyle.ets).
 */
export class LockLayer implements Cover {
  private main: window.Window;
  private content: ComponentContent<LockLayerParams> | undefined = undefined;
  private raising: boolean = false;
  private again: boolean = false;

  constructor(main: window.Window) {
    this.main = main;
  }

  async open(): Promise<void> {
    LockFaults.check('layer');
    this.content = await this.show();
  }

  async close(): Promise<void> {
    const content = this.content;
    if (content !== undefined) {
      await this.ui().getPromptAction().closeCustomDialog(content);
      content.dispose();
      this.content = undefined;
    }
  }

  /** To the top: a new one opens before the old one closes, so nothing shows between them. */
  async raise(): Promise<void> {
    if (this.raising) {
      this.again = true;
      return;
    }
    this.raising = true;
    try {
      do {
        this.again = false;
        const old = this.content;
        if (old === undefined) {
          return;
        }
        const next = await this.show();
        if (this.content !== old) {
          // It closed meanwhile.
          await this.ui().getPromptAction().closeCustomDialog(next);
          next.dispose();
          return;
        }
        this.content = next;
        await this.ui().getPromptAction().closeCustomDialog(old);
        old.dispose();
      } while (this.again);
    } catch (e) {
      hilog.error(0x0000, 'Inkstead', 'app lock: its layer could not go to the top: %{public}s', errorText(e));
    } finally {
      this.raising = false;
    }
  }

  private ui(): UIContext {
    return this.main.getUIContext();
  }

  private async show(): Promise<ComponentContent<LockLayerParams>> {
    const ui = this.ui();
    const content = new ComponentContent<LockLayerParams>(ui, wrapBuilder<[LockLayerParams]>(lockLayer),
      new LockLayerParams());
    await ui.getPromptAction().openCustomDialog(content, {
      alignment: DialogAlignment.Center,
      autoCancel: false,
      isModal: true,
      // Also beside the safe area, where the dialog itself doesn't reach.
      maskColor: currentSheetColors().container,
      transition: TransitionEffect.IDENTITY,
      // Back doesn't close it.
      onWillDismiss: () => {
      }
    });
    return content;
  }
}
