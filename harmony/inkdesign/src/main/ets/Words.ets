// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';

/** The words of a string or a string resource, for controls that take only one of the two. */
export function wordsOf(context: common.Context, value: ResourceStr): string {
  if (typeof value === 'string') {
    return value;
  }
  try {
    return context.resourceManager.getStringSync(value as Resource);
  } catch (e) {
    return '';
  }
}
