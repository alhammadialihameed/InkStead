// SPDX-License-Identifier: GPL-3.0-or-later

// What the device tests share: the app started fresh, its strings looked up by name (so the tests
// run in any language), a new notebook with pages, and gestures on the page. Run with
// tools/gate/run-harmony.sh on a HarmonyOS device (docs/perf/harmony-device-day.md).

import { abilityDelegatorRegistry, Component, Driver, MouseButton, ON, PointerMatrix } from '@kit.TestKit';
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

/** Starts the app's main window and waits for the library. */
export async function startApp(driver: Driver): Promise<void> {
  const want: Want = { bundleName: BUNDLE, abilityName: 'EntryAbility' };
  await delegator().startAbility(want);
  await driver.waitForComponent(ON.id('newButton'), SHOWS_WITHIN);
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
