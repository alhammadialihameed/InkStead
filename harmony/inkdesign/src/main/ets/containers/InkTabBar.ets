// SPDX-License-Identifier: GPL-3.0-or-later

import { TabBarTokens } from '../ElementTokens';
import { FontWeights, Spacing, ThemeColors, TypeSize } from '../Tokens';
import { InkTheme } from '../InkTheme';
import { InkIcon } from '../InkIcon';
import { inkString } from '../InkText';
import { InkSelectedColumn } from '../InkA11y';

/** The colors of the Tab bar (design/elements/tab-bar.json). Pure, for the tests. */
export class InkTabBarLook {
  bar: string = '';
  divider: string = '';
  label: string = '';
  selected: string = '';
  disabled: string = '';

  static of(c: ThemeColors): InkTabBarLook {
    const look = new InkTabBarLook();
    look.bar = TabBarTokens.bar(c);
    look.divider = TabBarTokens.divider(c);
    look.label = TabBarTokens.label(c);
    look.selected = TabBarTokens.selected(c);
    look.disabled = TabBarTokens.labelDisabled(c);
    return look;
  }

  /** The bar grows with large text so two-line labels aren't cut: 56 vp at 100 %, up to 2x. */
  static height(fontScale: number): number {
    return Math.round(56 * Math.min(2, Math.max(1, fontScale)));
  }
}

/**
 * Tab bar (group 2, element 2), one tab: the icon over its label, the chosen one in accent with
 * its icon filled. HarmonyOS ladder step: native, ArkUI Tabs at the bottom (barPosition End) with
 * this as each TabContent's tabBar, the bar in InkTabBarLook.bar with its divider. Phones only: a
 * tablet and a foldable's inner screen get the Sidebar instead. The screen reader says
 * "Notes, tab, selected".
 */
@Component
export struct InkTabBarItem {
  @Prop icon: string = '';
  @Prop label: ResourceStr = '';
  @Prop selected: boolean = false;
  @Prop available: boolean = true;
  @Prop theme: string = '';
  /** The tab's id, for tests (a custom component's own id is not the tab's). */
  @Prop controlId: string = '';
  @StorageProp('inkstead.colorMode') appColorMode: number = InkTheme.LIGHT;

  build() {
    Column({ space: Spacing.s1 / 2 }) {
      InkIcon({ path: this.icon, color: this.color(), fillColor: this.selected ? this.color() : '' })
      Text(this.label)
        .fontSize(TypeSize.caption)
        .fontWeight(this.selected ? FontWeights.headline : FontWeights.caption)
        .fontColor(this.color())
        .maxLines(2)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .accessibilityGroup(true)
    .accessibilityText(inkString(this.getUIContext().getHostContext(), this.label))
    .attributeModifier(new InkSelectedColumn(this.selected))
    .id(this.controlId)
  }

  private color(): string {
    const look = InkTabBarLook.of(InkTheme.colors(InkTheme.modeFor(this.theme, this.appColorMode)));
    return !this.available ? look.disabled : this.selected ? look.selected : look.label;
  }
}
