// SPDX-License-Identifier: GPL-3.0-or-later

import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/** The "All notes" grid. M0 shows empty placeholder tiles; the library arrives in M1. */
@Component
export struct LibraryGrid {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop columns: number = 2;
  private tiles: number[] = [0, 1, 2, 3, 4, 5, 6, 7];

  build() {
    Grid() {
      ForEach(this.tiles, (tile: number) => {
        GridItem() {
          this.placeholderTile()
        }
      }, (tile: number) => tile.toString())
    }
    .columnsTemplate(this.template())
    .columnsGap(Spacing.s4)
    .rowsGap(Spacing.s6)
    .padding(Spacing.s4)
    .width('100%')
    .layoutWeight(1)
    .id('libraryGrid')
  }

  @Builder
  placeholderTile() {
    Column() {
      Stack() {
        InkIcon({ path: IconPaths.notebook, color: this.c().outlineStrong })
      }
      .width('100%')
      .aspectRatio(0.75)
      .borderRadius(Radius.m)
      .border({ width: 1, color: this.c().outline })
      .backgroundColor(this.c().surfaceRaised)

      Text($r('app.string.placeholder_title'))
        .fontSize(TypeSize.subhead)
        .fontWeight(FontWeights.headline)
        .fontColor(this.c().onSurface)
        .margin({ top: Spacing.s2 })
    }
    .alignItems(HorizontalAlign.Start)
  }

  private template(): string {
    const parts: string[] = [];
    for (let i = 0; i < this.columns; i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** Stand-in for every place that has no screen yet. */
@Component
export struct PlaceholderView {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;

  build() {
    Column() {
      Text($r('app.string.placeholder_empty'))
        .fontSize(TypeSize.body)
        .fontColor(inkColors(this.colorMode).onSurfaceMuted)
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }
}
