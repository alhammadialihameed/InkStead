// SPDX-License-Identifier: GPL-3.0-or-later

import { IconPaths } from '../design/IconPaths';
import { ReadingFont } from '../design/ReadingFont';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, LineHeight, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { BrandMark } from './FirstRunView';
import { InkIcon } from './InkIcon';

/**
 * "Your library is ready" (flow 11): under the library's notebooks after the first run made a new
 * library on this tablet. It says where the library lives and offers the sample notebook or a new
 * one; the line under it removes the sample. It stays until its close button hides it.
 */
@Component
export struct LibraryReadyCard {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.phone') phone: boolean = false;
  /** True while the sample notebook is still in the library. */
  @Prop hasSample: boolean = false;
  @State areaWidth: number = 0;
  onOpenSample: () => void = () => {
  };
  onNewNotebook: () => void = () => {
  };
  onDeleteSample: () => void = () => {
  };
  onHide: () => void = () => {
  };

  build() {
    Column({ space: Spacing.s3 }) {
      Row() {
        if (this.wide()) {
          Row({ space: 18 }) {
            BrandMark({ markHeight: 40 })
            this.words()
            this.buttons()
          }
          .layoutWeight(1)
          .alignItems(VerticalAlign.Center)
        } else {
          Column({ space: Spacing.s4 }) {
            Row({ space: 18 }) {
              BrandMark({ markHeight: 40 })
              this.words()
            }
            .width('100%')
            Row({ space: Spacing.s3 }) {
              this.buttons()
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
        }
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.close, color: this.c().onSurfaceMuted })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.ready_hide'))
        .onClick(() => this.onHide())
        .id('libraryReadyHide')
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .padding({ left: 22, top: 20, bottom: 20, right: 8 })
      .borderRadius(18)
      .backgroundColor(this.c().surfaceRaised)
      .border({ width: 1, color: this.c().outline, radius: 18 })

      if (this.hasSample) {
        Row({ space: Spacing.s2 }) {
          InkIcon({ path: IconPaths.info, color: this.c().onSurfaceMuted, iconSize: 16 })
          Text($r('app.string.ready_no_sample'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
          Text($r('app.string.ready_delete_sample'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().accent)
            .constraintSize({ minHeight: Size.hitTarget })
            .padding({ left: 4, right: 4 })
            .onClick(() => this.onDeleteSample())
            .id('libraryReadyDelete')
        }
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .onAreaChange((_old: Area, now: Area) => {
      this.areaWidth = Number(now.width);
    })
    .id('libraryReady')
  }

  /** The buttons beside the words when there is room and the text is not very large. */
  private wide(): boolean {
    const ui = this.getUIContext();
    const fontScale = ui.vp2px(1) > 0 ? ui.fp2px(1) / ui.vp2px(1) : 1;
    return this.areaWidth >= 640 && fontScale < 1.5;
  }

  @Builder
  words() {
    Column({ space: 2 }) {
      Text($r('app.string.ready_title'))
        .fontFamily(ReadingFont.SEMIBOLD)
        .fontSize(18)
        .lineHeight(24)
        .fontColor(this.c().onSurface)
        .accessibilityLevel('yes')
      Text() {
        Span(this.phone ? $r('app.string.ready_place_phone') : $r('app.string.ready_place_tablet'))
        Span(' ')
        Span(this.hasSample ? $r('app.string.ready_with_sample') : $r('app.string.ready_without_sample'))
      }
      .fontSize(TypeSize.subhead)
      .lineHeight(LineHeight.subhead)
      .fontColor(this.c().onSurfaceMuted)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  buttons() {
    if (this.hasSample) {
      Button($r('app.string.ready_open_sample'))
        .height(Size.hitTarget)
        .padding({ left: 18, right: 18 })
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .backgroundColor(this.c().surfaceRaised)
        .borderRadius(12)
        .border({ width: 1, color: this.c().outline, radius: 12 })
        .onClick(() => this.onOpenSample())
        .id('libraryReadyOpen')
    }
    Button() {
      Row({ space: Spacing.s2 }) {
        InkIcon({ path: IconPaths.plus, color: this.c().onAccent, iconSize: 18 })
        Text($r('app.string.new_notebook'))
          .fontSize(TypeSize.subhead)
          .fontWeight(FontWeights.headline)
          .fontColor(this.c().onAccent)
      }
    }
    .height(Size.hitTarget)
    .padding({ left: 18, right: 18 })
    .backgroundColor(this.c().accent)
    .borderRadius(12)
    .onClick(() => this.onNewNotebook())
    .id('libraryReadyNew')
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
