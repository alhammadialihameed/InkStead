// SPDX-License-Identifier: GPL-3.0-or-later

import { LibraryItem } from 'libinkstead_ohos.so';
import { showsLibrary } from '../common/Destinations';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Size, ThemeColors } from '../design/Tokens';
import { FrameHeader } from './FrameHeader';
import { PlaceContent } from './PlaceContent';
import { Sidebar } from './Sidebar';
import { InkSidebarLook } from 'inkdesign';

/** Tablet layout: the permanent sidebar next to the selected place. */
@Component
export struct TabletFrame {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @StorageProp('inkstead.rtl') layoutRtl: boolean = false;
  @Link place: string;
  @Link folderPath: string;
  @Link selectedTag: string;
  @Prop columns: number = 4;
  onOpenSettings: () => void = () => {
  };
  onOpenSync: () => void = () => {
  };
  /** M8: the libraries on this tablet (Sync and devices › Libraries). */
  onOpenLibraries: () => void = () => {
  };
  onOpenItem: (item: LibraryItem) => void = () => {
  };
  onOpenHit: (path: string, line: number) => void = () => {
  };
  onQuickSwitch: () => void = () => {
  };

  aboutToAppear(): void {
    // The phone's Notes home is the side bar's job here: the library opens on All notes.
    if (this.place === 'notes') {
      this.place = 'allNotes';
    }
  }

  build() {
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
        // The library draws its own title bar, with Import and New (flow 1).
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
          onOpenSync: this.onOpenSync
        })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
    }
    .showSideBar(true)
    .showControlButton(false)
    .autoHide(false)
    // SideBarPosition is physical (Start is the left edge); in right-to-left layouts the sidebar
    // belongs on the right (UI-01 edge cases).
    .sideBarPosition(this.layoutRtl ? SideBarPosition.End : SideBarPosition.Start)
    .sideBarWidth(Size.sidebarWidth)
    .minSideBarWidth(Size.sidebarWidth)
    .maxSideBarWidth(Size.sidebarWidth)
    // Sidebar (group 2): the edge between the pane and the library in sidebar-edge.
    .divider({ strokeWidth: 1, color: InkSidebarLook.of(this.c()).edge })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
