// SPDX-License-Identifier: GPL-3.0-or-later

/**
 * The recordings running now, notebook recordings and voice notes alike, for work that waits
 * while the person records (the background handwriting queue of search). A recorder adds itself
 * when a recording starts and removes itself when it ends.
 */
export class LiveRecordings {
  private static owners: Set<object> = new Set<object>();

  static started(owner: object): void {
    LiveRecordings.owners.add(owner);
  }

  static ended(owner: object): void {
    LiveRecordings.owners.delete(owner);
  }

  static any(): boolean {
    return LiveRecordings.owners.size > 0;
  }
}
