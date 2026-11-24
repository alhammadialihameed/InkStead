// SPDX-License-Identifier: GPL-3.0-or-later

import { accessibility } from '@kit.AccessibilityKit';
import { common } from '@kit.AbilityKit';

/**
 * Says something to the screen reader when an element appears on its own (a Banner, a Toast, a
 * Context bar, a Reminder card), as their element pages ask. Quiet when the screen reader is off.
 * Sync status changes are the app's (its Announcer keeps them from repeating).
 */
export class InkAnnounce {
  static say(context: common.Context | undefined, text: string): void {
    if (text.length === 0 || context === undefined || !InkAnnounce.readerOn()) {
      return;
    }
    try {
      const event = new accessibility.EventInfo('announceForAccessibility', context.applicationInfo.name, 'common');
      event.textAnnouncedForAccessibility = text;
      accessibility.sendAccessibilityEvent(event).catch(() => {
      });
    } catch (e) {
      // Nothing to do: the element is still on screen and in the reading order.
    }
  }

  static readerOn(): boolean {
    try {
      // The screen reader turns touch guide on.
      return accessibility.isOpenTouchGuideSync();
    } catch (e) {
      return false;
    }
  }
}
