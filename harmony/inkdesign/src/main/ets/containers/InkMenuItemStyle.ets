// SPDX-License-Identifier: GPL-3.0-or-later

import { ListMenuTokens } from '../ElementTokens';
import { ThemeColors } from '../Tokens';
import { InkTheme } from '../InkTheme';

/** The colors of a List menu row (design/elements/list-menu.json). Pure, for the tests. */
export class InkMenuItemLook {
  label: string = '';
  count: string = '';
  tick: string = '';

  /** `danger`: Delete and the like; `enabled` false: shown and read out as unavailable. */
  static of(c: ThemeColors, danger: boolean, enabled: boolean): InkMenuItemLook {
    const look = new InkMenuItemLook();
    look.label = !enabled ? ListMenuTokens.disabled(c) : danger ? ListMenuTokens.danger(c) : ListMenuTokens.label(c);
    look.count = enabled ? ListMenuTokens.count(c) : ListMenuTokens.disabled(c);
    look.tick = ListMenuTokens.tick(c);
    return look;
  }
}

/**
 * List menu (group 2, element 7), one row: the ArkUI MenuItem in the element's colors, through
 * .attributeModifier(new InkMenuItemStyle(...)). The menu itself opens with InkOverlay.menu() or
 * InkOverlay.contextMenu(); the system keeps the press effect, the submenus and the menu role.
 */
export class InkMenuItemStyle implements AttributeModifier<MenuItemAttribute> {
  danger: boolean = false;
  enabled: boolean = true;

  constructor(danger: boolean = false, enabled: boolean = true) {
    this.danger = danger;
    this.enabled = enabled;
  }

  applyNormalAttribute(instance: MenuItemAttribute): void {
    const look = InkMenuItemLook.of(InkTheme.colors(AppStorage.get<number>(InkTheme.COLOR_MODE_KEY) ?? InkTheme.LIGHT),
      this.danger, this.enabled);
    instance.contentFontColor(look.label);
    instance.labelFontColor(look.count);
    instance.enabled(this.enabled);
  }
}
