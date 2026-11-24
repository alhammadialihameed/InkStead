// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * A list the editor copies into its own state from the controller. The controller replaces a list when it changes
 * and never edits one in place, so a list it hands over again is the same list: copying it again would only
 * rebuild what shows it (#439 on Android: the Pages panel was built again for every stroke).
 */
export class ListMirror<T> {
  private last: T[] | undefined = undefined;

  /** Whether `next` is a list this mirror hasn't copied yet. */
  changed(next: T[]): boolean {
    if (next === this.last) {
      return false;
    }
    this.last = next;
    return true;
  }
}
