// SPDX-License-Identifier: GPL-3.0-or-later

import { ComponentContent, UIContext, window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { errorText } from '../core/CoreBridge';
import { currentSheetColors } from '../design/SheetStyle';
import { AppLockScreen, LockPlace } from './AppLockView';
import { LayerHost } from './LayerStack';
import { LockFaults } from './LockFaults';

/** closeCustomDialog: there is no dialog with this content. */
const NOT_THERE: number = 103303;

/** What ComponentContent passes to the builder: who hears that the layer went away. */
export class LockLayerParams {
  gone: () => void;

  constructor(gone: () => void) {
    this.gone = gone;
  }
}

@Builder
function lockLayer(params: LockLayerParams) {
  Column() {
    AppLockScreen({ place: LockPlace.LAYER })
  }
  .width('100%')
  .height('100%')
  // Also when the system or the page takes it away (the dialog's own event for that needs API 19).
  .onDisAppear(() => params.gone())
}

/**
 * The lock screen as a dialog over the whole window (UI-26): above the sheets, dialogs and menus that are open in it,
 * which stay as they are. It is there from the first frame after the lock, and also when the lock's own window
 * (LockWindow) isn't there yet, can't be made or is taken away. What opens after it would be above it, so then it goes
 * to the top again (LockState.layerOpened); dialogs and toasts wait for the unlock (design/SheetStyle.ets). LayerStack
 * keeps each layer until it has really closed.
 */
export class LockLayer implements LayerHost<ComponentContent<LockLayerParams>> {
  private main: window.Window;

  constructor(main: window.Window) {
    this.main = main;
  }

  async hide(layer: ComponentContent<LockLayerParams>): Promise<void> {
    try {
      await this.ui().getPromptAction().closeCustomDialog(layer);
    } catch (e) {
      if ((e as BusinessError).code === NOT_THERE) {
        // It went away already.
        return;
      }
      hilog.error(0x0000, 'Inkstead', 'app lock: a layer could not close: %{public}s', errorText(e));
      throw new Error(errorText(e));
    }
    layer.dispose();
  }

  async show(gone: () => void, made: (layer: ComponentContent<LockLayerParams>) => void):
    Promise<ComponentContent<LockLayerParams>> {
    LockFaults.check('layer');
    const ui = this.ui();
    const content = new ComponentContent<LockLayerParams>(ui, wrapBuilder<[LockLayerParams]>(lockLayer),
      new LockLayerParams(gone));
    try {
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
    } catch (e) {
      content.dispose();
      throw new Error(errorText(e));
    }
    return content;
  }

  private ui(): UIContext {
    return this.main.getUIContext();
  }
}
