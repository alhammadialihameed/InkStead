// SPDX-License-Identifier: GPL-3.0-or-later

import { NavItem, PHONE_TABS, showsLibrary } from '../common/Destinations';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { FrameHeader } from './FrameHeader';
import { InkIcon } from './InkIcon';
import { LibraryGrid, PlaceholderView } from './LibraryGrid';

const NOTES_TAB = 1;

/** Phone layout: Today, Notes, Study, Tasks and Voice in a bottom tab bar. */
@Component
export struct PhoneFrame {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State currentTab: number = NOTES_TAB;
  @Prop columns: number = 2;
  onOpenSettings: () => void = () => {
  };
  onOpenNotebook: (id: string) => void = () => {
  };

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
      ForEach(PHONE_TABS, (tab: NavItem, index: number) => {
        TabContent() {
          Column() {
            FrameHeader({ titleId: tab.id, showSettings: true, onOpenSettings: this.onOpenSettings })
            if (showsLibrary(tab.id)) {
              LibraryGrid({ columns: this.columns, onOpenNotebook: this.onOpenNotebook })
            } else {
              PlaceholderView()
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor(this.c().surface)
        }
        .tabBar(this.tabBar(tab, index))
      }, (tab: NavItem) => tab.id)
    }
    .scrollable(false)
    .barMode(BarMode.Fixed)
    .barBackgroundColor(this.c().surfaceRaised)
    .divider({ strokeWidth: 1, color: this.c().outline })
    .onChange((index: number) => {
      this.currentTab = index;
    })
    .id('tabBar')
  }

  @Builder
  tabBar(tab: NavItem, index: number) {
    Column({ space: Spacing.s1 }) {
      InkIcon({ path: tab.icon, color: this.tabColor(index) })
      Text(tab.label)
        .fontSize(TypeSize.caption)
        .fontWeight(FontWeights.caption)
        .fontColor(this.tabColor(index))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  private tabColor(index: number): string {
    return index === this.currentTab ? this.c().accent : this.c().onSurfaceMuted;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
