// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { deviceInfo } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import inkstead, { EyeComfort, Tint, ToolbarLayout, ToolbarOffer } from 'libinkstead_ohos.so';
import { sunTimesHere } from './SunTimes';

/** AppStorage keys of the M9 display settings. */
export class DisplayKeys {
  /** The toolbar layout as the core's JSON; screens parse it with DisplaySettings.toolbar(). */
  static readonly TOOLBAR: string = 'inkstead.toolbar';
  static readonly EINK: string = 'inkstead.eink';
  /** The eye comfort overlay color, '#AARRGGBB', transparent when off. */
  static readonly EYE_TINT: string = 'inkstead.eyeTint';
}

/** Synced settings (SYN-10) as DisplaySettings sees them: JSON strings by key. */
export interface DisplayRemote {
  get(key: string): string | undefined;
  set(key: string, value: string): void;
}

/** The synced eye comfort key, shared with the iPad and Android apps. */
export const EYE_COMFORT_KEY: string = 'eyeComfort';

/** Every tool of the HarmonyOS tray. "more" opens the tools panel, so it always stays. */
export const TOOLBAR_OFFER: ToolbarOffer = {
  available: ['ballpoint', 'fountain', 'pencil', 'highlighter', 'calligraphy', 'softpaint', 'brush', 'watercolor', 'tape',
    'eraser',
    'lasso', 'laser', 'connector', 'measure', 'space', 'more'],
  defaults: ['ballpoint', 'fountain', 'pencil', 'highlighter', 'calligraphy', 'eraser', 'lasso', 'more'],
  required: ['more']
};

export const DEFAULT_EYE_COMFORT: EyeComfort = {
  on: false, strength: 0.5, scheduled: false, fromMinute: 21 * 60, toMinute: 7 * 60
};

const DAY: number = 24 * 60;

function hasNativeDisplay(): boolean {
  return inkstead !== undefined && typeof inkstead.toolbarLayoutParse === 'function' &&
    typeof inkstead.eyeComfortTint === 'function';
}

// Stand-ins for the core's rules when the native library is not packaged (exported for the tests).

export function stubClean(layout: ToolbarLayout, offer: ToolbarOffer): ToolbarLayout {
  let tools: string[] = [];
  layout.tools.forEach((t: string) => {
    if (offer.available.indexOf(t) >= 0 && tools.indexOf(t) < 0) {
      tools.push(t);
    }
  });
  if (tools.every((t: string) => offer.required.indexOf(t) >= 0)) {
    tools = offer.defaults.slice();
  }
  offer.required.forEach((t: string) => {
    if (tools.indexOf(t) < 0) {
      tools.push(t);
    }
  });
  const p = layout.position;
  return { tools: tools, position: p === 'top' || p === 'left' || p === 'right' ? p : 'floating' };
}

interface ToolbarJson {
  v?: number;
  tools?: string[];
  position?: string;
}

interface ComfortJson {
  on?: boolean;
  strength?: number;
  scheduled?: boolean;
  from?: number;
  to?: number;
}

export function stubParse(json: string, offer: ToolbarOffer): ToolbarLayout {
  try {
    const o = JSON.parse(json) as ToolbarJson;
    return stubClean({ tools: o.tools ?? offer.defaults, position: o.position ?? 'floating' }, offer);
  } catch (e) {
    return stubClean({ tools: offer.defaults, position: 'floating' }, offer);
  }
}

export function stubComfort(json: string | undefined): EyeComfort {
  const d = DEFAULT_EYE_COMFORT;
  try {
    const o = JSON.parse(json ?? '') as ComfortJson;
    const minute = (v: number | undefined, f: number): number => v !== undefined && v >= 0 && v < DAY ? v : f;
    return {
      on: o.on === true,
      strength: Math.min(1, Math.max(0, o.strength ?? d.strength)),
      scheduled: o.scheduled === true,
      fromMinute: minute(o.from, d.fromMinute),
      toMinute: minute(o.to, d.toMinute)
    };
  } catch (e) {
    return { on: d.on, strength: d.strength, scheduled: d.scheduled, fromMinute: d.fromMinute, toMinute: d.toMinute };
  }
}

export function stubComfortJson(c: EyeComfort): string {
  const o: ComfortJson = {
    on: c.on, strength: Math.round(c.strength * 100) / 100, scheduled: c.scheduled, from: c.fromMinute % DAY,
    to: c.toMinute % DAY
  };
  return JSON.stringify(o);
}

export function stubTint(c: EyeComfort, minute: number): Tint {
  const from = c.fromMinute % DAY;
  const to = c.toMinute % DAY;
  const m = minute % DAY;
  const inWindow = from === to || (from < to ? m >= from && m < to : m >= from || m < to);
  const level = c.on && (!c.scheduled || inWindow) ? c.strength : 0;
  return { red: 1, green: 0.58, blue: 0.16, alpha: level * 0.4 };
}

export function stubMinutesToChange(c: EyeComfort, minute: number): number | null {
  const from = c.fromMinute % DAY;
  const to = c.toMinute % DAY;
  if (!c.on || !c.scheduled || from === to) {
    return null;
  }
  const m = minute % DAY;
  const until = (edge: number): number => (edge + DAY - m - 1) % DAY + 1;
  return Math.min(until(from), until(to));
}

function hex2(v: number): string {
  return Math.round(Math.min(1, Math.max(0, v)) * 255).toString(16).padStart(2, '0');
}

/** A tint as the '#AARRGGBB' color the overlays use (EYE_TINT). */
export function tintHex(t: Tint): string {
  return `#${hex2(t.alpha)}${hex2(t.red)}${hex2(t.green)}${hex2(t.blue)}`;
}

function minuteNow(): number {
  const d = new Date();
  return d.getHours() * 60 + d.getMinutes();
}

/**
 * Settings of the screen (M9). The custom toolbar and e-ink mode stay on this device; eye comfort
 * follows the person through the synced settings, with the local copy as the fallback. The rules
 * (cleaning a layout, the JSON, the schedule, the tint, the e-ink guess) are the core's.
 */
export class DisplaySettings {
  private static store: preferences.Preferences | undefined = undefined;
  private static layout: ToolbarLayout = stubClean({ tools: [], position: 'floating' }, TOOLBAR_OFFER);
  private static einkOn: boolean = false;
  private static einkOfferedValue: boolean = false;
  private static comfort: EyeComfort = stubComfort(undefined);
  /** Eye comfort's schedule follows the sun (flow 8, pick-schedule), this device only. */
  private static sunsetOn: boolean = false;
  private static timer: number = -1;
  /** Set by AppSettings: applies the theme again when e-ink mode changes. */
  static onEinkChanged: () => void = () => {
  };

  static init(context: common.UIAbilityContext): void {
    try {
      const store = preferences.getPreferencesSync(context, { name: 'display' });
      DisplaySettings.store = store;
      DisplaySettings.layout = DisplaySettings.parseToolbar(store.getSync('ui.toolbar', '') as string);
      DisplaySettings.einkOn = store.getSync('ui.eink', false) as boolean;
      DisplaySettings.einkOfferedValue = store.getSync('ui.einkOffered', false) as boolean;
      DisplaySettings.comfort = DisplaySettings.parseComfort(store.getSync('ui.eyeComfort', '') as string);
      DisplaySettings.sunsetOn = store.getSync('ui.eyeComfortSunset', false) as boolean;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'display preferences unavailable: %{public}s', JSON.stringify(e));
    }
    DisplaySettings.publish();
    DisplaySettings.refreshTint();
  }

  // Toolbar

  static parseToolbar(json: string): ToolbarLayout {
    return hasNativeDisplay() ? inkstead.toolbarLayoutParse(json.length > 0 ? json : null, TOOLBAR_OFFER) :
      stubParse(json, TOOLBAR_OFFER);
  }

  static toolbar(): ToolbarLayout {
    return DisplaySettings.layout;
  }

  static setToolbar(layout: ToolbarLayout): void {
    const clean = hasNativeDisplay() ? inkstead.toolbarLayoutClean(layout, TOOLBAR_OFFER) : stubClean(layout, TOOLBAR_OFFER);
    DisplaySettings.layout = clean;
    DisplaySettings.write('ui.toolbar', DisplaySettings.toolbarJson(clean));
    DisplaySettings.publish();
  }

  static setPosition(position: string): void {
    DisplaySettings.setToolbar({ tools: DisplaySettings.layout.tools, position: position });
  }

  static moveTool(from: number, to: number): void {
    const l = DisplaySettings.layout;
    if (from < 0 || from >= l.tools.length) {
      return;
    }
    const moved = hasNativeDisplay() ? inkstead.toolbarLayoutMove(l, from, Math.max(0, to)) : DisplaySettings.stubMove(l, from, to);
    DisplaySettings.setToolbar(moved);
  }

  private static stubMove(l: ToolbarLayout, from: number, to: number): ToolbarLayout {
    const tools = l.tools.slice();
    const t = tools.splice(from, 1)[0];
    tools.splice(Math.min(Math.max(0, to), tools.length), 0, t);
    return { tools: tools, position: l.position };
  }

  /** New tools go before "more", which stays last. */
  static addTool(tool: string): void {
    const tools = DisplaySettings.layout.tools.slice();
    const at = tools.indexOf('more');
    tools.splice(at >= 0 ? at : tools.length, 0, tool);
    DisplaySettings.setToolbar({ tools: tools, position: DisplaySettings.layout.position });
  }

  static removeTool(tool: string): void {
    DisplaySettings.setToolbar({
      tools: DisplaySettings.layout.tools.filter((t: string) => t !== tool),
      position: DisplaySettings.layout.position
    });
  }

  static resetToolbar(): void {
    DisplaySettings.layout = hasNativeDisplay() ? inkstead.toolbarLayoutDefault(TOOLBAR_OFFER) :
      stubClean({ tools: [], position: 'floating' }, TOOLBAR_OFFER);
    DisplaySettings.write('ui.toolbar', '');
    DisplaySettings.publish();
  }

  private static toolbarJson(l: ToolbarLayout): string {
    return hasNativeDisplay() ? inkstead.toolbarLayoutJson(l) : JSON.stringify({ v: 1, tools: l.tools, position: l.position } as ToolbarJson);
  }

  // E-ink

  static eink(): boolean {
    return DisplaySettings.einkOn;
  }

  static setEink(on: boolean): void {
    DisplaySettings.einkOn = on;
    DisplaySettings.write('ui.eink', on);
    DisplaySettings.setOffered();
    DisplaySettings.publish();
    DisplaySettings.onEinkChanged();
  }

  /** The smallest tap target: larger in e-ink mode. */
  static hitTarget(normal: number, eink: number): number {
    return DisplaySettings.einkOn ? eink : normal;
  }

  /** Offer e-ink mode once, on a device the core recognises (such as a MatePad Paper). */
  static shouldOfferEink(): boolean {
    if (DisplaySettings.einkOn || DisplaySettings.einkOfferedValue || !hasNativeDisplay() ||
      typeof inkstead.looksLikeEink !== 'function') {
      return false;
    }
    try {
      return inkstead.looksLikeEink(deviceInfo.manufacture, deviceInfo.brand, deviceInfo.productModel,
        deviceInfo.marketName);
    } catch (e) {
      return false;
    }
  }

  static setOffered(): void {
    DisplaySettings.einkOfferedValue = true;
    DisplaySettings.write('ui.einkOffered', true);
  }

  // Eye comfort

  static eyeComfort(): EyeComfort {
    return DisplaySettings.comfort;
  }

  /** Whether a scheduled eye comfort runs from sunset to sunrise instead of its own times. */
  static eyeComfortSunset(): boolean {
    return DisplaySettings.sunsetOn;
  }

  static setEyeComfortSunset(on: boolean): void {
    DisplaySettings.sunsetOn = on;
    DisplaySettings.write('ui.eyeComfortSunset', on);
    DisplaySettings.refreshTint();
  }

  /** The schedule in force now: today's sunset and sunrise when it follows the sun. */
  static comfortNow(): EyeComfort {
    const c = DisplaySettings.comfort;
    if (!DisplaySettings.sunsetOn || !c.scheduled) {
      return c;
    }
    const sun = sunTimesHere();
    return { on: c.on, strength: c.strength, scheduled: true, fromMinute: sun.sunset, toMinute: sun.sunrise };
  }

  static setEyeComfort(c: EyeComfort, remote: DisplayRemote | undefined): void {
    DisplaySettings.applyComfort(c);
    if (remote !== undefined) {
      try {
        remote.set(EYE_COMFORT_KEY, DisplaySettings.comfortJson(c));
      } catch (e) {
        hilog.warn(0x0000, 'Inkstead', 'eye comfort not synced: %{public}s', JSON.stringify(e));
      }
    }
  }

  /** Takes in the synced value; a device that set eye comfort before sync seeds the others. */
  static applyRemote(remote: DisplayRemote): void {
    let synced: string | undefined = undefined;
    try {
      synced = remote.get(EYE_COMFORT_KEY);
    } catch (e) {
      return;
    }
    if (synced === undefined || synced === null || synced.length === 0) {
      if (DisplaySettings.comfort.on) {
        remote.set(EYE_COMFORT_KEY, DisplaySettings.comfortJson(DisplaySettings.comfort));
      }
      return;
    }
    const c = DisplaySettings.parseComfort(synced);
    if (DisplaySettings.comfortJson(c) !== DisplaySettings.comfortJson(DisplaySettings.comfort)) {
      DisplaySettings.applyComfort(c);
    }
  }

  static parseComfort(json: string): EyeComfort {
    return hasNativeDisplay() ? inkstead.eyeComfortParse(json.length > 0 ? json : null) : stubComfort(json);
  }

  static comfortJson(c: EyeComfort): string {
    return hasNativeDisplay() ? inkstead.eyeComfortJson(c) : stubComfortJson(c);
  }

  private static applyComfort(c: EyeComfort): void {
    DisplaySettings.comfort = c;
    DisplaySettings.write('ui.eyeComfort', DisplaySettings.comfortJson(c));
    DisplaySettings.refreshTint();
  }

  /** Publishes the overlay color for now and sets one timer for the next edge of the schedule. */
  static refreshTint(): void {
    const c = DisplaySettings.comfortNow();
    const minute = minuteNow();
    const t: Tint = hasNativeDisplay() ? inkstead.eyeComfortTint(c, minute) : stubTint(c, minute);
    AppStorage.setOrCreate<string>(DisplayKeys.EYE_TINT, tintHex(t));
    if (DisplaySettings.timer >= 0) {
      clearTimeout(DisplaySettings.timer);
      DisplaySettings.timer = -1;
    }
    const wait = hasNativeDisplay() ? inkstead.eyeComfortMinutesToChange(c, minute) : stubMinutesToChange(c, minute);
    if (wait !== null && wait !== undefined) {
      const ms = Math.max(1000, wait * 60000 - new Date().getSeconds() * 1000);
      DisplaySettings.timer = setTimeout(() => DisplaySettings.refreshTint(), ms);
    }
  }

  private static publish(): void {
    AppStorage.setOrCreate<string>(DisplayKeys.TOOLBAR, DisplaySettings.toolbarJson(DisplaySettings.layout));
    AppStorage.setOrCreate<boolean>(DisplayKeys.EINK, DisplaySettings.einkOn);
  }

  private static write(key: string, value: preferences.ValueType): void {
    const store = DisplaySettings.store;
    if (store === undefined) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'display preferences write failed: %{public}s', JSON.stringify(e));
    }
  }
}
