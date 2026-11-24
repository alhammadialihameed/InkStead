// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';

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
    return context.resourceManager.getStringSync((text as Resource).id);
  } catch (e) {
    return '';
  }
}
