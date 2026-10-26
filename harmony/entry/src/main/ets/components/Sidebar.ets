// SPDX-License-Identifier: GPL-3.0-or-later

import { NavItem, SIDEBAR_BOTTOM, SIDEBAR_TOP } from '../common/Destinations';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';

/**
 * The app sidebar from design/app-frame.md: search field, Recent, Pinned, All notes, folders,
 * Tags, Voice notes, Study, Tasks, Trash, then sync status and the settings gear at the bottom.
 */
@Component
export struct Sidebar {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop selected: string = 'allNotes';
  onSelect: (id: string) => void = () => {
  };
  onOpenSettings: () => void = () => {
  };

  build() {
    Column() {
      Scroll() {
        Column() {
          this.searchField()
          ForEach(SIDEBAR_TOP, (item: NavItem) => {
            this.navRow(item)
          }, (item: NavItem) => item.id)

          Text($r('app.string.folders'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.c().onSurfaceMuted)
            .padding({ left: Spacing.s3, top: Spacing.s4, bottom: Spacing.s1 })
          Text($r('app.string.no_folders'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
            .padding({ left: Spacing.s3, top: Spacing.s2, bottom: Spacing.s4 })

          ForEach(SIDEBAR_BOTTOM, (item: NavItem) => {
            this.navRow(item)
          }, (item: NavItem) => item.id)
        }
        .alignItems(HorizontalAlign.Start)
        .padding(Spacing.s3)
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)

      Divider().color(this.c().outline)
      this.footer()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.c().surface)
    .id('sidebar')
  }

  @Builder
  searchField() {
    Row({ space: Spacing.s2 }) {
      InkIcon({
        path: IconPaths.search,
        iconSize: 20,
        color: this.isSelected('search') ? this.c().onAccentContainer : this.c().onSurfaceMuted
      })
      Text($r('app.string.search'))
        .fontSize(TypeSize.body)
        .fontColor(this.isSelected('search') ? this.c().onAccentContainer : this.c().onSurfaceMuted)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .margin({ bottom: Spacing.s2 })
    .borderRadius(Radius.m)
    .backgroundColor(this.isSelected('search') ? this.c().accentContainer : this.c().surfaceSunken)
    .onClick(() => this.onSelect('search'))
  }

  @Builder
  navRow(item: NavItem) {
    Row({ space: Spacing.s3 }) {
      InkIcon({
        path: item.icon,
        color: this.isSelected(item.id) ? this.c().onAccentContainer : this.c().onSurface
      })
      Text(item.label)
        .fontSize(TypeSize.body)
        .fontColor(this.isSelected(item.id) ? this.c().onAccentContainer : this.c().onSurface)
    }
    .width('100%')
    .height(Size.hitTarget)
    .padding({ left: Spacing.s3, right: Spacing.s3 })
    .borderRadius(Radius.m)
    .backgroundColor(this.isSelected(item.id) ? this.c().accentContainer : Color.Transparent)
    .onClick(() => this.onSelect(item.id))
  }

  @Builder
  footer() {
    Row({ space: Spacing.s2 }) {
      InkIcon({ path: IconPaths.synced, iconSize: 20, color: this.c().onSurfaceMuted })
      Text($r('app.string.sync_status_up_to_date'))
        .fontSize(TypeSize.footnote)
        .fontColor(this.c().onSurfaceMuted)
        .layoutWeight(1)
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
    .width('100%')
    .padding({ left: Spacing.s4, right: Spacing.s2, top: Spacing.s1, bottom: Spacing.s1 })
  }

  private isSelected(id: string): boolean {
    return this.selected === id;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
