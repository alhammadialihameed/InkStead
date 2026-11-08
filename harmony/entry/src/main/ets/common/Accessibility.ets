// SPDX-License-Identifier: GPL-3.0-or-later

import { accessibility } from '@kit.AccessibilityKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  announcesRemote, announcesSaved, announcesTool, colorNameKey, PageObjectText, spokenText, syncNews
} from './A11yRules';
import { toolLabel } from '../editor/PenState';
import { AppSettings } from './AppSettings';

// What the screen reader hears beyond the labels on the controls (UI-20): the ink page's
// description and the announcements for saved, locked and sync. The rules are in
// design/accessibility.md.

const BUNDLE = 'org.inkstead.app';

/** "Page 2 of 5", or "Page 1" in a notebook of one page. */
export function pageLabel(context: common.Context, number: number, count: number): string {
  const rm = context.resourceManager;
  return count > 1 ? rm.getStringSync($r('app.string.a11y_page_of').id, number, count) :
    rm.getStringSync($r('app.string.a11y_page').id, number);
}

/** "Text box: …", "Image: …" or "Image, no description" (UI-20 item 8). */
export function pageObjectLabel(context: common.Context, item: PageObjectText): string {
  const rm = context.resourceManager;
  if (!item.isImage) {
    return rm.getStringSync($r('app.string.a11y_text_box').id, item.text);
  }
  return item.text.length === 0 ? rm.getStringSync($r('app.string.a11y_image_no_alt').id) :
    rm.getStringSync($r('app.string.a11y_image').id, item.text);
}

/** "12 strokes" and, when the core recognized the handwriting, what it says. */
export function pageState(context: common.Context, strokes: number, recognized: string | undefined): string {
  const rm = context.resourceManager;
  if (strokes === 0) {
    return rm.getStringSync($r('app.string.a11y_page_empty').id);
  }
  const count = rm.getPluralStringValueSync($r('app.plural.a11y_strokes').id, strokes);
  const text = recognized === undefined ? '' : spokenText(recognized);
  return text.length === 0 ? count : rm.getStringSync($r('app.string.a11y_page_handwriting').id, count, text);
}

/** A pen color's name in the interface language ("Dark blue"), not its hex code. */
export function colorLabel(context: common.Context, hex: string): string {
  return context.resourceManager.getStringByNameSync(colorNameKey(hex));
}

/** Says things to the screen reader. Quiet when it is off. */
export class Announcer {
  private static lastSavedMs: number | undefined = undefined;
  private static lastSync: string | undefined = undefined;
  private static lastRemoteMs: number | undefined = undefined;

  static say(text: string): void {
    if (text.length === 0 || !Announcer.readerOn()) {
      return;
    }
    const event = new accessibility.EventInfo('announceForAccessibility', BUNDLE, 'common');
    event.textAnnouncedForAccessibility = text;
    accessibility.sendAccessibilityEvent(event).catch((e: Error) => {
      hilog.warn(0x0000, 'Inkstead', 'announce failed: %{public}s', e.message);
    });
  }

  /** An autosave finished. */
  static saved(context: common.Context, nowMs: number = Date.now()): void {
    if (!announcesSaved(Announcer.lastSavedMs, nowMs) || !Announcer.readerOn()) {
      return;
    }
    Announcer.lastSavedMs = nowMs;
    Announcer.say(context.resourceManager.getStringSync($r('app.string.a11y_saved').id));
  }

  /** The library's sync status changed. */
  static sync(context: common.Context, kind: string, message: string): void {
    const news = syncNews(Announcer.lastSync, kind);
    if (news.length === 0) {
      return;
    }
    Announcer.lastSync = kind;
    const rm = context.resourceManager;
    if (news === 'upToDate') {
      Announcer.say(rm.getStringSync($r('app.string.a11y_sync_up_to_date').id));
    } else if (news === 'offline') {
      Announcer.say(rm.getStringSync($r('app.string.a11y_sync_offline').id));
    } else {
      Announcer.say(message.length > 0 ? rm.getStringSync($r('app.string.a11y_sync_attention_detail').id, message) :
        rm.getStringSync($r('app.string.a11y_sync_attention').id));
    }
  }

  /**
   * The editor's tool changed (UI-20 item 11), unless Settings › Accessibility turned it off.
   * `previous` is undefined while the editor opens.
   */
  static tool(context: common.Context, previous: string | undefined, next: string): void {
    if (!AppSettings.announceToolChanges() || !announcesTool(previous, next) || !Announcer.readerOn()) {
      return;
    }
    Announcer.say(context.resourceManager.getStringSync(toolLabel(next).id));
  }

  /**
   * Another device added to the page on screen: "New content from Galaxy Tab", at most every 30
   * seconds. `deviceName` gives the name once known ('' when it is not).
   */
  static remoteContent(context: common.Context, deviceName: () => Promise<string>, nowMs: number = Date.now()): void {
    if (!AppSettings.announceRemoteChanges() || !Announcer.readerOn() || !announcesRemote(Announcer.lastRemoteMs, nowMs)) {
      return;
    }
    Announcer.lastRemoteMs = nowMs;
    const rm = context.resourceManager;
    deviceName().catch((e: Error): string => '').then((name: string) => {
      Announcer.say(name.length > 0 ? rm.getStringSync($r('app.string.a11y_new_content_from').id, name) :
        rm.getStringSync($r('app.string.a11y_new_content_other').id));
    });
  }

  /** True while the screen reader is on. */
  static readerOn(): boolean {
    try {
      // The screen reader turns touch guide on; isScreenReaderOpenSync needs API 23.
      return accessibility.isOpenTouchGuideSync();
    } catch (e) {
      return false;
    }
  }
}
