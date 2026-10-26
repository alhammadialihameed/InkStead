// SPDX-License-Identifier: GPL-3.0-or-later

import { titleFor } from '../common/Destinations';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** Title bar of a library screen, with the settings gear on phones. */
@Component
export struct FrameHeader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop titleId: string = '';
  @Prop showSettings: boolean = false;
  onOpenSettings: () => void = () => {
  };

  build() {
    Row() {
      Text(titleFor(this.titleId))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      if (this.showSettings) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.settings, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.settings'))
        .id('openSettings')
        .onClick(() => this.onOpenSettings())
      }
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding({ left: Spacing.s4, right: Spacing.s2 })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
