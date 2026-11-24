// SPDX-License-Identifier: GPL-3.0-or-later

import { deviceInfo } from '@kit.BasicServicesKit';

/** accessibilitySelected came with API 13; the app runs from API 12. */
const SELECTED_API: number = 13;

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
