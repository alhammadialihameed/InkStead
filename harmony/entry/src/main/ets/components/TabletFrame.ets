// SPDX-License-Identifier: GPL-3.0-or-later

import { showsLibrary } from '../common/Destinations';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { Size, ThemeColors } from '../design/Tokens';
import { FrameHeader } from './FrameHeader';
import { LibraryGrid, PlaceholderView } from './LibraryGrid';
import { Sidebar } from './Sidebar';

/** Tablet layout: the permanent sidebar next to the selected place. */
@Component
export struct TabletFrame {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @State selected: string = 'allNotes';
  @Prop columns: number = 4;
  onOpenSettings: () => void = () => {
  };
  onOpenNotebook: (id: string) => void = () => {
  };

  build() {
    SideBarContainer(SideBarContainerType.Embed) {
      Sidebar({
        selected: this.selected,
        onSelect: (id: string) => {
          this.selected = id;
        },
        onOpenSettings: this.onOpenSettings
      })

      Column() {
        FrameHeader({ titleId: this.selected, showSettings: false })
        if (showsLibrary(this.selected)) {
          LibraryGrid({ columns: this.columns, onOpenNotebook: this.onOpenNotebook })
        } else {
          PlaceholderView()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.c().surface)
    }
    .showSideBar(true)
    .showControlButton(false)
    .autoHide(false)
    .sideBarPosition(SideBarPosition.Start)
    .sideBarWidth(Size.sidebarWidth)
    .minSideBarWidth(Size.sidebarWidth)
    .maxSideBarWidth(Size.sidebarWidth)
    .divider({ strokeWidth: 1, color: this.c().outline })
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
