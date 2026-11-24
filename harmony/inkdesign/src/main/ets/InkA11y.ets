// SPDX-License-Identifier: GPL-3.0-or-later

import { deviceInfo } from '@kit.BasicServicesKit';

/** accessibilitySelected and accessibilityChecked came with API 13; the app runs from API 12. */
const SELECTED_API: number = 13;
/** accessibilityRole came with API 18. */
const ROLE_API: number = 18;

/**
 * Tells the screen reader that a Button is selected (a chip that is on), where the system can.
 * On API 12 the chip's check and edge still show it; the screen reader says the label only.
 */
export class InkSelectedButton implements AttributeModifier<ButtonAttribute> {
  selected: boolean | undefined = undefined;

  constructor(selected: boolean | undefined) {
    this.selected = selected;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    if (this.selected !== undefined && deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilitySelected(this.selected);
    }
  }
}

/**
 * A card read as one radio button (Choice card): the radio role from API 18, checked from API 13.
 * Before that the screen reader reads the card's words, and its Radio shows the choice.
 */
export class InkRadioCard implements AttributeModifier<ColumnAttribute> {
  checked: boolean = false;

  constructor(checked: boolean) {
    this.checked = checked;
  }

  applyNormalAttribute(instance: ColumnAttribute): void {
    if (deviceInfo.sdkApiVersion >= ROLE_API) {
      instance.accessibilityRole(AccessibilityRoleType.RADIO);
    }
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilityChecked(this.checked);
    }
  }
}
