// SPDX-License-Identifier: GPL-3.0-or-later

import { PageSummary } from 'libinkstead_ohos.so';

/**
 * The ForEach key of a page in the page strip and the page overview. ArkUI builds an item again only when
 * its key changes, and the item keeps the page and the position it was built with: the number it shows,
 * what its menu acts on (Delete, Move, Duplicate) and whether the menu offers Bookmark or Remove bookmark.
 * So everything an item shows or acts on is in the key.
 */
export function pageItemKey(p: PageSummary): string {
  return `${p.id}-${p.index}-${p.template}-${p.kind}-${p.locked}-${p.bookmarked}-${p.modifiedMs}`;
}
