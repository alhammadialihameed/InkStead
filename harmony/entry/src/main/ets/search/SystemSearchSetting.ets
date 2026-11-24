// SPDX-License-Identifier: GPL-3.0-or-later

import { InkLibrary } from 'libinkstead_ohos.so';

/**
 * "Titles in system search" (ORG-08, Q-ORG-10): per library, synced, on. iPad and Android put the
 * titles in the system's index while it is on and remove them when it is off. HarmonyOS has no
 * system search index (#429: Intents Kit sharing needs AppGallery Connect registration and has
 * share limits), so nothing is indexed here, on or off; the switch reads and syncs the same as on
 * the other devices, for the settings screen (Phase 4).
 */
export class SystemSearchSetting {
  static isOn(lib: InkLibrary): boolean {
    return lib.systemSearchOn();
  }

  static setOn(lib: InkLibrary, on: boolean): void {
    lib.setSystemSearchOn(on);
  }

  /** The titles this device hands to a system index: none on HarmonyOS. */
  static indexedTitles(_lib: InkLibrary): string[] {
    return [];
  }
}
