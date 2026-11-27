// SPDX-License-Identifier: GPL-3.0-or-later

/*
 * Flow 2 `e2-hold-*` (Ali's decision 9, 26 Nov 2026): holding an object opens its own menu at the spot, per kind, in
 * the image's pattern; Delete is last, in red. Cut, Duplicate and Lock stay in the lasso bar (Cut, Duplicate) and its
 * More (Lock). The menu's entries as ids, for the canvas and the tests; '-' is a divider.
 */

/** Which menu an object gets: 'textbox', 'table', 'link', 'checkbox', 'sticker', 'image', or '' for none. */
export function holdKindOf(kind: string): string {
  switch (kind) {
    case 'text':
      return 'textbox';
    case 'table':
    case 'checkbox':
    case 'sticker':
    case 'image':
      return kind;
    case 'link':
    case 'linkcard':
      return 'link';
    default:
      return '';
  }
}

/** The menu's entries in order; a checkbox says Check or Uncheck by its state. */
export function holdEntries(holdKind: string, checked: boolean): string[] {
  switch (holdKind) {
    case 'textbox':
      return ['editText', 'copy', 'duplicate', '-', 'delete'];
    case 'table':
      return ['addRow', 'addColumn', '-', 'copy', '-', 'delete'];
    case 'link':
      return ['open', 'editLink', 'copyLink', '-', 'removeLink'];
    case 'checkbox':
      return [checked ? 'uncheck' : 'check', '-', 'delete'];
    case 'sticker':
      return ['copy', 'duplicate', '-', 'bringFront', '-', 'delete'];
    case 'image':
      return ['cut', 'copy', 'duplicate', 'addLink', 'bringFront', '-', 'delete'];
    default:
      return [];
  }
}

/** Entries in red: the ones that take something away. */
export function holdEntryIsDanger(id: string): boolean {
  return id === 'delete' || id === 'removeLink';
}
