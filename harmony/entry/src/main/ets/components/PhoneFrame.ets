// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { common } from '@kit.AbilityKit';
import { NavItem, PHONE_TABS, phoneStartTab, phoneTabIndex } from '../common/Destinations';
import { DeviceSettings } from '../common/DeviceSettings';
import { LibraryApi } from '../core/LibraryApi';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';
import { AppSettings } from '../common/AppSettings';
import { FrameHeader } from './FrameHeader';
import { PlaceholderView } from './Overlays';
import { PlaceContent } from './PlaceContent';
import { InkTabBarItem, InkTabBarLook } from 'inkdesign';

const NOTES_TAB = phoneTabIndex('notes');

/**
 * Phone layout: Notes, Today, Study, Tasks and Voice in a bottom tab bar. The Notes tab shows the
 * library; its title bar opens search, Recent, Tags, Trash and settings, and Back returns to the
 * parent folder or to All notes. The app opens on Notes for a new or empty library and otherwise
 * on the tab used last; another library becoming the app's library starts on Notes again.
 */
@Component
export struct PhoneFrame {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State currentTab: number = NOTES_TAB;
  @StorageProp('inkstead.librarySwitched') @Watch('onLibrarySwitched') librarySwitched: number = 0;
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

  aboutToAppear(): void {
    this.currentTab = phoneTabIndex(phoneStartTab(DeviceSettings.lastPhoneTab(), this.libraryEmpty()));
  }

  /** True when the library's top level has nothing in it (or cannot be read). */
  private libraryEmpty(): boolean {
    try {
      const api = LibraryApi.of(getContext(this) as common.UIAbilityContext);
      return api.list('', { field: 'name', ascending: true, foldersFirst: true }).length === 0;
    } catch (e) {
      return true;
    }
  }

  /** A new library: Notes, where its first notebook is made. */
  onLibrarySwitched(): void {
    this.currentTab = NOTES_TAB;
    DeviceSettings.setLastPhoneTab('notes');
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) { // ink-native: HDS tab bar is the system Tabs holding InkTabBarItem (#236)
      ForEach(PHONE_TABS, (tab: NavItem, index: number) => {
        TabContent() {
          Column() {
            if (tab.id === 'notes') {
              FrameHeader({
                titleId: this.place,
                folderPath: this.folderPath,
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
    .barHeight(InkTabBarLook.height(AppSettings.fontScale()))
    .barBackgroundColor(InkTabBarLook.of(this.c()).bar)
    .divider({ strokeWidth: 1, color: InkTabBarLook.of(this.c()).divider })
    .onChange((index: number) => {
      this.currentTab = index;
      DeviceSettings.setLastPhoneTab(PHONE_TABS[index].id);
    })
    .id('tabBar')
  }

  @Builder
  tabBar(tab: NavItem, index: number) {
    InkTabBarItem({ icon: tab.icon, label: tab.label, selected: index === this.currentTab })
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

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
