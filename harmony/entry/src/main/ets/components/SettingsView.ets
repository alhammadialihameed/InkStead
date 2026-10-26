// SPDX-License-Identifier: GPL-3.0-or-later

import { bundleManager } from '@kit.AbilityKit';
import { coreVersion, CoreVersion } from '../core/CoreBridge';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

function readAppVersion(): string {
  try {
    return bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
  } catch (e) {
    return '';
  }
}

/** Settings, with the About section that shows the core version. */
@Component
export struct SettingsView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  onBack: () => void = () => {
  };
  private core: CoreVersion = coreVersion();
  private appVersion: string = readAppVersion();

  build() {
    Column() {
      Row({ space: Spacing.s1 }) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => this.onBack())
        Text($r('app.string.settings'))
          .fontSize(TypeSize.title)
          .fontWeight(FontWeights.title)
          .fontColor(this.c().onSurface)
      }
      .width('100%')
      .height(Size.toolbarHeight)
      .padding({ left: Spacing.s2, right: Spacing.s4 })

      Scroll() {
        Column() {
          Column() {
            this.row($r('app.string.settings_sync_and_devices'), '')
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
          .margin({ top: Spacing.s4 })

          Text($r('app.string.settings_about'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.c().onSurfaceMuted)
            .padding({ left: Spacing.s4, top: Spacing.s6, bottom: Spacing.s2 })
          Column() {
            this.row($r('app.string.about_app_version'), this.appVersion)
            Divider().color(this.c().outline)
            if (this.core.isNative) {
              this.row($r('app.string.about_core_version'), this.core.value)
            } else {
              this.row($r('app.string.about_core_version'), $r('app.string.about_core_stub', this.core.value))
            }
            Divider().color(this.c().outline)
            this.row($r('app.string.about_license'), $r('app.string.about_license_value'))
          }
          .width('100%')
          .borderRadius(Radius.l)
          .backgroundColor(this.c().surfaceRaised)
          .id('about')
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: 640 })
        .padding({ left: Spacing.s4, right: Spacing.s4, bottom: Spacing.s8 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
  }

  @Builder
  row(label: Resource, value: ResourceStr) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      Text(value)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurfaceMuted)
    }
    .width('100%')
    .constraintSize({ minHeight: Size.hitTarget })
    .padding({ left: Spacing.s4, right: Spacing.s4, top: Spacing.s3, bottom: Spacing.s3 })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
