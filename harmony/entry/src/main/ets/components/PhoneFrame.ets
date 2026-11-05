// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { NavItem, PHONE_TABS } from '../common/Destinations';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { FrameHeader } from './FrameHeader';
import { InkIcon } from './InkIcon';
import { PlaceholderView } from './Overlays';
import { PlaceContent } from './PlaceContent';

const NOTES_TAB = 1;

/**
 * Phone layout: Today, Notes, Study, Tasks and Voice in a bottom tab bar. The Notes tab shows the
 * library; its title bar opens search, Recent, Tags, Trash and settings, and Back returns to the
 * parent folder or to All notes.
 */
@Component
export struct PhoneFrame {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State currentTab: number = NOTES_TAB;
  @Link place: string;
  @Link folderPath: string;
  @Link selectedTag: string;
  @Prop columns: number = 2;
  onOpenSettings: () => void = () => {
  };
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };
  onQuickSwitch: () => void = () => {
  };

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) {
      ForEach(PHONE_TABS, (tab: NavItem, index: number) => {
        TabContent() {
          Column() {
            if (tab.id === 'notes') {
              FrameHeader({
                titleId: this.place,
                showSettings: true,
                showBack: this.canGoBack(),
                onOpenSettings: this.onOpenSettings,
                onQuickSwitch: this.onQuickSwitch,
                onSelect: (id: string) => {
                  this.place = id;
                },
                onBack: () => {
                  this.goBack();
                }
              })
              PlaceContent({
                place: this.place,
                folderPath: $folderPath,
                selectedTag: $selectedTag,
                columns: this.columns,
                onOpenItem: this.onOpenItem,
                onOpenHit: this.onOpenHit,
                onPlace: (id: string) => {
                  this.place = id;
                },
                // Sync lives in Settings on the phone.
                onOpenSync: this.onOpenSettings
              })
            } else {
              FrameHeader({
                titleId: tab.id,
                showSettings: true,
                onOpenSettings: this.onOpenSettings,
                onQuickSwitch: this.onQuickSwitch,
                onSelect: (id: string) => {
                  this.place = id;
                  this.currentTab = NOTES_TAB;
                }
              })
              if (tab.id === 'today' || tab.id === 'study' || tab.id === 'tasks' || tab.id === 'voice') {
                PlaceContent({
                  place: tab.id,
                  folderPath: $folderPath,
                  selectedTag: $selectedTag,
                  columns: this.columns,
                  onOpenItem: this.onOpenItem,
                  onOpenHit: this.onOpenHit
                })
              } else {
                PlaceholderView()
              }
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

  /** Back is shown inside a folder and on Search, Recent, Tags and Trash. */
  canGoBack(): boolean {
    return this.place !== 'allNotes' || this.folderPath.length > 0;
  }

  /** Returns true when it went back. */
  goBack(): boolean {
    if (this.place === 'tags' && this.selectedTag.length > 0) {
      this.selectedTag = '';
      return true;
    }
    if (this.place !== 'allNotes') {
      this.place = 'allNotes';
      return true;
    }
    if (this.folderPath.length > 0) {
      const i = this.folderPath.lastIndexOf('/');
      this.folderPath = i < 0 ? '' : this.folderPath.substring(0, i);
      return true;
    }
    return false;
  }

  private tabColor(index: number): string {
    return index === this.currentTab ? this.c().accent : this.c().onSurfaceMuted;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
