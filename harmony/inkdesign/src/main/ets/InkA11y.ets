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
  /** False for a row that isn't a choice (a settings value or action row): nothing is set. */
  radio: boolean = true;

  constructor(checked: boolean, radio: boolean = true) {
    this.checked = checked;
    this.radio = radio;
  }

  applyNormalAttribute(instance: ColumnAttribute): void {
    if (!this.radio) {
      return;
    }
    if (deviceInfo.sdkApiVersion >= ROLE_API) {
      instance.accessibilityRole(AccessibilityRoleType.RADIO);
    }
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilityChecked(this.checked);
    }
  }
}

/**
 * Tells the screen reader that a row is the chosen one (a sidebar place, a document tab, a tab),
 * where the system can (API 13). On API 12 the row's fill and edge still show it.
 */
export class InkSelectedRow implements AttributeModifier<RowAttribute> {
  selected: boolean = false;

  constructor(selected: boolean) {
    this.selected = selected;
  }

  applyNormalAttribute(instance: RowAttribute): void {
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilitySelected(this.selected);
    }
  }
}

/** InkSelectedRow for a Column (a tab bar item). */
export class InkSelectedColumn implements AttributeModifier<ColumnAttribute> {
  selected: boolean | undefined = undefined;

  /** undefined: not selectable now (a notebook tile outside Select mode), nothing is said. */
  constructor(selected: boolean | undefined) {
    this.selected = selected;
  }

  applyNormalAttribute(instance: ColumnAttribute): void {
    if (this.selected !== undefined && deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilitySelected(this.selected);
    }
  }
}

/** InkRadioCard for a Row (a version in the history). */
export class InkRadioRow implements AttributeModifier<RowAttribute> {
  checked: boolean = false;

  constructor(checked: boolean) {
    this.checked = checked;
  }

  applyNormalAttribute(instance: RowAttribute): void {
    if (deviceInfo.sdkApiVersion >= ROLE_API) {
      instance.accessibilityRole(AccessibilityRoleType.RADIO);
    }
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilityChecked(this.checked);
    }
  }
}

/** InkRadioCard for a Stack (a color swatch). */
export class InkRadioStack implements AttributeModifier<StackAttribute> {
  checked: boolean = false;

  constructor(checked: boolean) {
    this.checked = checked;
  }

  applyNormalAttribute(instance: StackAttribute): void {
    if (deviceInfo.sdkApiVersion >= ROLE_API) {
      instance.accessibilityRole(AccessibilityRoleType.RADIO);
    }
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilityChecked(this.checked);
    }
  }
}

/** Tells the screen reader that a Button's row is checked (a tool option that is on), where the system can. */
export class InkCheckedButton implements AttributeModifier<ButtonAttribute> {
  checked: boolean = false;

  constructor(checked: boolean) {
    this.checked = checked;
  }

  applyNormalAttribute(instance: ButtonAttribute): void {
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilityChecked(this.checked);
    }
  }
}

/** InkSelectedRow for a Stack (a card type tile with its corner check). */
export class InkSelectedStack implements AttributeModifier<StackAttribute> {
  selected: boolean = false;

  constructor(selected: boolean) {
    this.selected = selected;
  }

  applyNormalAttribute(instance: StackAttribute): void {
    if (deviceInfo.sdkApiVersion >= SELECTED_API) {
      instance.accessibilitySelected(this.selected);
    }
  }
}
