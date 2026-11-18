// SPDX-License-Identifier: GPL-3.0-or-later

import { NavItem, PHONE_NOTES_MENU, titleFor } from '../common/Destinations';
import { edges } from '../common/Format';
import { IconPaths } from '../design/IconPaths';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import { InkIcon } from './InkIcon';
import { inkMenu } from '../design/SheetStyle';
import { InkButton, InkButtonVariant } from 'inkdesign';
import { requestNewCard } from '../study/NewCardSheet';

/**
 * Title bar of a library screen. Trailing: the quick switcher, and on phones search, a menu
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
    Row({ space: Spacing.s1 }) {
      if (this.showBack) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.back, color: this.c().onSurface, directional: true })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.back'))
        .onClick(() => this.onBack())
        .id('placeBack')
      }
      Text(titleFor(this.titleId))
        .fontSize(TypeSize.title)
        .fontWeight(FontWeights.title)
        .fontColor(this.c().onSurface)
        .maxLines(1)
        .layoutWeight(1)
      if (this.titleId === 'study') {
        // + (New flashcard) on Study (#185).
        InkButton({
          label: $r('app.string.study_new_flashcard'),
          variant: InkButtonVariant.Quiet,
          iconOnly: true,
          onTap: () => requestNewCard()
        }) {
          InkIcon({ path: IconPaths.plus, color: this.c().onSurface })
        }
      }
      Button({ type: ButtonType.Circle, stateEffect: true }) {
        InkIcon({ path: IconPaths.note, color: this.c().onSurface })
      }
      .width(Size.hitTarget)
      .height(Size.hitTarget)
      .backgroundColor(Color.Transparent)
      .accessibilityText($r('app.string.quick_switcher'))
      .onClick(() => this.onQuickSwitch())
      .id('openSwitcher')
      if (this.showSettings) {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.search, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.search'))
        .onClick(() => this.onSelect('search'))
        .id('openSearch')
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          InkIcon({ path: IconPaths.more, color: this.c().onSurface })
        }
        .width(Size.hitTarget)
        .height(Size.hitTarget)
        .backgroundColor(Color.Transparent)
        .accessibilityText($r('app.string.more'))
        .bindMenu(this.placesMenu(), inkMenu())
        .id('placesMenu')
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
    }
    .width('100%')
    .height(Size.toolbarHeight)
    .padding(edges(this.showBack ? Spacing.s1 : Spacing.s4, Spacing.s2, 0, 0))
  }

  @Builder
  placesMenu() {
    Menu() {
      ForEach(PHONE_NOTES_MENU, (item: NavItem) => {
        MenuItem({ content: item.label })
          .onClick(() => this.onSelect(item.id))
      }, (item: NavItem) => item.id)
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
