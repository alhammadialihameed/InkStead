// SPDX-License-Identifier: GPL-3.0-or-later

import { NavItem, PHONE_NOTES_MENU, titleFor } from '../common/Destinations';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { ThemeColors } from '../design/Tokens';
import { InkMenuItemStyle, InkToolbar, InkToolbarButton } from 'inkdesign';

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
  onOpenSettings: () => void = () => {
  };
  onSelect: (id: string) => void = () => {
  };
  onQuickSwitch: () => void = () => {
  };
  onBack: () => void = () => {
  };

  build() {
    InkToolbar({
      title: titleFor(this.titleId),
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

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
