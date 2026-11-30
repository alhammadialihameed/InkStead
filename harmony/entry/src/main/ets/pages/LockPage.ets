// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ComfortTintLayer } from '../design/SheetStyle';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { backWhileLocked, LockedBack } from '../encryption/AppLockModel';
import { AppLockScreen, LockPlace } from '../encryption/AppLockView';
import { LockedNote } from '../encryption/LockedNote';

const storage: LocalStorage = LocalStorage.getShared();

/**
 * What the app lock's own window shows (LockWindow): the lock screen, or in the main window the quick note of a capture
 * while locked, alone (UI-26). Back goes from the note to the lock screen, and from there it leaves Inkstead.
 */
@Entry(storage)
@Component
struct LockPage {
  @LocalStorageProp('lockShowsCapture') showsCapture: boolean = false;
  @StorageProp('inkstead.lockedCapture') capture: number = 0;
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** Counts the times Back was used on the quick note. */
  @State leave: number = 0;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;

  build() {
    Stack() {
      if (this.showsCapture && this.capture > 0) {
        // Another capture is another note: nothing of the one before stays.
        ForEach([this.capture], () => {
          LockedNote({ leave: this.leave })
        }, (capture: number) => `${capture}`)
      } else {
        AppLockScreen({ place: LockPlace.WINDOW })
      }
      ComfortTintLayer()
    }
    .width('100%')
    .height('100%')
    .direction(this.layoutRtl ? Direction.Rtl : Direction.Ltr)
    .backgroundColor(inkColors(this.colorMode).surface)
  }

  onBackPress(): boolean {
    const back: LockedBack = backWhileLocked(true, this.showsCapture && this.capture > 0);
    if (back === 'closeCapture') {
      this.leave++;
      return true;
    }
    // Back on its own would close this window, and with it the lock.
    (getContext(this) as common.UIAbilityContext).moveAbilityToBackground().catch((e: BusinessError) => {
      hilog.warn(0x0000, 'Inkstead', 'app lock: leaving failed: %{public}d', e.code);
    });
    return true;
  }
}
