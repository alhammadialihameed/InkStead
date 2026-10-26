// SPDX-License-Identifier: GPL-3.0-or-later

import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { display, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppKeys, Breakpoints } from '../common/Breakpoints';
import { DeviceSettings } from '../common/DeviceSettings';

const DOMAIN = 0x0000;
const TAG = 'Inkstead';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.storeColorMode(this.context.config.colorMode);
    DeviceSettings.init(this.context);
  }

  /** The editor watches this key and saves the open page. */
  onBackground(): void {
    AppStorage.setOrCreate<number>(AppKeys.BACKGROUND_AT, Date.now());
  }

  onConfigurationUpdate(config: Configuration): void {
    this.storeColorMode(config.colorMode);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.getMainWindow().then((win: window.Window) => {
      this.storeBreakpoint(win.getWindowProperties().windowRect.width);
      win.on('windowSizeChange', (size: window.Size) => {
        this.storeBreakpoint(size.width);
      });
    }).catch((err: BusinessError) => {
      hilog.error(DOMAIN, TAG, 'getMainWindow failed: %{public}s', JSON.stringify(err));
    });

    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
      }
    });
  }

  private storeColorMode(mode: ConfigurationConstant.ColorMode | undefined): void {
    AppStorage.setOrCreate<number>(AppKeys.COLOR_MODE, mode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
  }

  /** Window sizes arrive in px; breakpoints are in vp. */
  private storeBreakpoint(widthPx: number): void {
    const density = display.getDefaultDisplaySync().densityPixels;
    AppStorage.setOrCreate<string>(AppKeys.BREAKPOINT, Breakpoints.fromWidth(widthPx / density));
  }
}
