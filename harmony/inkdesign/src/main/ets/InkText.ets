// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { i18n } from '@kit.LocalizationKit';

/**
 * The text of a string or a string resource, for the screen reader's label and description, which
 * ArkUI takes as a string or a Resource but not as either.
 */
export function inkString(context: common.Context | undefined, text: ResourceStr): string {
  if (typeof text === 'string') {
    return text;
  }
  if (context === undefined) {
    return '';
  }
  try {
    const res = text as Resource;
    // A string with arguments ("Close %s") keeps them.
    const args: Array<string | number> = [];
    const params: Array<Object> = res.params ?? [];
    for (const a of params) {
      if (typeof a === 'string') {
        args.push(a as string);
      } else if (typeof a === 'number') {
        args.push(a as number);
      }
    }
    return context.resourceManager.getStringSync(res.id, ...args);
  } catch (e) {
    return '';
  }
}

/** The app's language (Settings may set one apart from the system's), for dates, numbers and direction. */
export function inkLocale(): string {
  try {
    return i18n.System.getAppPreferredLanguage();
  } catch (e) {
    return 'en';
  }
}

/**
 * A number in the app's language ("0,7" in Dutch). Where Intl rejects the language (it can on a
 * device with an unusual setting, and does in the local tests), the number in plain digits.
 */
export function inkNumber(n: number, options?: Intl.NumberFormatOptions): string {
  try {
    return new Intl.NumberFormat(inkLocale(), options).format(n);
  } catch (e) {
    try {
      return new Intl.NumberFormat('en', options).format(n);
    } catch (e2) {
      return `${n}`;
    }
  }
}

/** Whether the app's language runs right to left. */
export function inkIsRtl(): boolean {
  return i18n.isRTL(inkLocale());
}

/** The text menu of a field when its screen gives none: the system's own items. */
export const INK_PLAIN_MENU: EditMenuOptions = {
  onCreateMenu: (items: Array<TextMenuItem>): Array<TextMenuItem> => items,
  onMenuItemClick: (): boolean => false
};
