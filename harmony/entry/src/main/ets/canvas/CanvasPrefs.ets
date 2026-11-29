// SPDX-License-Identifier: GPL-3.0-or-later

import BuildProfile from 'BuildProfile';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { ToolSettings } from './ToolSettings';

/**
 * The pen and canvas choices of Settings › Pen and canvas, kept on this device as on Android
 * (CanvasPrefsStore). Every editor applies them to its ToolSettings when it opens; the switches in
 * the tool panels write here too, so a choice made in either place stays.
 */
export class CanvasPrefs {
  private static store: preferences.Preferences | undefined = undefined;

  static load(context: common.Context): void {
    if (CanvasPrefs.store !== undefined) {
      return;
    }
    try {
      CanvasPrefs.store = preferences.getPreferencesSync(context, { name: 'canvas' });
    } catch (e) {
      // Defaults only, for this session.
    }
  }

  static bool(key: string, fallback: boolean): boolean {
    try {
      return CanvasPrefs.store !== undefined ? CanvasPrefs.store.getSync(key, fallback) as boolean : fallback;
    } catch (e) {
      return fallback;
    }
  }

  static num(key: string, fallback: number): number {
    try {
      return CanvasPrefs.store !== undefined ? CanvasPrefs.store.getSync(key, fallback) as number : fallback;
    } catch (e) {
      return fallback;
    }
  }

  static str(key: string, fallback: string): string {
    try {
      return CanvasPrefs.store !== undefined ? CanvasPrefs.store.getSync(key, fallback) as string : fallback;
    } catch (e) {
      return fallback;
    }
  }

  static set(key: string, value: boolean | number | string): void {
    const store = CanvasPrefs.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      // Kept for this session only.
    }
  }

  /** "Restore Pen and handwriting defaults" (flow 8): forgets every choice, so the spec's defaults apply. */
  static clear(): void {
    const store = CanvasPrefs.store;
    if (store === undefined) {
      return;
    }
    try {
      store.clearSync();
      store.flush();
    } catch (e) {
      // Kept for this session only.
    }
  }

  /** Hold to shape: off, short or long; the on/off of before reads as short or off. */
  static holdToShape(): string {
    const stored = CanvasPrefs.str('holdToShape', '');
    if (stored === 'off' || stored === 'short' || stored === 'long') {
      return stored;
    }
    return CanvasPrefs.bool('holdForShape', true) ? 'short' : 'off';
  }

  /** The remembered choices on top of an editor's settings (the spec's defaults otherwise). */
  static applyTo(s: ToolSettings): void {
    s.holdToShape = CanvasPrefs.holdToShape();
    s.snapAngles = CanvasPrefs.bool('snapAngles', s.snapAngles);
    s.diagramMode = CanvasPrefs.bool('diagramMode', s.diagramMode);
    s.connectorRoute = CanvasPrefs.str('connectorRoute', s.connectorRoute);
    s.scribble = CanvasPrefs.bool('scribble', s.scribble);
    s.lassoRect = CanvasPrefs.bool('lassoRect', s.lassoRect);
    s.scaleWidth = CanvasPrefs.bool('scaleWidth', s.scaleWidth);
    s.smartAlign = CanvasPrefs.bool('smartAlign', s.smartAlign);
    s.pushToNextPage = CanvasPrefs.bool('pushToNextPage', s.pushToNextPage);
    s.inches = CanvasPrefs.bool('inches', s.inches);
    s.easternDigits = CanvasPrefs.bool('easternDigits', s.easternDigits);
    s.tapeFreehand = CanvasPrefs.bool('tapeFreehand', s.tapeFreehand);
    // Only a debug launch sets it (#182); a release build keeps the default, also when one was saved before.
    if (BuildProfile.DEBUG) {
      s.coreWetInk = CanvasPrefs.bool('coreWetInk', s.coreWetInk);
    }
    s.laserTrail = CanvasPrefs.bool('laserTrail', s.laserTrail);
    s.magnify = CanvasPrefs.num('magnify', s.magnify);
    s.autoAdvance = CanvasPrefs.bool('autoAdvance', s.autoAdvance);
    s.typingStartsTextBox = CanvasPrefs.bool('typingStartsTextBox', s.typingStartsTextBox);
    s.optimizeImages = CanvasPrefs.bool('optimizeImages', s.optimizeImages);
    s.stripLocation = CanvasPrefs.bool('stripLocation', s.stripLocation);
    s.penFollowsLinks = CanvasPrefs.str('penFollowsLinks', s.penFollowsLinks);
    s.watercolorWetness = Math.max(0, Math.min(1, CanvasPrefs.num('watercolorWetness', s.watercolorWetness)));
    s.watercolorTexture = CanvasPrefs.bool('watercolorTexture', s.watercolorTexture);
    s.circleToSelect = CanvasPrefs.bool('circleToSelect', s.circleToSelect);
  }
}
