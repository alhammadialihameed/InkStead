// SPDX-License-Identifier: GPL-3.0-or-later

import { NavItem, PHONE_NOTES_MENU, titleFor } from '../common/Destinations';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';
import { InkMenuItemStyle, InkToolbar, InkToolbarButton } from 'inkdesign';
import { requestNewCard } from '../study/NewCardSheet';

/**
 * Title bar of a library screen (Toolbar, group 2). Trailing: the quick switcher, and on phones search, a menu
 * with Recent, Tags and Trash, and the settings gear. `showBack` adds Back on the leading side
 * (phones, inside the Notes tab).
 */
@Component
export struct FrameHeader {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  @Prop titleId: string = '';
  @Prop showSettings: boolean = false;
  @Prop showBack: boolean = false;
  /** The open folder of All notes ('' at the library's root): its name is the title, the path above it the context. */
  @Prop folderPath: string = '';
  onOpenSettings: () => void = () => {
  };
  onSelect: (id: string) => void = () => {
  };
  onQuickSwitch: () => void = () => {
  };
  onBack: () => void = () => {
  };
  /** The library's own actions at the end of the bar (tablet: Search, Import, New; flow 1 title bar). */
  @BuilderParam libraryActions: () => void = this.noActions;

  @Builder
  noActions() {
  }

  build() {
    InkToolbar({
      title: this.title(),
      context: this.context(),
      showBack: this.showBack,
      backLabel: $r('app.string.back'),
      large: true,
      controlId: 'place',
      onBack: () => this.onBack()
    }) {
      InkToolbarButton({
        icon: IconPaths.note,
        label: $r('app.string.quick_switcher'),
        controlId: 'openSwitcher',
        onTap: () => this.onQuickSwitch()
      })
      if (this.titleId === 'study') {
        // + (New flashcard) on Study (#185).
        InkToolbarButton({
          icon: IconPaths.plus,
          label: $r('app.string.study_new_flashcard'),
          controlId: 'studyNewCard',
          onTap: () => requestNewCard()
        })
      }
      this.libraryActions()
      if (this.showSettings) {
        InkToolbarButton({
          icon: IconPaths.search,
          label: $r('app.string.search'),
          controlId: 'openSearch',
          onTap: () => this.onSelect('search')
        })
        InkToolbarButton({
          icon: IconPaths.more,
          label: $r('app.string.more'),
          controlId: 'placesMenu',
          hasMenu: true,
          menu: (): void => this.placesMenu()
        })
        InkToolbarButton({
          icon: IconPaths.settings,
          label: $r('app.string.settings'),
          controlId: 'openSettings',
          onTap: () => this.onOpenSettings()
        })
      }
    }
  }

  @Builder
  placesMenu() {
    Menu() {
      ForEach(PHONE_NOTES_MENU, (item: NavItem) => {
        MenuItem({ content: item.label })
          .attributeModifier(new InkMenuItemStyle())
          .onClick(() => this.onSelect(item.id))
      }, (item: NavItem) => item.id)
    }
  }

  private inFolder(): boolean {
    return (this.titleId === 'allNotes' || this.titleId === 'notes') && this.folderPath.length > 0;
  }

  /** Inside a folder the title is the folder's name (flow 1 `folder`), not "All notes". */
  private title(): ResourceStr {
    if (!this.inFolder()) {
      return titleFor(this.titleId);
    }
    const parts = this.folderPath.split('/');
    return parts[parts.length - 1];
  }

  /** "Library" over All notes; "Library ›", or "Library › Physics ›" in a folder inside a folder. */
  private context(): ResourceStr {
    if (this.titleId === 'allNotes' && this.folderPath.length === 0) {
      return $r('app.string.lib4_library');
    }
    if (!this.inFolder()) {
      return '';
    }
    const parents = this.folderPath.split('/');
    parents.pop();
    if (parents.length === 0) {
      return $r('app.string.lib4_context_root');
    }
    let root = 'Library';
    try {
      root = getContext(this).resourceManager.getStringSync($r('app.string.lib4_library').id);
    } catch (e) {
      // The English name stays.
    }
    return `${root} › ${parents.join(' › ')} ›`;
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
