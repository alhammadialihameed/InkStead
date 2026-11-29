// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { common } from '@kit.AbilityKit';
import { NavItem, PHONE_TABS, phoneNotesBack, phoneStartTab, phoneTabIndex, showsLibrary } from '../common/Destinations';
import { DeviceSettings } from '../common/DeviceSettings';
import { LibraryApi } from '../core/LibraryApi';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';
import { AppSettings } from '../common/AppSettings';
import { FrameHeader } from './FrameHeader';
import { PlaceholderView } from './Overlays';
import { PlaceContent } from './PlaceContent';
import { InkSidebarLook, InkTabBarItem, InkTabBarLook } from 'inkdesign';
import { Breakpoints } from '../common/Breakpoints';
import { Sidebar } from './Sidebar';

const NOTES_TAB = phoneTabIndex('notes');
/** The library's side bar on md (pf-harmony, QA-HM-2). */
const MD_SIDEBAR_WIDTH = 240;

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
  /** Flow 1 `select-phone`: Select mode's bar takes the tab bar's place, and its header the title bar's. */
  @StorageProp('inkstead.librarySelecting') selecting: boolean = false;
  /** md (tablet portrait, the open foldable): the Notes tab has the library's side bar at 240 vp (QA-HM-2). */
  @LocalStorageProp('inkstead.breakpoint') @Watch('onBreakpoint') breakpoint: string =
    AppStorage.get<string>('inkstead.breakpoint') ?? Breakpoints.SM;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  onOpenSync: () => void = () => {
  };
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
  /** The Notes home's My library row. */
  onOpenLibraries: () => void = () => {
  };

  aboutToAppear(): void {
    this.onBreakpoint();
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

  /**
   * The Notes tab's root: the Notes home on a phone (flow 1 `library-phone`), All notes beside the side bar on md
   * (pf-harmony: "Notes home becomes All notes with Recent").
   */
  onBreakpoint(): void {
    if (this.withSidebar()) {
      if (this.place === 'notes') {
        this.place = 'allNotes';
      }
    } else if (this.place === 'allNotes' && this.folderPath.length === 0) {
      this.place = 'notes';
    }
  }

  private withSidebar(): boolean {
    return Breakpoints.libraryHasSidebar(this.breakpoint);
  }

  /** A new library: Notes, where its first notebook is made. */
  onLibrarySwitched(): void {
    this.place = this.withSidebar() ? 'allNotes' : 'notes';
    this.folderPath = '';
    this.currentTab = NOTES_TAB;
    DeviceSettings.setLastPhoneTab('notes');
  }

  build() {
    Tabs({ barPosition: BarPosition.End, index: this.currentTab }) { // ink-native: HDS tab bar is the system Tabs holding InkTabBarItem (#236)
      ForEach(PHONE_TABS, (tab: NavItem, index: number) => {
        TabContent() {
          Column() {
            if (tab.id === 'notes' && this.withSidebar()) {
              this.notesWithSidebar()
            } else if (tab.id === 'notes') {
              if (!this.selecting) {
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
              }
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
                onOpenSync: this.onOpenSettings,
                onOpenLibraries: this.onOpenLibraries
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
    .barHeight(this.selecting && this.currentTab === NOTES_TAB ? 0 : InkTabBarLook.height(AppSettings.fontScale()))
    .barBackgroundColor(InkTabBarLook.of(this.c()).bar)
    .divider({ strokeWidth: 1, color: InkTabBarLook.of(this.c()).divider })
    .onChange((index: number) => {
      this.currentTab = index;
      DeviceSettings.setLastPhoneTab(PHONE_TABS[index].id);
    })
    .id('tabBar')
  }

  /** md: the library's side bar embedded at 240 vp beside the place, as on the tablet (the library has its title bar). */
  @Builder
  notesWithSidebar() {
    SideBarContainer(SideBarContainerType.Embed) {
      Sidebar({
        selected: this.place,
        folderPath: this.folderPath,
        selectedTag: this.selectedTag,
        onSelect: (id: string) => {
          if (id === 'allNotes') {
            this.folderPath = '';
          }
          if (id === 'tags') {
            this.selectedTag = '';
          }
          this.place = id;
        },
        onSelectFolder: (path: string) => {
          this.folderPath = path;
          this.place = 'allNotes';
        },
        onSelectTag: (tag: string) => {
          this.selectedTag = tag;
          this.place = 'tags';
        },
        onOpenSettings: this.onOpenSettings,
        onOpenSync: this.onOpenSync,
        onOpenLibraries: this.onOpenLibraries
      })
      Column() {
        if (!showsLibrary(this.place)) {
          FrameHeader({
            titleId: this.place,
            folderPath: this.folderPath,
            showSettings: false,
            onQuickSwitch: this.onQuickSwitch
          })
        }
        PlaceContent({
          place: this.place,
          folderPath: $folderPath,
          selectedTag: $selectedTag,
          columns: this.columns,
          ownTitleBar: true,
          onQuickSwitch: this.onQuickSwitch,
          onOpenItem: this.onOpenItem,
          onOpenHit: this.onOpenHit,
          onPlace: (id: string) => {
            this.place = id;
          },
          onOpenSync: this.onOpenSync,
          onOpenLibraries: this.onOpenLibraries
        })
      }
      .width('100%')
      .height('100%')
    }
    .showSideBar(true)
    .showControlButton(false)
    .autoHide(false)
    .sideBarPosition(this.layoutRtl ? SideBarPosition.End : SideBarPosition.Start)
    .sideBarWidth(MD_SIDEBAR_WIDTH)
    .minSideBarWidth(MD_SIDEBAR_WIDTH)
    .maxSideBarWidth(MD_SIDEBAR_WIDTH)
    .divider({ strokeWidth: 1, color: InkSidebarLook.of(this.c()).edge })
  }

  @Builder
  tabBar(tab: NavItem, index: number) {
    InkTabBarItem({ icon: tab.icon, label: tab.label, selected: index === this.currentTab, controlId: `tab-${tab.id}` })
  }

  /** Back is shown everywhere in the Notes tab but on the Notes home. */
  canGoBack(): boolean {
    return this.place !== 'notes' || this.folderPath.length > 0;
  }

  /** Returns true when it went back: a chosen tag, then a folder's parent, then the Notes home. */
  goBack(): boolean {
    if (this.place === 'tags' && this.selectedTag.length > 0) {
      this.selectedTag = '';
      return true;
    }
    const back = phoneNotesBack(this.place, this.folderPath);
    if (back === undefined) {
      return false;
    }
    this.place = back[0];
    this.folderPath = back[1];
    return true;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
