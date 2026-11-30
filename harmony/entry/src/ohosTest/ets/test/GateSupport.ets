// SPDX-License-Identifier: GPL-3.0-or-later

// What the device tests share: the app started fresh, its strings looked up by name (so the tests
// run in any language), a new notebook with pages, and gestures on the page. Run with
// tools/gate/run-harmony.sh on a HarmonyOS device (docs/perf/harmony-device-day.md).

import { abilityDelegatorRegistry, Component, Driver, MatchPattern, MouseButton, ON, PointerMatrix } from '@kit.TestKit';
import { application, common, Want } from '@kit.AbilityKit';
import { Rect } from '@ohos.UiTest';

export const BUNDLE = 'org.inkstead.app';
const ENTRY_MODULE = 'entry';
/** How long a screen may take to appear (ms). */
export const SHOWS_WITHIN = 8000;

function delegator(): abilityDelegatorRegistry.AbilityDelegator {
  return abilityDelegatorRegistry.getAbilityDelegator();
}

/** The app's own string named `name`, in the device's language. */
export async function appString(name: string): Promise<string> {
  const ctx: common.Context = await application.createModuleContext(delegator().getAppContext(), ENTRY_MODULE);
  return ctx.resourceManager.getStringByNameSync(name);
}

/** The languages each flow walk runs in (checklist 47 and 49): English, and Arabic from right to left. */
export const FLOW_LANGUAGES: string[] = ['en', 'ar'];

/**
 * Starts the app's main window and waits for the library. With `language` ('en', 'ar', or 'system' for the device's
 * own) the app shows that language, as Settings › Language would set it (EntryAbility `ui.language`).
 */
export async function startApp(driver: Driver, language: string = ''): Promise<void> {
  const want: Want = { bundleName: BUNDLE, abilityName: 'EntryAbility' };
  if (language.length > 0) {
    want.parameters = { 'ui.language': language };
  }
  await delegator().startAbility(want);
  // A new language builds the app's tree again before the library shows.
  await driver.delayMs(language.length > 0 ? 600 : 0);
  await driver.waitForComponent(ON.id('newButton'), SHOWS_WITHIN);
}

/** Starts the app's main window with these launch parameters (debug builds read the tests' own). */
export async function startWith(parameters: Record<string, Object>): Promise<void> {
  await delegator().startAbility({ bundleName: BUNDLE, abilityName: 'EntryAbility', parameters: parameters });
}

/** Starts the extra window `id`, or brings it back, with the note at `path` when it isn't ''. */
export async function startWindow(id: string, path: string, parameters: Record<string, Object> = {}): Promise<void> {
  parameters['inkstead.window'] = id;
  parameters['inkstead.path'] = path;
  await delegator().startAbility({ bundleName: BUNDLE, abilityName: 'WindowAbility', parameters: parameters });
}

/**
 * Locks the app as the app lock would, without its setting or a PIN, or takes that lock off (debug builds only). `fail`
 * names the covers that can't open meanwhile ('layer', 'window' and 'privacy', with commas; LockFaults). With
 * `capture`, a quick note may show over the lock.
 */
export async function lockApp(driver: Driver, on: boolean, fail: string = '', capture: boolean = false): Promise<void> {
  await startWith({ 'applock.test': on ? (capture ? 'capture' : 'on') : 'off', 'applock.fail': fail });
  if (on) {
    await find(driver, fail.indexOf('window') < 0 ? 'appLockWindow' : 'appLockLayer');
  } else {
    await gone(driver, 'appLockWindow');
    await gone(driver, 'appLockLayer');
    await gone(driver, 'appLockScreen');
  }
  // The window's own animation.
  await driver.delayMs(500);
}

/** The app's own string named `name` in `language`, the app's choice (which may not be the device's). */
export async function appStringIn(name: string, language: string): Promise<string> {
  const ctx: common.Context = await application.createModuleContext(delegator().getAppContext(), ENTRY_MODULE);
  const config = ctx.resourceManager.getOverrideConfiguration();
  config.locale = language;
  return ctx.resourceManager.getOverrideResourceManager(config).getStringByNameSync(name);
}

/** A name no earlier run left behind. */
export function uniqueName(stem: string): string {
  return `${stem} ${Date.now() % 1000000}`;
}

/** Waits until no component with `id` is on screen; fails the test with a clear message when it stays. */
export async function gone(driver: Driver, id: string, within: number = SHOWS_WITHIN): Promise<void> {
  for (let waited = 0; waited <= within; waited += 200) {
    if (!await shows(driver, id)) {
      return;
    }
    await driver.delayMs(200);
  }
  throw new Error(`${id} was still on screen after ${within} ms`);
}

/** Whether `text` shows anywhere on screen within `within` ms (a toast, a title). */
export async function showsText(driver: Driver, text: string, within: number = SHOWS_WITHIN): Promise<boolean> {
  const c = await driver.waitForComponent(ON.text(text, MatchPattern.CONTAINS), within);
  return c !== null && c !== undefined;
}

/** The component with `id`, waiting for it; fails the test with a clear message when it never shows. */
export async function find(driver: Driver, id: string, within: number = SHOWS_WITHIN): Promise<Component> {
  const c = await driver.waitForComponent(ON.id(id), within);
  if (c === null || c === undefined) {
    throw new Error(`${id} did not show within ${within} ms`);
  }
  return c;
}

/** Whether a component with `id` is on screen now. */
export async function shows(driver: Driver, id: string): Promise<boolean> {
  const c = await driver.findComponent(ON.id(id));
  return c !== null && c !== undefined;
}

/** A new notebook from the library's New menu, opened; returns the page. */
export async function newNotebook(driver: Driver): Promise<Component> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-notebook')).click();
  return await find(driver, 'pageCanvas');
}

/** Adds `count` pages after the open one, through the page strip's + and the paper sheet. */
export async function addPages(driver: Driver, count: number): Promise<void> {
  for (let i = 0; i < count; i++) {
    if (!await shows(driver, 'stripAddPage')) {
      await (await find(driver, 'togglePages')).click();
    }
    await (await find(driver, 'stripAddPage')).click();
    await (await find(driver, 'confirmPaper')).click();
    await driver.delayMs(400);
  }
}

/** The title's "Page N of M". */
export async function pageCounter(driver: Driver): Promise<string> {
  return await (await find(driver, 'pageCounter')).getText();
}

/** Writes a stroke with the mouse (a mouse draws like the pen: canvas/PageTouch.ets) across the middle of `page`. */
export async function writeStroke(driver: Driver, page: Component, row: number = 0): Promise<void> {
  const r: Rect = await page.getBounds();
  const y = r.top + Math.round((r.bottom - r.top) * (0.3 + 0.1 * row));
  await driver.mouseDrag({ x: r.left + 120, y: y }, { x: r.right - 120, y: y + 40 }, 600);
}

/** A two-finger pinch on `page`: apart when `out`, together otherwise. */
export async function pinch(driver: Driver, page: Component, out: boolean): Promise<void> {
  const r: Rect = await page.getBounds();
  const cx = Math.round((r.left + r.right) / 2);
  const cy = Math.round((r.top + r.bottom) / 2);
  const steps = 12;
  const pm: PointerMatrix = PointerMatrix.create(2, steps);
  for (let s = 0; s < steps; s++) {
    const near = out ? 60 + s * 25 : 60 + (steps - 1 - s) * 25;
    pm.setPoint(0, s, { x: cx - near, y: cy });
    pm.setPoint(1, s, { x: cx + near, y: cy });
  }
  await driver.injectMultiPointerAction(pm, 1200);
}

/** The debug build's counts (EditorBuilds), as name → count. */
export async function editorBuilds(driver: Driver): Promise<Map<string, number>> {
  const out = new Map<string, number>();
  const c = await driver.findComponent(ON.id('editorBuilds'));
  if (c === null || c === undefined) {
    return out;
  }
  const text = await c.getText();
  for (const part of text.split(';')) {
    const kv = part.split('=');
    if (kv.length === 2) {
      out.set(kv[0], Number(kv[1]));
    }
  }
  return out;
}

/** Back to the library from the editor. */
export async function closeEditor(driver: Driver): Promise<void> {
  if (await shows(driver, 'editorBack')) {
    await (await find(driver, 'editorBack')).click();
  }
  await driver.waitForComponent(ON.id('newButton'), SHOWS_WITHIN);
}

/** A mouse click at the middle of `c` (where a finger tap would be read as touching the page). */
export async function mouseClick(driver: Driver, c: Component): Promise<void> {
  const r: Rect = await c.getBounds();
  await driver.mouseClick({ x: Math.round((r.left + r.right) / 2), y: Math.round((r.top + r.bottom) / 2) },
    MouseButton.MOUSE_BUTTON_LEFT);
}

/**
 * Back to the library from wherever the app is: whatever is open closes, then Back goes up a folder at a time. On a
 * phone that ends on the Notes home.
 */
export async function toLibraryRoot(driver: Driver): Promise<void> {
  for (let i = 0; i < 8; i++) {
    if (await shows(driver, 'notesHome')) {
      return;
    }
    if (!await shows(driver, 'newButton')) {
      await driver.pressBack();
    } else if (await shows(driver, 'placeBack')) {
      await (await find(driver, 'placeBack')).click();
    } else {
      return;
    }
    await driver.delayMs(300);
  }
}

/**
 * One of the app's places by its id (common/Destinations.ets: 'allNotes', 'study', 'tasks' …): the side bar's row
 * beside the side bar, a tab of the phone's tab bar otherwise.
 */
export async function openPlace(driver: Driver, place: string): Promise<void> {
  if (await shows(driver, `nav-${place}`)) {
    await (await find(driver, `nav-${place}`)).click();
  } else if (await shows(driver, `tab-${place}`)) {
    await (await find(driver, `tab-${place}`)).click();
  } else {
    throw new Error(`neither nav-${place} nor tab-${place} is on screen`);
  }
  await driver.delayMs(400);
}

/** All notes: the side bar's row, or on a phone the Notes tab's home and its All notes row. */
export async function openAllNotes(driver: Driver): Promise<void> {
  // From another place first (Study has no library to go back in), then out of whatever is open in the library.
  await leavePlace(driver);
  await toLibraryRoot(driver);
  await leavePlace(driver);
  if (await shows(driver, 'notesHome')) {
    await (await find(driver, 'home-allNotes')).click();
  }
  await find(driver, 'newButton');
  await driver.delayMs(300);
}

async function leavePlace(driver: Driver): Promise<void> {
  for (const id of ['nav-allNotes', 'tab-notes']) {
    if (await shows(driver, id)) {
      await (await find(driver, id)).click();
      await driver.delayMs(300);
      return;
    }
  }
}

/** A new folder in the open folder through New › Folder; Create opens it (flow 1). */
export async function newFolder(driver: Driver, name: string): Promise<void> {
  await (await find(driver, 'newButton')).click();
  await (await find(driver, 'new-folder')).click();
  const input = await find(driver, 'namePromptInput');
  await input.clearText();
  await input.inputText(name);
  await (await find(driver, 'namePromptDone')).click();
  await driver.delayMs(500);
}

/** Moves the root item `path` to the Trash through its item menu, when it is there. */
export async function trashItem(driver: Driver, path: string): Promise<void> {
  await openAllNotes(driver);
  if (!await shows(driver, `more-${path}`)) {
    return;
  }
  await (await find(driver, `more-${path}`)).click();
  await driver.delayMs(300);
  await (await find(driver, 'trashItem')).click();
  await driver.delayMs(400);
}

/** The first number in a text ("Page 2 of 3", "٢ / ٣"), Eastern Arabic digits read too; 0 without one. */
export function firstNumber(text: string): number {
  let western = '';
  for (let i = 0; i < text.length; i++) {
    const c = text.charCodeAt(i);
    western += c >= 0x0660 && c <= 0x0669 ? String.fromCharCode(48 + c - 0x0660) : text.charAt(i);
  }
  const m = western.match(/\d+/);
  return m === null ? 0 : Number(m[0]);
}

/** Where the entry module keeps the library on this device (core/CoreBridge.ets `deviceLibraryDirs`). */
export async function libraryFolder(): Promise<string> {
  const ctx: common.Context = await application.createModuleContext(delegator().getAppContext(), ENTRY_MODULE);
  return `${ctx.filesDir}/library`;
}

/** The system's permission prompt, when it shows within `within` ms: Allow (by its words, in the device's language). */
export async function allowSystemPrompt(driver: Driver, within: number = 3000): Promise<boolean> {
  for (let waited = 0; waited <= within; waited += 300) {
    for (const words of ['Allow', 'Allow while using the app', '允许', 'السماح']) {
      const b = await driver.findComponent(ON.text(words, MatchPattern.EQUALS));
      if (b !== null && b !== undefined) {
        await b.click();
        await driver.delayMs(500);
        return true;
      }
    }
    await driver.delayMs(300);
  }
  return false;
}

/**
 * Taps the button that says the app's string `name` in `language` when it shows within `within` ms (a dialog's
 * button, which has no id; a row with the same words is not a button).
 */
export async function tapAppText(driver: Driver, name: string, language: string, within: number = 2000): Promise<boolean> {
  const words = await appStringIn(name, language);
  const c = await driver.waitForComponent(ON.text(words, MatchPattern.EQUALS).type('Button'), within);
  if (c === null || c === undefined) {
    return false;
  }
  await c.click();
  await driver.delayMs(400);
  return true;
}

/** Settings › `group` ('privacy', 'sync', 'audio', 'general'): its page, and the scroller to search it with. */
export async function openSettings(driver: Driver, group: string): Promise<Component> {
  await (await find(driver, 'openSettings')).click();
  await (await find(driver, `settingsGroup-${group}`)).click();
  await find(driver, `settingsPage-${group}`);
  return await find(driver, 'settingsScroll');
}

/** The row `id` on the open Settings page, scrolled to; fails the test when the page has none. */
export async function settingsRow(driver: Driver, id: string): Promise<Component> {
  const row = await (await find(driver, 'settingsScroll')).scrollSearch(ON.id(id));
  if (row === null || row === undefined) {
    throw new Error(`Settings has no ${id}`);
  }
  return row;
}

/** Out of Settings: its close button beside the list, Back from a group's page and the list on a phone. */
export async function closeSettings(driver: Driver): Promise<void> {
  for (let i = 0; i < 4 && !await shows(driver, 'newButton'); i++) {
    if (await shows(driver, 'settingsClose')) {
      await (await find(driver, 'settingsClose')).click();
    } else {
      await driver.pressBack();
    }
    await driver.delayMs(400);
  }
}

/** The entry module's cache folder, which the app reads too (test files the app takes in, e.g. scan pictures). */
export async function appCacheFolder(): Promise<string> {
  const ctx: common.Context = await application.createModuleContext(delegator().getAppContext(), ENTRY_MODULE);
  return ctx.cacheDir;
}

/** Starts the app again with want parameters of a test's own (`scan.samples`). */
export async function sendToApp(driver: Driver, parameters: Record<string, Object>): Promise<void> {
  const want: Want = { bundleName: BUNDLE, abilityName: 'EntryAbility', parameters: parameters };
  await delegator().startAbility(want);
  await driver.delayMs(600);
}
